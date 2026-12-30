//! Apple's side: signing in, App IDs, profiles, and signing itself. isideload does the talking.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use isideload::anisette::AnisetteDataGenerator;
use isideload::anisette::remote_v3::RemoteV3AnisetteProvider;
use isideload::auth::apple_account::{AppleAccount, TwoFactorCallbackParams, TwoFactorCallbackResponse};
use isideload::auth::grandslam::GrandSlam;
use isideload::dev::certificates::{CertificatesApi, DevelopmentCertificate};
use isideload::dev::developer_session::{AppGroupsApi, AppId, AppIdsApi, DeveloperSession, DeveloperTeam, DevicesApi, TeamsApi};
use isideload::dev::v1::capabilities::CapabilitiesApi;
use isideload::sideload::builder::{ExtensionsBehavior, ExtensionsBehaviorSelection, MaxCertsBehavior};
use isideload::sideload::cert_identity::CertificateIdentity;
use isideload::sideload::{SideloaderBuilder, TeamSelection};
use isideload::util::callbacks::{ExtensionsBehaviorCallbackBox, MaxCertsCallbackBox};
use isideload::util::fs_storage::FsStorage;
use rootcause::Report;
use rootcause::prelude::*;
use serde_json::{Value, json};
use tokio::sync::RwLock;
use x509_cert::der::Encode;

use crate::events;
use crate::fail::{Code, Fail, Result, fail};
use crate::profile::{Profile, now};
use crate::store::{Account, App};

/// Certificates carry this name in the Apple ID's list, and it is how ours is found again.
const MACHINE: &str = "Tsugi";
pub const SERVERS: &[&str] = &["https://ani.iloader.app", "https://ani.sidestore.io", "https://ani.stikstore.app"];

/// Each server keeps the identity it made: another one may not be able to use it.
fn storage(folder: &Path, server: &str) -> FsStorage {
    let name: String = server.trim_start_matches("https://").chars().map(|c| if c.is_ascii_alphanumeric() { c } else { '-' }).collect();
    FsStorage::new(folder.join("apple").join(name))
}

fn provider(folder: &Path, server: &str) -> std::result::Result<RemoteV3AnisetteProvider, Report> {
    RemoteV3AnisetteProvider::new(server, Box::new(storage(folder, server)), "0".into())
}

async fn second_factor(p: TwoFactorCallbackParams) -> std::result::Result<TwoFactorCallbackResponse, Report> {
    let numbers: Vec<Value> = p.numbers.iter().map(|n| json!({"id": n.id, "label": n.number_with_dial_code})).collect();
    let body = json!({
        "sms": p.sms, "choose": p.unknown, "retry": p.last_error.is_some(),
        "numbers": numbers, "selected": p.selected_number_id,
    });
    let a = match events::ask("code", body).await {
        Ok(a) => a,
        Err(_) => return Ok(TwoFactorCallbackResponse::Abort),
    };
    Ok(match a["do"].as_str() {
        Some("code") => TwoFactorCallbackResponse::SubmitCode(a["code"].as_str().unwrap_or_default().trim().to_string()),
        Some("sms") => TwoFactorCallbackResponse::SendSms(a["number"].as_u64().unwrap_or(1) as u32),
        Some("devices") => TwoFactorCallbackResponse::SendToDevices,
        Some("resend") => TwoFactorCallbackResponse::ResendCode,
        _ => TwoFactorCallbackResponse::Abort,
    })
}

/// Signs in with the password, which isn't kept, and returns what later runs need.
pub async fn sign_in(folder: &Path, email: &str, password: &str) -> Result<Account> {
    let mut last = fail(Code::AppleRefused, "no server tried");
    for server in SERVERS {
        events::log(format!("サインイン: {server}"));
        match sign_in_through(folder, server, email, password).await {
            Ok(account) => return Ok(account),
            Err(e) => {
                events::log(format!("サインインできませんでした: {}", e.detail));
                let cancelled = e.detail.contains("No 2FA");
                // Another server can't help with a wrong password or a person who stopped.
                if cancelled {
                    return Err(fail(Code::Cancelled, e.detail));
                }
                if e.code == Code::WrongPassword {
                    return Err(e);
                }
                last = e;
            }
        }
    }
    Err(last)
}

