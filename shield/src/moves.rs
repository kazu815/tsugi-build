//! Whether a page may go where it is about to go. Ads take people away in many ways: a window
//! on any tap, a clear sheet over the page, a script that changes the address. What they have in
//! common is that nobody chose the place. So the question here is always: did the person?

use serde::{Deserialize, Serialize};

use crate::Shield;

#[derive(Deserialize, Default, Clone, Debug)]
#[serde(default)]
pub struct Move {
    pub to: String,
    /// The page it starts from.
    pub from: String,
    /// "typed", "back", "reload", "form", "link", "script", "window" (window.open) or "tab" (a link
    /// that opens a new tab).
    pub kind: String,
    /// It starts in a frame of another site and aims at the whole page.
    pub from_frame: bool,
    /// Where the visible link leads that was touched just now. Tsugi's own script says so, in a
    /// world the page can't reach.
    pub touched: Option<String>,
    /// The page is next to empty: a station on the way, like a short link.
    pub thin: bool,
    /// The server sent the browser on.
    pub redirect: bool,
    /// "strong", "normal" or "off".
    pub level: String,
    /// Sites this page may open, by the person's word.
    pub allowed: Vec<String>,
}

#[derive(Serialize, PartialEq, Debug)]
pub struct Answer {
    /// "allow", "stop" (and say so, with a button to go anyway) or "ask" first.
    pub r#do: &'static str,
    /// "ad", "elsewhere" or "app".
    pub why: &'static str,
}

