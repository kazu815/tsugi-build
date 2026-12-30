//! The jobs: setting up, adding an app, and renewing everything.

use std::path::{Path, PathBuf};

use idevice::IdeviceService;
use isideload::sideload::install::install_app_rsd;
use serde_json::{Value, json};
use tokio::sync::Mutex;

use crate::apple::{self, Apple};
use crate::events;
use crate::fail::{Code, Fail, Result, fail};
use crate::library::{self, Kind};
use crate::link::{Link, Route};
use crate::pairing::{self, Records};
use crate::profile::{Profile, cannot_replace, now, signer_of};
use crate::store::{App, Problem, Run, Store, write_private, xml};
use crate::wireguard::Keys;

/// Apple lets a free account keep three apps on a device; Tsugi is one of them.
const SLOTS: usize = 2;
/// How long a free account's profile lasts.
const WEEK: i64 = 7 * 86400;
/// Renew once this much of the week is gone. Under a day, so that an automation that runs a little
/// early still counts for its day. What counts is the date the app really stops at, not when
/// somebody last tried.
const DUE: i64 = 20 * 3600;

pub struct Engine {
    folder: PathBuf,
    store: Mutex<Store>,
    /// One job at a time: they share the iPad's services and the account.
    job: Mutex<()>,
}

/// The running app, as Swift sees it.
pub struct Me {
    pub bundle: PathBuf,
    pub device_name: String,
}

enum Plan {
    Install(Profile),
    SignAgain(String),
}

impl Engine {
    // The steps that call Apple and the iPad are large as futures: the ones inside others are
    // boxed, or together they outgrow a thread's stack.
    pub fn open(folder: &Path, me: Option<Me>) -> Result<Self> {
        // Everything that speaks TLS needs this. idevice sees to it by itself, but only once it
        // connects, and a renewal asks Apple first.
        #[allow(deprecated)]
        let _ = rustls::crypto::ring::default_provider().install_default();
        for f in ["library", "icons", "apple"] {
            std::fs::create_dir_all(folder.join(f))?;
        }
        let mut store = Store::open(folder);
        // Up to 1.1.1 a look that found nothing to do was noted as a renewal, with its time.
        store.state.last_run = store.state.last_run.take().filter(|r| r.message != "今日の分は更新済みです。");
        if let Some(me) = me {
            store.state.device_name = Some(me.device_name.clone());
            match describe(&me.bundle) {
                Ok(app) => adopt_self(&mut store.state.apps, app),
                // In the simulator there's no profile to read.
                Err(e) => events::log(format!("自分の署名を読めませんでした: {}", e.detail)),
            }
            store.save()?;
            sweep(folder, &std::env::temp_dir(), store.state.pending.as_deref());
        }
        Ok(Self { folder: folder.to_path_buf(), store: Mutex::new(store), job: Mutex::new(()) })
    }

    fn pairing_files(&self) -> [PathBuf; 2] {
        [self.folder.join("pairing-pc.plist"), self.folder.join("pairing-self.plist")]
    }

    fn records(&self) -> Vec<Records> {
        self.pairing_files().iter().filter_map(|p| std::fs::read(p).ok()).map(|d| Records::parse(&d)).collect()
    }

    fn keys(&self) -> Result<Keys> {
        Keys::load_or_make(&self.folder.join("wireguard.json"))
    }

    pub fn wireguard_config(&self) -> Result<String> {
        Ok(self.keys()?.config())
    }

    pub async fn status(&self) -> Value {
        let store = self.store.lock().await;
        let s = &store.state;
        let records = self.records();
        json!({
            "account": s.account.as_ref().map(|a| json!({"email": a.email, "team": a.team_name})),
            "pairing": {
                "direct": records.iter().any(|r| r.lockdown.is_some()),
                "loopback": records.iter().any(|r| r.remote.is_some()),
            },
            "slots": SLOTS,
            "apps": s.apps.iter().map(|a| json!({
                "id": a.bundle_id, "name": a.name, "version": a.version, "self": a.is_self,
                "expires": a.expires, "renewed": a.renewed, "installed": a.installed,
                "icon": a.icon.as_ref().map(|i| self.folder.join("icons").join(i)),
                "problem": a.problem.as_ref().map(|p| json!({"at": p.at, "message": p.message, "detail": p.detail})),
            })).collect::<Vec<_>>(),
            "me": s.apps.iter().find(|a| a.is_self).map(|a| json!({
                "bundle": a.bundle_id, "app_id": a.app_id, "team": a.team,
                "warning": misplaced(a, s.account.as_ref().map(|a| a.team_id.as_str())),
            })),
            "last_run": s.last_run,
            "pending": s.pending.is_some(),
            "now": now(),
        })
    }