async fn sign_in_through(folder: &Path, server: &str, email: &str, password: &str) -> Result<Account> {
    let mut account = AppleAccount::builder(email)
        .anisette_provider(provider(folder, server)?)
        .err_429_retries(Some(3))
        .login(password, second_factor)
        .await?;
    let mut session = DeveloperSession::from_account(&mut account).await?;
    let teams = session.list_teams().await?;
    let team = match teams.len() {
        0 => return Err(fail(Code::AppleRefused, "no developer team on this account")),
        1 => teams[0].clone(),
        _ => {
            let list: Vec<Value> = teams.iter().map(|t| json!({"id": t.team_id, "name": t.name, "kind": t.r#type})).collect();
            let a = events::ask("team", json!({"teams": list})).await?;
            teams.iter().find(|t| Some(t.team_id.as_str()) == a["id"].as_str()).cloned()
                .ok_or_else(|| fail(Code::Cancelled, "no team chosen"))?
        }
    };
    Ok(Account {
        email: email.to_string(),
        adsid: session.adsid.clone(),
        token: session.token.clone(),
        team_id: team.team_id,
        team_name: team.name.unwrap_or_default(),
        server: server.to_string(),
    })
}

/// Apple's expiry is in milliseconds or seconds depending on the token.
fn expired(expiry: u64) -> bool {
    let seconds = if expiry > 100_000_000_000 { expiry / 1000 } else { expiry } as i64;
    seconds != 0 && seconds < now() + 60
}

pub struct Apple {
    folder: PathBuf,
    account: Account,
    session: DeveloperSession,
    team: DeveloperTeam,
    app_ids: Option<Vec<AppId>>,
}

impl Apple {
    pub async fn resume(folder: &Path, account: &Account) -> Result<Self> {
        if expired(account.token.expiry) {
            return Err(fail(Code::NeedsSignIn, "the token has run out"));
        }
        let generator = AnisetteDataGenerator::new(Arc::new(RwLock::new(provider(folder, &account.server)?)));
        let client = GrandSlam::new(generator.get_client_info().await?, false, None).await?;
        let session = DeveloperSession::new(account.token.clone(), account.adsid.clone(), Arc::new(client), generator);
        let team = DeveloperTeam { name: Some(account.team_name.clone()), team_id: account.team_id.clone(), r#type: None, status: None };
        Ok(Self { folder: folder.to_path_buf(), account: account.clone(), session, team, app_ids: None })
    }

    pub fn team_id(&self) -> &str {
        &self.team.team_id
    }

    pub async fn register_device(&mut self, name: &str, udid: &str) -> Result<()> {
        Ok(self.session.ensure_device_registered(&self.team, name, udid, None).await?)
    }

    async fn app_id(&mut self, bundle_id: &str) -> Result<Option<AppId>> {
        if self.app_ids.is_none() {
            self.app_ids = Some(self.session.list_app_ids(&self.team, None).await?.app_ids);
        }
        Ok(self.app_ids.iter().flatten().find(|a| a.identifier == bundle_id).cloned())
    }

    /// A new profile for an app that's already installed. A free account's App IDs run out after
    /// a week; one that did is registered again with what the installed app claims.
    pub async fn fresh_profile(&mut self, app: &App) -> Result<Profile> {
        let id = match self.app_id(&app.bundle_id).await? {
            Some(id) => id,
            None => {
                events::log(format!("App IDを登録し直します: {}", app.name));
                let claimed = app.claimed();
                let mut id = self.session.add_app_id(&self.team, &app.name, &app.bundle_id, None).await?;
                let groups = claimed.get("com.apple.security.application-groups").and_then(|v| v.as_array()).cloned().unwrap_or_default();
                for group in groups.iter().filter_map(|g| g.as_string()) {
                    id.ensure_group_feature(&mut self.session, &self.team).await?;
                    let group = self.session.ensure_app_group(&self.team, &app.name, group, None).await?;
                    self.session.assign_app_group(&self.team, &group, &id, None).await?;
                }
                self.session.v1_apply_capabilities_for_entitlements(&self.team, &id, &claimed).await?;
                self.app_ids = None;
                id
            }
        };
        let p = self.session.download_team_provisioning_profile(&self.team, &id, None).await?;
        Profile::parse(p.encoded_profile.as_ref())
    }

    fn max_certs(&self, ask: bool, apps: &[App]) -> MaxCertsBehavior<MaxCertsCallbackBox> {
        if !ask {
            return MaxCertsBehavior::Error;
        }
        let users: Vec<(String, Vec<u8>)> = apps.iter().map(|a| (a.name.clone(), a.signer.clone())).collect();
        let callback: MaxCertsCallbackBox = Box::new(move |list| Box::pin(which_certificates(list, users.clone())));
        MaxCertsBehavior::Prompt(callback)
    }

    /// Makes sure Tsugi has a certificate of its own, before anything is signed, and returns
    /// every certificate that is valid now. Making one can mean giving up another, and `apps`
    /// that were signed with that one stop opening.
    pub async fn certificates(&mut self, ask: bool, apps: &[App]) -> Result<Vec<Vec<u8>>> {
        let behavior = self.max_certs(ask, apps);
        let store = storage(&self.folder, "https://signing");
        let own = CertificateIdentity::retrieve(MACHINE, &self.account.email, &mut self.session, &self.team, &store, &behavior).await?;
        let list = self.session.list_ios_certs(&self.team).await?;
        let mut valid: Vec<Vec<u8>> = list.into_iter().filter_map(|c| c.cert_content).map(|c| c.as_ref().to_vec()).collect();
        valid.push(own.certificate.to_der().map_err(|e| fail(Code::Other, format!("certificate: {e}")))?);
        Ok(valid)
    }

    /// Signs the IPA or .app at `path` and returns the signed .app, once `certificates` has
    /// made sure of one.
    pub async fn sign(&mut self, path: PathBuf, on: impl Fn(f32)) -> Result<PathBuf> {
        let mut loader = SideloaderBuilder::<MaxCertsCallbackBox, ExtensionsBehaviorCallbackBox>::new(self.session.clone(), self.account.email.clone())
            .team_selection(TeamSelection::First)
            .storage(Box::new(storage(&self.folder, "https://signing")))
            .machine_name(MACHINE.into())
            .max_certs_behavior(MaxCertsBehavior::Error)
            // Extensions share the app's own profile, so each app takes one App ID.
            .extensions_behavior(ExtensionsBehaviorSelection::Fixed(ExtensionsBehavior::ReuseMain))
            .build();
        let on = &on;
        let (app, _) = loader
            .sign_app(path, Some(self.team.clone()), Some(|f: f32| async move { on(f) }), None, None)
            .await?;
        self.app_ids = None;
        Ok(app)
    }
}

async fn which_certificates(list: Vec<DevelopmentCertificate>, users: Vec<(String, Vec<u8>)>) -> std::result::Result<Option<Vec<String>>, Report> {
    let certs: Vec<Value> = list
        .iter()
        .map(|c| json!({
            "serial": c.serial_number, "name": c.name, "machine": c.machine_name,
            "apps": c.cert_content.as_ref().map(|d| users.iter().filter(|(_, s)| s == d.as_ref()).map(|(n, _)| n).collect::<Vec<_>>()),
            "expires": c.expiration_date.map(|d| crate::profile::unix(d.into())),
        }))
        .collect();
    match events::ask("certificates", json!({"certificates": certs})).await {
        Ok(a) => Ok(Some(a["revoke"].as_array().into_iter().flatten().filter_map(|v| v.as_str().map(str::to_string)).collect())),
        Err(e) => Err(report!(e).into()),
    }
}

impl From<&Fail> for Value {
    fn from(f: &Fail) -> Value {
        json!({"code": f.code, "message": f.message(), "detail": f.detail})
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn token_expiry_in_either_unit() {
        let year = (now() + 31_000_000) as u64;
        assert!(!expired(year) && !expired(year * 1000));
        assert!(expired(1_700_000_000) && expired(1_700_000_000_000));
    }
}