const ALLOW: Answer = Answer { r#do: "allow", why: "" };

/// Where people sign in and pay for other sites. Going there and back is what those sites do.
const TRUSTED: [&str; 34] = [
    "accounts.google.com", "accounts.youtube.com", "appleid.apple.com", "idmsa.apple.com", "login.microsoftonline.com", "login.live.com",
    "github.com", "gitlab.com", "facebook.com", "twitter.com", "x.com", "discord.com", "access.line.me", "line.me", "login.yahoo.co.jp",
    "auth.login.yahoo.co.jp", "id.rakuten.co.jp", "login.account.rakuten.com", "account.nintendo.com", "accounts.nintendo.com",
    "my.account.sony.com", "steamcommunity.com", "id.unity.com", "login.unity.com", "auth0.com", "okta.com", "accounts.pixiv.net",
    "amazon.co.jp", "amazon.com", "paypal.com", "checkout.stripe.com", "pay.google.com", "paypay.ne.jp", "challenges.cloudflare.com",
];

pub fn site(url: &str) -> String {
    let host = host(url);
    addr::parse_domain_name(&host).ok().and_then(|d| d.root().map(str::to_string)).unwrap_or(host)
}

pub fn host(url: &str) -> String {
    let rest = url.split_once("://").map_or("", |(_, r)| r);
    let rest = rest.split(['/', '?', '#']).next().unwrap_or("");
    let rest = rest.rsplit('@').next().unwrap_or("");
    let end = if rest.starts_with('[') { rest.find(']').map_or(rest.len(), |i| i + 1) } else { rest.find(':').unwrap_or(rest.len()) };
    rest[..end].trim_end_matches('.').to_ascii_lowercase()
}

fn trusted(url: &str) -> bool {
    let host = host(url);
    url.starts_with("https://") && TRUSTED.iter().any(|t| host == *t || host.strip_suffix(t).is_some_and(|h| h.ends_with('.')))
}

/// The same place, whatever a script or the address bar did to the end of it.
fn meant(touched: &str, to: &str) -> bool {
    fn cut(u: &str) -> &str {
        u.split('#').next().unwrap_or(u).trim_end_matches('/')
    }
    cut(touched) == cut(to) || site(touched) == site(to) && !host(to).is_empty()
}

pub fn judge(shield: Option<&Shield>, m: &Move) -> Answer {
    let scheme = m.to.split_once(':').map_or("", |(s, _)| s).to_ascii_lowercase();
    if matches!(m.kind.as_str(), "typed" | "back" | "reload") {
        return ALLOW;
    }
    if matches!(scheme.as_str(), "about" | "blob" | "data" | "javascript" | "") {
        return ALLOW;
    }
    let chosen = m.touched.as_deref().is_some_and(|t| meant(t, &m.to));
    if scheme != "http" && scheme != "https" {
        // Another app. Nothing opens one without a question, and ads don't get to ask.
        let plain = m.touched.as_deref().is_some_and(|t| t == m.to);
        return Answer { r#do: if plain || m.level == "off" { "ask" } else { "stop" }, why: "app" };
    }
    if m.level == "off" || m.allowed.iter().any(|a| site(&m.to) == *a) {
        return ALLOW;
    }
    let own = site(&m.from) == site(&m.to);
    if !own && shield.is_some_and(|s| s.check(&m.to, &m.from, if matches!(m.kind.as_str(), "window" | "tab") { "popup" } else { "document" }).blocked) {
        return Answer { r#do: "stop", why: "ad" };
    }
    if m.level == "normal" || own || m.redirect || m.kind == "form" && !m.from_frame || m.from.is_empty() || !m.from.starts_with("http") {
        return ALLOW;
    }
    if trusted(&m.to) || trusted(&m.from) || chosen {
        return ALLOW;
    }
    if m.kind == "script" && m.thin && !m.from_frame {
        return ALLOW;
    }
    Answer { r#do: "stop", why: "elsewhere" }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn go(kind: &str, to: &str, change: impl FnOnce(&mut Move)) -> &'static str {
        let mut m = Move { to: to.into(), from: "https://news.example.co.jp/a".into(), kind: kind.into(), level: "strong".into(), ..Default::default() };
        change(&mut m);
        judge(None, &m).r#do
    }

    /// Passkeys rest on this: an ending that many share is nobody's own.
    #[test]
    fn shared_endings_belong_to_nobody() {
        for shared in ["com", "co.jp", "github.io", "pages.dev", "vercel.app", "localhost", "net"] {
            assert_eq!(site(&format!("https://x.{shared}/")), format!("x.{shared}"));
        }
        for own in ["pixiv.net", "example.co.jp", "me.github.io"] {
            assert_eq!(site(&format!("https://x.{own}/")), own);
        }
    }

    #[test]
    fn sites() {
        assert_eq!(site("https://a.b.example.co.jp:8080/x"), "example.co.jp");
        assert_eq!(site("https://user@evil.com:80@good.com/"), "good.com");
        assert_eq!(site("http://127.0.0.1:90/"), "127.0.0.1");
    }

    #[test]
    fn what_the_person_chose_goes_through() {
        assert_eq!(go("link", "https://other.com/x", |m| m.touched = Some("https://other.com/x".into())), "allow");
        assert_eq!(go("tab", "https://other.com/x", |m| m.touched = Some("https://other.com/x#y".into())), "allow");
        assert_eq!(go("typed", "https://other.com/", |_| ()), "allow");
        assert_eq!(go("form", "https://pay.other.com/", |_| ()), "allow");
        assert_eq!(go("script", "https://www.example.co.jp/b", |_| ()), "allow");
        assert_eq!(go("window", "https://accounts.google.com/o/oauth2", |_| ()), "allow");
        assert_eq!(go("script", "https://back.com/callback", |m| m.from = "https://accounts.google.com/x".into()), "allow");
        assert_eq!(go("script", "https://long.com/", |m| m.thin = true), "allow");
        assert_eq!(go("window", "https://other.com/", |m| m.allowed = vec!["other.com".into()]), "allow");
    }

    #[test]
    fn what_nobody_chose_does_not() {
        assert_eq!(go("window", "https://other.com/", |_| ()), "stop");
        assert_eq!(go("window", "https://other.com/", |m| m.touched = Some("https://www.example.co.jp/b".into())), "stop");
        assert_eq!(go("script", "https://other.com/", |_| ()), "stop");
        assert_eq!(go("script", "https://other.com/", |m| { m.thin = true; m.from_frame = true }), "stop");
        assert_eq!(go("tab", "https://other.com/", |_| ()), "stop");
        assert_eq!(go("window", "http://accounts.google.com/", |_| ()), "stop");
        assert_eq!(go("window", "https://accounts.google.com.evil.com/", |_| ()), "stop");
    }

    #[test]
    fn other_apps() {
        assert_eq!(go("script", "itms-apps://apps.apple.com/x", |_| ()), "stop");
        assert_eq!(go("link", "mailto:a@b.c", |m| m.touched = Some("mailto:a@b.c".into())), "ask");
        assert_eq!(go("link", "tel:1", |m| m.level = "off".into()), "ask");
    }
}