    fn begin(&self) -> Result<tokio::sync::MutexGuard<'_, ()>> {
        self.job.try_lock().map_err(|_| fail(Code::Busy, "another job is running"))
    }

    pub async fn import_pairing(&self, path: &Path) -> Result<Value> {
        let data = std::fs::read(path)?;
        let records = Records::parse(&data);
        if records.is_empty() {
            return Err(fail(Code::NeedsPairing, "the file holds no pairing record"));
        }
        write_private(&self.pairing_files()[0], &data)?;
        let mut store = self.store.lock().await;
        if records.udid.is_some() {
            store.state.udid = records.udid.clone();
        }
        store.save()?;
        Ok(json!({"direct": records.lockdown.is_some(), "loopback": records.remote.is_some()}))
    }

    pub async fn pair_with_self(&self, name: &str) -> Result<Value> {
        let _job = self.begin()?;
        let data = pairing::pair_with_self(name).await?;
        write_private(&self.pairing_files()[1], &data)?;
        Ok(json!({"loopback": true}))
    }

    pub async fn sign_in(&self, email: &str, password: &str) -> Result<Value> {
        let _job = self.begin()?;
        let account = apple::sign_in(&self.folder, email.trim(), password).await?;
        let mut store = self.store.lock().await;
        let team = account.team_id.clone();
        store.state.account = Some(account);
        store.save()?;
        // Another team would sign under another bundle ID, and the app would split in two.
        let mine = store.state.apps.iter().find(|a| a.is_self).map(|a| a.team.clone());
        let same = mine.is_none_or(|t| t.is_empty() || t == team);
        Ok(json!({"same_team": same}))
    }

    pub async fn sign_out(&self) -> Result<Value> {
        let _job = self.begin()?;
        let mut store = self.store.lock().await;
        store.state.account = None;
        store.save()?;
        Ok(Value::Null)
    }

    /// Opens the connection and says over which way, for the settings page.
    pub async fn check_link(&self) -> Result<Value> {
        let _job = self.begin()?;
        let mut link = Link::open(&self.records(), &self.keys()?).await?;
        let udid = link.udid();
        link.profiles().await?;
        self.remember_udid(udid).await?;
        Ok(json!({"route": link.route}))
    }

    async fn remember_udid(&self, udid: Option<String>) -> Result<()> {
        let mut store = self.store.lock().await;
        if udid.is_some() && store.state.udid != udid {
            store.state.udid = udid;
            store.save()?;
        }
        Ok(())
    }

    async fn apple(&self) -> Result<Apple> {
        let account = self.store.lock().await.state.account.clone();
        Apple::resume(&self.folder, &account.ok_or_else(|| fail(Code::NeedsSignIn, "not signed in"))?).await
    }

    /// Takes an IPA into the library, signs it and installs it. The same bundle ID again is an
    /// update and keeps the app's data.
    pub async fn add_app(&self, ipa: &Path) -> Result<Value> {
        let _job = self.begin()?;
        let mut ipa = ipa.to_path_buf();
        if library::identify(&ipa) == Kind::Wrapped {
            let out = std::env::temp_dir().join("unwrapped.ipa");
            library::unwrap(&ipa, &out)?;
            ipa = out;
        }
        let result = Box::pin(self.add_ipa(&ipa)).await;
        if ipa.ends_with("unwrapped.ipa") {
            let _ = std::fs::remove_file(&ipa);
        }
        result
    }

    async fn add_ipa(&self, ipa: &Path) -> Result<Value> {
        let facts = library::inspect(ipa)?;
        let me = self.store.lock().await.state.apps.iter().find(|a| a.is_self).cloned();
        if let Some(me) = me.filter(|m| m.original_id == facts.bundle_id || m.bundle_id == facts.bundle_id) {
            return Box::pin(self.update_self(ipa, &facts, me)).await;
        }
        let team = {
            let store = self.store.lock().await;
            let s = &store.state;
            let known = s.apps.iter().any(|a| a.original_id == facts.bundle_id);
            if !known && s.apps.iter().filter(|a| !a.is_self).count() >= SLOTS {
                return Err(fail(Code::SlotsFull, format!("{SLOTS} apps already")));
            }
            s.account.as_ref().ok_or_else(|| fail(Code::NeedsSignIn, "not signed in"))?.team_id.clone()
        };

        // The new IPA takes the old one's place only once it's installed.
        let name = library::file_name(&facts.bundle_id);
        let part = self.folder.join("library").join(format!("new-{name}"));
        if ipa != part {
            std::fs::copy(ipa, &part)?;
        }
        let result = Box::pin(self.add_copied(&part, &facts, &team)).await;
        if result.is_err() {
            let _ = std::fs::remove_file(&part);
        }
        let mut app = result?;
        std::fs::rename(&part, self.folder.join("library").join(&name))?;
        app.ipa = Some(name.clone());
        if let Some(icon) = &facts.icon {
            let file = name.replace(".ipa", ".png");
            std::fs::write(self.folder.join("icons").join(&file), icon)?;
            app.icon = Some(file);
        }
        let id = app.bundle_id.clone();
        let mut store = self.store.lock().await;
        store.state.apps.retain(|a| a.original_id != app.original_id);
        store.state.apps.push(app);
        store.save()?;
        Ok(json!({"id": id}))
    }

    /// Puts a newer Tsugi over the running one: the same bundle ID, so its data stays. iOS ends
    /// this process on the way, and the new version starts at the next launch.
    async fn update_self(&self, ipa: &Path, facts: &library::Facts, me: App) -> Result<Value> {
        let team = self.store.lock().await.state.account.as_ref().map(|a| a.team_id.clone());
        let team = team.ok_or_else(|| fail(Code::NeedsSignIn, "not signed in"))?;
        // Another Apple ID, or an IPA that was signed before, would end up beside this one.
        if facts.bundle_id != me.original_id || me.bundle_id != format!("{}.{team}", me.original_id) {
            return Err(fail(Code::OtherSelf, format!("{} doesn't become {}", facts.bundle_id, me.bundle_id)));
        }
        events::progress("connect", Some(&facts.name), 0.02);
        let mut link = Link::open(&self.records(), &self.keys()?).await?;
        let mut apple = self.apple().await?;
        self.certificates(&mut apple, &mut link, true).await?;
        let new = App { name: facts.name.clone(), version: facts.version.clone(), ..me.clone() };
        match Box::pin(self.sign_and_install(&mut apple, &mut link, new, ipa.to_path_buf())).await {
            Ok(done) => {
                self.keep(done.clone()).await?;
                Ok(json!({"id": done.bundle_id}))
            }
            Err(e) => {
                // The good outcome was noted ahead; this copy is still the one that runs.
                self.keep(me).await?;
                Err(e)
            }
        }
    }

    /// Goes on with the app that was being added when Tsugi replaced itself. It is let go before
    /// the work starts, so an IPA that ends Tsugi can't do so at every launch.
    pub async fn resume(&self) -> Result<Value> {
        let _job = self.begin()?;
        let name = {
            let mut store = self.store.lock().await;
            let name = store.state.pending.take();
            store.save()?;
            name
        };
        match name.map(|n| self.folder.join("library").join(n)).filter(|p| p.exists()) {
            Some(ipa) => Box::pin(self.add_ipa(&ipa)).await,
            None => Ok(Value::Null),
        }
    }

    /// Makes sure of a certificate and returns all that are valid. The question about giving one
    /// up can stay open for long, so the connection is made anew after it. If Tsugi's own went,
    /// that is written down at once: every later run then starts with putting Tsugi right.
    async fn certificates(&self, apple: &mut Apple, link: &mut Link, ask: bool) -> Result<Vec<Vec<u8>>> {
        let known = self.store.lock().await.state.apps.clone();
        let start = now();
        let valid = apple.certificates(ask, &known).await?;
        if let Some(me) = known.iter().find(|a| a.is_self && orphaned(a, &valid)) {
            self.failed(&mut Outcome::default(), me, fail(Code::Interrupted, "its certificate is gone")).await?;
        }
        if now() - start > 10 {
            *link = Link::open(&self.records(), &self.keys()?).await?;
        }
        Ok(valid)
    }

    async fn add_copied(&self, ipa: &Path, facts: &library::Facts, team: &str) -> Result<App> {
        events::progress("connect", Some(&facts.name), 0.02);
        let mut link = Link::open(&self.records(), &self.keys()?).await?;
        let mut apple = self.apple().await?;
        let app = App {
            original_id: facts.bundle_id.clone(),
            bundle_id: format!("{}.{team}", facts.bundle_id),
            name: facts.name.clone(),
            version: facts.version.clone(),
            ..Default::default()
        };
        let valid = self.certificates(&mut apple, &mut link, true).await?;
        let known = self.store.lock().await.state.apps.clone();
        // Without its certificate Tsugi wouldn't open again, so it comes before everything
        // else. iOS closes it on the way, and `resume` adds the game after the next launch.
        if let Some(me) = known.iter().find(|a| a.is_self && orphaned(a, &valid)) {
            self.set_pending(ipa.file_name().map(|n| n.to_string_lossy().into_owned())).await?;
            let done = Box::pin(self.sign_and_install(&mut apple, &mut link, me.clone(), self.source(me)?)).await;
            // Still running, so it didn't work out, or iOS let this copy go on.
            self.set_pending(None).await?;
            match done {
                Ok(done) => self.keep(done).await?,
                Err(e) => {
                    self.keep(me.clone()).await?;
                    return Err(e);
                }
            }
        }
        let new = Box::pin(self.sign_and_install(&mut apple, &mut link, app, ipa.to_path_buf())).await?;
        for other in known.iter().filter(|a| !a.is_self && a.bundle_id != new.bundle_id && orphaned(a, &valid)) {
            match Box::pin(self.sign_and_install(&mut apple, &mut link, other.clone(), self.source(other)?)).await {
                Ok(done) => self.keep(done).await?,
                Err(e) => self.failed(&mut Outcome::default(), other, e).await?,
            }
        }
        Ok(new)
    }

    async fn set_pending(&self, name: Option<String>) -> Result<()> {
        let mut store = self.store.lock().await;
        store.state.pending = name;
        store.save()
    }

    /// Stops renewing an app. It stays on the iPad until its seven days are up.
    pub async fn forget_app(&self, id: &str) -> Result<Value> {
        let _job = self.begin()?;
        let mut store = self.store.lock().await;
        let gone: Vec<App> = store.state.apps.iter().filter(|a| !a.is_self && a.bundle_id == id).cloned().collect();
        store.state.apps.retain(|a| a.is_self || a.bundle_id != id);
        store.save()?;
        for a in gone {
            if let Some(f) = a.ipa {
                let _ = std::fs::remove_file(self.folder.join("library").join(f));
            }
            if let Some(f) = a.icon {
                let _ = std::fs::remove_file(self.folder.join("icons").join(f));
            }
        }
        Ok(Value::Null)
    }

    async fn sign_and_install(&self, apple: &mut Apple, link: &mut Link, mut app: App, source: PathBuf) -> Result<App> {
        let name = app.name.clone();
        if app.bundle_id != format!("{}.{}", app.original_id, apple.team_id()) {
            // Nothing is registered or signed that would come out as a second app.
            return Err(fail(Code::OtherSelf, format!("{} can't be signed again under its own ID", app.bundle_id)));
        }
        events::progress("sign", Some(&name), 0.05);
        let (device, udid) = {
            let store = self.store.lock().await;
            (store.state.device_name.clone().unwrap_or_else(|| "iPad".into()), link.udid().or(store.state.udid.clone()))
        };
        let udid = udid.ok_or_else(|| fail(Code::NoLink, "the iPad didn't say its identifier"))?;
        self.remember_udid(Some(udid.clone())).await?;
        apple.register_device(&device, &udid).await?;
        let signed = apple.sign(source, |f| events::progress("sign", Some(&name), 0.05 + 0.45 * f as f64)).await?;
        let done = async {
            let fresh = describe(&signed)?;
            if fresh.bundle_id != app.bundle_id {
                return Err(fail(Code::Other, format!("signed as {} instead of {}", fresh.bundle_id, app.bundle_id)));
            }
            app.signer = fresh.signer;
            app.claimed = fresh.claimed;
            app.older.extend(app.profile.take());
            app.profile = fresh.profile;
            app.expires = fresh.expires;
            app.renewed = now();
            app.installed = true;
            app.problem = None;
            if app.is_self {
                // iOS ends this process while it replaces the app, so what comes after may
                // never run: note the outcome first. The next launch checks it against the
                // profile inside the new copy.
                let mut store = self.store.lock().await;
                for a in store.state.apps.iter_mut().filter(|a| a.is_self) {
                    *a = app.clone();
                }
                store.save()?;
                events::send(json!({"type": "replacing_self"}));
            }
            install_app_rsd(&mut link.adapter, &mut link.rsd, &signed, |p| {
                events::progress("install", Some(&name), 0.5 + p as f64 / 200.0);
            })
            .await?;
            Ok(app)
        }
        .await;
        remove_unpacked(&signed);
        done
    }

    /// The daily job. `force` renews what isn't due yet too; `ask` says somebody is watching.
    /// `quiet` is for the renewal while the person does something else in Tsugi: only new dates,
    /// nothing that replaces an app, because that would close Tsugi or a game under their hands.
    pub async fn renew(&self, force: bool, ask: bool, quiet: bool) -> Result<Value> {
        let _job = self.begin()?;
        let result = Box::pin(self.renew_inner(force, ask, quiet)).await;
        let mut store = self.store.lock().await;
        let (ok, message, route) = match &result {
            Ok(r) => (r.failed.is_empty() && r.stuck.is_empty(), r.words(), r.route),
            Err(e) => (false, e.message().to_string(), None),
        };
        // Finding nothing to do is no renewal: what is remembered stays the last real one.
        if !matches!(&result, Ok(r) if r.idle()) {
            store.state.last_run = Some(Run { at: now(), ok, message: message.clone(), route });
            store.save()?;
        }
        let r = result?;
        let soonest = store.state.apps.iter().filter(|a| a.installed).map(|a| a.expires).min();
        Ok(json!({"ok": ok, "message": message, "renewed": r.renewed, "failed": r.failed, "soonest": soonest}))
    }

    async fn renew_inner(&self, force: bool, ask: bool, quiet: bool) -> Result<Outcome> {
        let (apps, udid) = {
            let store = self.store.lock().await;
            (store.state.apps.clone(), store.state.udid.clone())
        };
        let mut out = Outcome::default();
        let due: Vec<App> = apps.into_iter().filter(|a| force || due(a, now())).collect();
        if due.is_empty() {
            return Ok(out);
        }

        events::progress("profiles", None, 0.05);
        let mut apple = self.apple().await?;
        let mut plans: Vec<(App, Plan)> = Vec::new();
        for (i, app) in due.iter().enumerate() {
            events::progress("profiles", Some(&app.name), 0.05 + 0.4 * i as f64 / due.len() as f64);
            match apple.fresh_profile(app).await {
                Ok(p) => plans.push((app.clone(), plan(app, p, udid.as_deref()))),
                // These concern the account, so every other app would meet them too.
                Err(e) if matches!(e.code, Code::NeedsSignIn | Code::NoInternet) => return Err(e),
                Err(e) => self.failed(&mut out, app, e).await?,
            }
        }
        if quiet {
            out.left = leave(&mut plans);
        }
        if plans.is_empty() {
            return Ok(out);
        }

        events::progress("connect", None, 0.5);
        let mut link = Link::open(&self.records(), &self.keys()?).await?;
        out.route = Some(link.route);
        self.remember_udid(link.udid()).await?;
        let there = link.installed(plans.iter().map(|(a, _)| a.bundle_id.clone()).collect()).await?;

        let mut again = Vec::new();
        for (mut app, plan) in plans {
            if !app.is_self && !there.contains(&app.bundle_id) {
                app.installed = false;
                self.failed(&mut out, &app, fail(Code::NotInstalled, "not in the iPad's list of apps")).await?;
                continue;
            }
            match plan {
                Plan::Install(profile) => match put_profile(&mut link, &profile, &app.older).await {
                    Ok(removed) => {
                        app.older.retain(|u| !removed.contains(u));
                        app.older.extend(app.profile.replace(profile.uuid.clone()));
                        app.expires = profile.expires;
                        app.renewed = now();
                        app.installed = true;
                        app.problem = None;
                        out.renewed.push(app.name.clone());
                        self.keep(app).await?;
                    }
                    Err(e) => self.failed(&mut out, &app, e).await?,
                },
                Plan::SignAgain(why) => {
                    events::log(format!("{}は署名し直します: {why}", app.name));
                    again.push(app);
                }
            }
        }

        if !again.is_empty() {
            let valid = match self.certificates(&mut apple, &mut link, ask).await {
                Ok(v) => v,
                Err(e) => {
                    for app in &again {
                        self.failed(&mut out, app, e.clone()).await?;
                    }
                    return Ok(out);
                }
            };
            let now = self.store.lock().await.state.apps.clone();
            // What a new certificate has cost: these don't open until they're signed again.
            for app in now {
                if app.installed && orphaned(&app, &valid) && !again.iter().any(|a| a.bundle_id == app.bundle_id) {
                    out.renewed.retain(|n| *n != app.name);
                    again.push(app);
                }
            }
            // Replacing Tsugi ends this process, so it goes last, unless it wouldn't open again.
            let first = again.iter().any(|a| a.is_self && orphaned(a, &valid));
            again.sort_by_key(|a| a.is_self != first);
            if first {
                for app in again.iter().filter(|a| !a.is_self) {
                    self.failed(&mut Outcome::default(), app, fail(Code::Interrupted, "Tsugi goes first")).await?;
                }
            }
        }
        for app in again {
            let source = match self.source(&app) {
                Ok(s) => s,
                Err(e) => {
                    self.failed(&mut out, &app, e).await?;
                    continue;
                }
            };
            match Box::pin(self.sign_and_install(&mut apple, &mut link, app.clone(), source)).await {
                Ok(done) => {
                    // Apple may have put the same old profile into it.
                    if done.expires > app.expires { out.renewed.push(done.name.clone()) } else { out.stuck.push(done.name.clone()) }
                    self.keep(done).await?;
                }
                Err(e) => {
                    // For Tsugi the good outcome was noted ahead; `app` puts the old one back.
                    self.failed(&mut out, &app, e).await?;
                }
            }
        }
        events::progress("done", None, 1.0);
        Ok(out)
    }

    fn source(&self, app: &App) -> Result<PathBuf> {
        if let Some(ipa) = &app.ipa {
            return Ok(self.folder.join("library").join(ipa));
        }
        let bundle = std::env::current_exe()?.parent().map(Path::to_path_buf).unwrap_or_default();
        library::stage_self(&bundle, &app.original_id, &app.bundle_id, &std::env::temp_dir().join("tsugi-self"))
    }

    async fn keep(&self, app: App) -> Result<()> {
        let mut store = self.store.lock().await;
        for a in store.state.apps.iter_mut().filter(|a| a.bundle_id == app.bundle_id) {
            *a = app.clone();
        }
        store.save()
    }

    async fn failed(&self, out: &mut Outcome, app: &App, e: Fail) -> Result<()> {
        events::log(format!("{}: {}", app.name, e.detail));
        let mut app = app.clone();
        app.problem = Some(Problem { at: now(), message: e.message().into(), detail: e.detail.clone() });
        out.failed.push(json!({"name": app.name, "error": Value::from(&e)}));
        self.keep(app).await
    }
}

#[derive(Default)]
struct Outcome {
    renewed: Vec<String>,
    failed: Vec<Value>,
    /// Left alone by a quiet renewal.
    left: Vec<String>,
    /// Signed again, and yet the date is no later than before.
    stuck: Vec<String>,
    route: Option<Route>,
}

impl Outcome {
    /// Nothing was due, so nothing was done.
    fn idle(&self) -> bool {
        self.renewed.is_empty() && self.failed.is_empty() && self.left.is_empty() && self.stuck.is_empty()
    }

    fn words(&self) -> String {
        if !self.failed.is_empty() {
            format!("{}個のアプリを更新できませんでした。", self.failed.len())
        } else if !self.stuck.is_empty() {
            format!("{}の期限は延びませんでした。時間をおいて、もう一度「いま更新する」を押してください。", self.stuck.join("、"))
        } else if !self.left.is_empty() {
            format!("{}は「いま更新する」での更新が必要です。", self.left.join("、"))
        } else if self.renewed.is_empty() {
            "期限はまだ十分あるので、更新していません。".into()
        } else {
            format!("{}個のアプリの期限を延ばしました。", self.renewed.len())
        }
    }
}

/// Whether an app is to be renewed without being asked for.
fn due(app: &App, now: i64) -> bool {
    app.problem.is_some() || app.expires - now <= WEEK - DUE
}

/// Takes out what can't be done without replacing an app, and names it.
fn leave(plans: &mut Vec<(App, Plan)>) -> Vec<String> {
    let mut left = Vec::new();
    plans.retain(|(app, plan)| match plan {
        Plan::Install(_) => true,
        Plan::SignAgain(why) => {
            events::log(format!("{}は署名し直しが要るので、裏では更新しません: {why}", app.name));
            left.push(app.name.clone());
            false
        }
    });
    left
}

fn plan(app: &App, profile: Profile, udid: Option<&str>) -> Plan {
    let id = format!("{}.{}", profile.team_id, app.bundle_id);
    match cannot_replace(&profile, &id, &app.signer, &app.claimed(), udid) {
        Some(why) => Plan::SignAgain(why),
        // Apple can hand out the profile it already made, which gains nothing.
        None if profile.expires <= app.expires => Plan::SignAgain("the new profile doesn't last longer".into()),
        None => Plan::Install(profile),
    }
}

/// What is wrong with the way Tsugi was installed, if anything. Signing here always gives
/// `<original>.<team>`, so a copy under another ID, or from another Apple ID, would get a twin.
fn misplaced(me: &App, account: Option<&str>) -> Option<&'static str> {
    if me.team.is_empty() {
        None
    } else if account.is_some_and(|t| t != me.team) {
        Some("account")
    } else if me.bundle_id != format!("{}.{}", me.original_id, me.team) {
        Some("id")
    } else {
        None
    }
}

/// Whether the certificate an app is signed with is gone.
fn orphaned(app: &App, valid: &[Vec<u8>]) -> bool {
    !app.signer.is_empty() && !valid.contains(&app.signer)
}

/// Installs a profile, checks that the iPad has it, and only then clears out old ones. The one
/// just replaced stays until next time.
async fn put_profile(link: &mut Link, profile: &Profile, older: &[String]) -> Result<Vec<String>> {
    let mut client = link.profiles().await?;
    client.install(profile.raw.clone()).await?;
    let have = client.copy_all().await?;
    if !have.iter().any(|p| Profile::parse(p).is_ok_and(|p| p.uuid == profile.uuid)) {
        return Err(fail(Code::Other, "the iPad doesn't list the new profile"));
    }
    let mut removed = Vec::new();
    for uuid in older {
        // One that's gone already is as good as removed.
        let _ = client.remove(uuid).await;
        removed.push(uuid.clone());
    }
    let _ = client.shutdown().await;
    Ok(removed)
}

/// Reads off a signed .app everything that later decides how it can be renewed.
fn describe(app: &Path) -> Result<App> {
    let info = library::read_info(app)?;
    let text = |k: &str| info.get(k).and_then(|v| v.as_string()).unwrap_or_default().to_string();
    let profile = Profile::parse(&std::fs::read(app.join("embedded.mobileprovision"))?)?;
    let executable = library::executable(app)?;
    let claimed = apple_codesign_quick::macho::read_macho_entitlements(&executable)
        .map_err(|e| fail(Code::Other, format!("entitlements: {e}")))?
        .unwrap_or_default();
    let bundle_id = text("CFBundleIdentifier");
    let suffix = format!(".{}", profile.team_id);
    Ok(App {
        original_id: bundle_id.strip_suffix(&suffix).unwrap_or(&bundle_id).to_string(),
        team: profile.team_id.clone(),
        app_id: profile.application_identifier().to_string(),
        name: Some(text("CFBundleDisplayName")).filter(|n| !n.is_empty()).unwrap_or_else(|| text("CFBundleName")),
        version: text("CFBundleShortVersionString"),
        signer: signer_of(&executable, &profile.certs)?.unwrap_or_default(),
        claimed: xml(&claimed),
        profile: Some(profile.uuid.clone()),
        expires: profile.expires,
        renewed: profile.created,
        installed: true,
        bundle_id,
        ..Default::default()
    })
}

/// Brings what's remembered about Tsugi in line with the copy that's running. A profile installed
/// since that copy was signed lasts longer than the one inside it, and then the record is right.
fn adopt_self(apps: &mut Vec<App>, mut running: App) {
    running.is_self = true;
    let known = apps.iter().position(|a| a.is_self);
    if let Some(old) = known.map(|i| apps.remove(i))
        && old.bundle_id == running.bundle_id
        && old.signer == running.signer
    {
        running.problem = old.problem;
        if old.expires > running.expires {
            running.profile = old.profile;
            running.expires = old.expires;
            running.renewed = old.renewed;
            running.older = old.older;
        }
    }
    apps.insert(0, running);
}

/// Clears away what a run that was cut short left behind: unpacked apps are as large as games.
fn sweep(folder: &Path, temp: &Path, pending: Option<&str>) {
    let entries = |d: PathBuf| std::fs::read_dir(d).into_iter().flatten().flatten().map(|e| (e.file_name().to_string_lossy().into_owned(), e.path()));
    for (name, path) in entries(folder.join("library")) {
        if name.starts_with("new-") && Some(name.as_str()) != pending {
            let _ = std::fs::remove_file(path);
        }
    }
    for (name, path) in entries(temp.to_path_buf()) {
        // The app's own copies are named after a UUID.
        let copy = name.len() >= 36 && name.bytes().take(36).enumerate().all(|(i, b)| if [8, 13, 18, 23].contains(&i) { b == b'-' } else { b.is_ascii_hexdigit() });
        if name.ends_with("_extracted") || name == "tsugi-self" {
            let _ = std::fs::remove_dir_all(path);
        } else if copy || name == "unwrapped.ipa" {
            let _ = std::fs::remove_file(path);
        }
    }
}

/// isideload unpacks into `<temp>/<name>_extracted/Payload/X.app`.
fn remove_unpacked(app: &Path) {
    let root = app.ancestors().find(|p| {
        p.file_name().is_some_and(|n| n.to_string_lossy().ends_with("_extracted") || n == "tsugi-self")
    });
    if let Some(root) = root {
        let _ = std::fs::remove_dir_all(root);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_is_due_goes_by_the_real_date() {
        // As on the iPad: signed on the 28th at 22:34, looked at on the 29th at 11.
        let signed = 1_798_464_840;
        let mut a = App { expires: signed + WEEK, renewed: signed, ..Default::default() };
        assert!(!due(&a, signed + 12 * 3600 + 1560));
        assert!(due(&a, signed + 20 * 3600));
        // Noted as renewed a moment ago, but the date says otherwise.
        a.renewed = signed + 3 * 86400;
        assert!(due(&a, signed + 3 * 86400));
        a.problem = Some(Problem { at: 0, message: "".into(), detail: "".into() });
        assert!(due(&a, signed));
    }

    #[test]
    fn only_a_later_date_is_called_a_renewal() {
        let one = || vec!["Tsugi".to_string()];
        assert!(Outcome::default().idle());
        assert!(!Outcome::default().words().contains("延ばしました") && !Outcome::default().words().contains("更新済み"));
        let good = Outcome { renewed: one(), ..Default::default() };
        assert!(!good.idle() && good.words() == "1個のアプリの期限を延ばしました。");
        let stuck = Outcome { stuck: one(), renewed: vec!["Game".into()], ..Default::default() };
        assert!(!stuck.idle() && stuck.words().starts_with("Tsugiの期限は延びませんでした"));
        assert!(!Outcome { left: one(), ..Default::default() }.idle());
    }

    /// The whole job with nothing due: no contact with anyone, and no new time of a renewal.
    #[tokio::test]
    async fn finding_nothing_to_do_leaves_the_last_renewal_alone() {
        let folder = std::env::temp_dir().join(format!("tsugi-idle-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&folder);
        let engine = Engine::open(&folder, None).unwrap();
        {
            let mut s = engine.store.lock().await;
            s.state.apps = vec![App { name: "Tsugi".into(), is_self: true, installed: true, expires: now() + WEEK - 12 * 3600, renewed: now() - 12 * 3600, ..Default::default() }];
            s.state.last_run = Some(Run { at: 5, ok: true, message: "x".into(), route: None });
        }
        let r = engine.renew(false, false, false).await.unwrap();
        assert_eq!((r["ok"].as_bool(), r["renewed"].as_array().map(Vec::len)), (Some(true), Some(0)));
        assert_eq!(engine.store.lock().await.state.last_run.as_ref().map(|l| (l.at, l.message.clone())), Some((5, "x".into())));
        // Not signed in: a renewal that is due fails, and that is what is remembered.
        assert!(engine.renew(true, false, false).await.is_err());
        assert!(engine.store.lock().await.state.last_run.as_ref().is_some_and(|l| !l.ok && l.at > 5));
        let _ = std::fs::remove_dir_all(&folder);
    }

    #[test]
    fn a_quiet_renewal_replaces_nothing() {
        let named = |n: &str| App { name: n.into(), ..Default::default() };
        let mut plans = vec![(named("Tsugi"), Plan::SignAgain("new certificate".into())), (named("Game"), Plan::SignAgain("new rights".into()))];
        assert_eq!(leave(&mut plans), ["Tsugi", "Game"]);
        assert!(plans.is_empty());
    }

    fn app(id: &str, expires: i64, signer: u8) -> App {
        App { bundle_id: id.into(), expires, signer: vec![signer], is_self: true, ..Default::default() }
    }

    #[test]
    fn the_record_of_a_later_profile_wins_until_the_app_is_replaced() {
        let mut apps = vec![app("a.T", 200, 1)];
        adopt_self(&mut apps, app("a.T", 100, 1));
        assert_eq!(apps[0].expires, 200);
        adopt_self(&mut apps, app("a.T", 150, 2));
        assert_eq!(apps[0].expires, 150, "signed by another certificate: the old profile says nothing");
        adopt_self(&mut apps, app("b.T", 120, 2));
        assert_eq!((apps.len(), apps[0].bundle_id.as_str(), apps[0].expires), (1, "b.T", 120));
    }

    #[tokio::test]
    async fn a_new_tsugi_must_become_the_same_app() {
        let account = |team: &str| serde_json::from_value(json!({
            "email": "", "adsid": "", "token": {"token": "", "duration": 0, "expiry": 0}, "team_id": team, "team_name": "", "server": "",
        })).ok();
        let dir = std::env::temp_dir().join(format!("tsugi-self-{}", std::process::id()));
        let engine = Engine::open(&dir, None).unwrap();
        let ipa = dir.join("new.ipa");
        library::tests::make_ipa(&ipa, "com.me.tsugi", b"x");
        engine.store.lock().await.state.apps = vec![App { original_id: "com.me.tsugi".into(), ..app("com.me.tsugi.T1", 1, 1) }];
        assert_eq!(engine.add_app(&ipa).await.unwrap_err().code, Code::NeedsSignIn);
        // Another team would put a second Tsugi beside this one.
        engine.store.lock().await.state.account = account("T2");
        assert_eq!(engine.add_app(&ipa).await.unwrap_err().code, Code::OtherSelf);
        // The right one gets as far as the connection, which there's no file for here.
        engine.store.lock().await.state.account = account("T1");
        assert_eq!(engine.add_app(&ipa).await.unwrap_err().code, Code::NeedsPairing);
        // As an IPA that somebody has signed already it has the wrong name.
        library::tests::make_ipa(&ipa, "com.me.tsugi.T1", b"x");
        assert_eq!(engine.add_app(&ipa).await.unwrap_err().code, Code::OtherSelf);
        assert_eq!(engine.store.lock().await.state.apps.len(), 1);
        std::fs::remove_dir_all(dir).unwrap();
    }

    /// Tsugi replaced itself in the middle of adding a game: the next launch takes it up once.
    #[tokio::test]
    async fn an_app_that_was_being_added_is_taken_up_once() {
        let dir = std::env::temp_dir().join(format!("tsugi-resume-{}", std::process::id()));
        let engine = Engine::open(&dir, None).unwrap();
        assert_eq!(engine.resume().await.unwrap(), Value::Null);
        let part = dir.join("library/new-com.me.game.ipa");
        library::tests::make_ipa(&part, "com.me.game", b"x");
        engine.set_pending(Some("new-com.me.game.ipa".into())).await.unwrap();
        let engine = Engine::open(&dir, None).unwrap();
        assert_eq!(engine.status().await["pending"], true);
        std::fs::write(dir.join("library/new-other.ipa"), b"half").unwrap();
        let temp = dir.join("temp");
        std::fs::create_dir_all(temp.join("game_extracted/Payload")).unwrap();
        for name in ["0A1B2C3D-0000-4000-8000-0123456789AB", "0A1B2C3D-0000-4000-8000-0123456789AB-game.ipa", "somebody-else's"] {
            std::fs::write(temp.join(name), b"x").unwrap();
        }
        sweep(&dir, &temp, Some("new-com.me.game.ipa"));
        assert!(part.exists() && !dir.join("library/new-other.ipa").exists());
        assert_eq!(std::fs::read_dir(&temp).unwrap().count(), 1);
        assert_eq!(engine.resume().await.unwrap_err().code, Code::NeedsSignIn, "it got as far as adding");
        assert_eq!(Engine::open(&dir, None).unwrap().status().await["pending"], false);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn what_went_wrong_with_tsugi_is_remembered_until_it_is_replaced() {
        let problem = Some(Problem { at: 1, message: String::new(), detail: String::new() });
        let mut apps = vec![App { problem, ..app("a.T", 100, 1) }];
        adopt_self(&mut apps, app("a.T", 100, 1));
        assert!(apps[0].problem.is_some());
        adopt_self(&mut apps, app("a.T", 100, 2));
        assert!(apps[0].problem.is_none());
    }

    #[test]
    fn a_copy_that_would_get_a_twin_is_noticed() {
        let me = |bundle: &str| {
            let original = bundle.strip_suffix(".T1").unwrap_or(bundle);
            App { original_id: original.into(), team: "T1".into(), ..app(bundle, 1, 1) }
        };
        // What iLoader and Sideloadly make of it.
        assert_eq!(misplaced(&me("com.me.tsugi.T1"), None), None);
        assert_eq!(misplaced(&me("com.me.tsugi.T1"), Some("T1")), None);
        assert_eq!(misplaced(&me("com.me.tsugi.T1"), Some("T2")), Some("account"));
        // As it was in the IPA, or with something else behind it.
        assert_eq!(misplaced(&me("com.me.tsugi"), Some("T1")), Some("id"));
        assert_eq!(misplaced(&me("com.me.tsugi.X9"), Some("T1")), Some("id"));
    }

    #[test]
    fn an_app_is_orphaned_only_when_its_certificate_is_gone() {
        let a = app("a.T", 1, 7);
        assert!(orphaned(&a, &[vec![1]]) && !orphaned(&a, &[vec![1], vec![7]]));
        assert!(!orphaned(&App::default(), &[]), "one that was never signed here isn't");
    }

    /// Signs a real build the way isideload does, with made-up certificates, then reads it back,
    /// takes it out of its bundle and signs it again. tools/sign-test.sh prepares the folder.
    #[test]
    fn a_real_build_survives_signing_twice() {
        use apple_codesign_quick::{Bundle, BundleInputs, BundleSigner, RustCryptoCmsSigner, SigningIdentity};
        use rsa::pkcs8::DecodePrivateKey;
        use x509_cert::der::Decode;
        let Some(dir) = std::env::var_os("TSUGI_SIGN_DIR").map(PathBuf::from) else { return };
        let read = |n: &str| std::fs::read(dir.join(n)).unwrap();
        let certificate = |n: &str| x509_cert::Certificate::from_der(&read(n)).unwrap();
        let sign = |app: &Path, profile: &[u8]| {
            let entitlements = Profile::parse(profile).unwrap().entitlements;
            let signer = RustCryptoCmsSigner::new(
                rsa::RsaPrivateKey::from_pkcs8_der(&read("leaf.key.der")).unwrap(), certificate("leaf.der"), vec![certificate("ca.der")]);
            BundleSigner {
                identity: SigningIdentity::certificate(&signer).unwrap(),
                bundles: [(PathBuf::new(), BundleInputs { entitlements, profile: Some(profile.to_vec()) })].into(),
            }
            .sign(&mut Bundle::open(app).unwrap())
            .unwrap();
        };
        let rename = |app: &Path| {
            let mut info = library::read_info(app).unwrap();
            info.insert("CFBundleIdentifier".into(), "com.kazu815.renewer.TEAM123456".into());
            plist::to_file_binary(app.join("Info.plist"), &info).unwrap();
        };

        let app = dir.join("Tsugi.app");
        rename(&app);
        sign(&app, &read("first.mobileprovision"));
        let a = describe(&app).unwrap();
        assert_eq!((a.original_id.as_str(), a.bundle_id.as_str(), a.name.as_str()),
            ("com.kazu815.renewer", "com.kazu815.renewer.TEAM123456", "Tsugi"));
        assert_eq!(a.signer, read("leaf.der"));
        assert!(a.claimed().contains_key("application-identifier"));

        let later = Profile::parse(&read("second.mobileprovision")).unwrap();
        assert!(later.expires > a.expires);
        assert!(matches!(plan(&a, later, Some("00000000-TEST")), Plan::Install(_)));
        assert!(matches!(plan(&a, Profile::parse(&read("other.mobileprovision")).unwrap(), None), Plan::SignAgain(_)));

        let again = library::stage_self(&app, &a.original_id, &a.bundle_id, &dir.join("tsugi-self")).unwrap();
        assert_eq!(library::read_info(&again).unwrap().get("CFBundleIdentifier").unwrap().as_string(), Some("com.kazu815.renewer"));
        assert!(!again.join("_CodeSignature").exists() && !again.join("embedded.mobileprovision").exists());
        rename(&again);
        sign(&again, &read("second.mobileprovision"));
        let b = describe(&again).unwrap();
        assert_eq!((b.bundle_id, b.signer), (a.bundle_id.clone(), a.signer.clone()));
        assert!(b.expires > a.expires);
        let size = |p: &Path| std::fs::metadata(p.join("Tsugi")).unwrap().len();
        assert_eq!(size(&app), size(&again), "the old signature is replaced, not added to");
    }

    #[tokio::test]
    async fn an_empty_engine_explains_what_is_missing() {
        let dir = std::env::temp_dir().join(format!("tsugi-engine-{}", std::process::id()));
        let e = Engine::open(&dir, None).unwrap();
        assert_eq!(e.check_link().await.unwrap_err().code, Code::NeedsPairing);
        let ipa = dir.join("g.ipa");
        library::tests::make_ipa(&ipa, "com.me.game", b"x");
        assert_eq!(e.add_app(&ipa).await.unwrap_err().code, Code::NeedsSignIn);
        assert_eq!(e.import_pairing(&ipa).await.unwrap_err().code, Code::NeedsPairing);
        let r = e.renew(true, false, false).await.unwrap();
        assert_eq!(r["ok"], true);
        assert!(e.wireguard_config().unwrap().contains("[Peer]"));
        assert_eq!(e.status().await["apps"].as_array().unwrap().len(), 0);
        std::fs::remove_dir_all(dir).unwrap();
    }
}
