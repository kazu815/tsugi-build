//! What Tsugi remembers between runs, in one JSON file in the app's private folder.
//! The Apple ID's password is never part of it: only the token Apple gives for it.

use std::io::Write;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::fail::Result;

#[derive(Serialize, Deserialize, Clone, Default)]
#[serde(default)]
pub struct State {
    pub account: Option<Account>,
    pub apps: Vec<App>,
    pub udid: Option<String>,
    pub device_name: Option<String>,
    pub last_run: Option<Run>,
    /// An IPA in the library that was being added when Tsugi had to replace itself first.
    pub pending: Option<String>,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct Account {
    pub email: String,
    pub adsid: String,
    pub token: isideload::auth::apple_account::AppToken,
    pub team_id: String,
    pub team_name: String,
    pub server: String,
}

#[derive(Serialize, Deserialize, Clone, Default)]
#[serde(default)]
pub struct App {
    /// The bundle ID the app was made with. The installed one is this plus the team's ID, and
    /// neither ever changes: that is what keeps an app from splitting in two.
    pub original_id: String,
    pub bundle_id: String,
    pub name: String,
    pub version: String,
    pub is_self: bool,
    /// The team that signed the installed copy, and the ID its profile is for. Written down for
    /// Tsugi alone: the program that installed it chose both.
    pub team: String,
    pub app_id: String,
    /// File name in the library: the IPA as the person gave it.
    pub ipa: Option<String>,
    pub icon: Option<String>,
    /// SHA-256 of the certificate the installed copy is signed with, and its bytes.
    #[serde(with = "b64")]
    pub signer: Vec<u8>,
    /// The entitlements in its signature, as an XML property list.
    pub claimed: String,
    /// The profile it runs under now.
    pub profile: Option<String>,
    pub expires: i64,
    pub renewed: i64,
    /// Profiles this one replaced, still on the iPad.
    pub older: Vec<String>,
    pub installed: bool,
    pub problem: Option<Problem>,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct Problem {
    pub at: i64,
    pub message: String,
    pub detail: String,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct Run {
    pub at: i64,
    pub ok: bool,
    pub message: String,
    pub route: Option<crate::link::Route>,
}

impl App {
    pub fn claimed(&self) -> plist::Dictionary {
        plist::from_bytes(self.claimed.as_bytes()).unwrap_or_default()
    }
}

pub fn xml(d: &plist::Dictionary) -> String {
    let mut out = Vec::new();
    let _ = plist::to_writer_xml(&mut out, d);
    String::from_utf8(out).unwrap_or_default()
}

mod b64 {
    use base64::prelude::*;
    use serde::{Deserialize, Deserializer, Serializer};
    pub fn serialize<S: Serializer>(v: &[u8], s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(&BASE64_STANDARD.encode(v))
    }
    pub fn deserialize<'d, D: Deserializer<'d>>(d: D) -> Result<Vec<u8>, D::Error> {
        BASE64_STANDARD.decode(String::deserialize(d)?).map_err(serde::de::Error::custom)
    }
}

pub struct Store {
    path: PathBuf,
    pub state: State,
}

impl Store {
    pub fn open(folder: &Path) -> Self {
        let path = folder.join("state.json");
        let state = match std::fs::read(&path) {
            Ok(data) => serde_json::from_slice(&data).unwrap_or_else(|e| {
                // Keep what couldn't be read rather than write over it.
                crate::events::log(format!("記録を読めませんでした: {e}"));
                let _ = std::fs::rename(&path, folder.join("state.broken.json"));
                State::default()
            }),
            Err(_) => State::default(),
        };
        Self { path, state }
    }

    pub fn save(&self) -> Result<()> {
        write_private(&self.path, &serde_json::to_vec_pretty(&self.state).unwrap())
    }
}

/// Writes whole or not at all, readable by this app only.
pub fn write_private(path: &Path, data: &[u8]) -> Result<()> {
    use std::os::unix::fs::OpenOptionsExt;
    let part = path.with_extension("part");
    let _ = std::fs::remove_file(&part);
    let mut f = std::fs::OpenOptions::new().create_new(true).write(true).mode(0o600).open(&part)?;
    f.write_all(data)?;
    f.sync_all()?;
    std::fs::rename(&part, path)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn state_survives_and_damage_is_set_aside() {
        let dir = std::env::temp_dir().join(format!("tsugi-store-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = Store::open(&dir);
        s.state.apps.push(App { original_id: "a.b".into(), signer: vec![1, 2], ..Default::default() });
        s.save().unwrap();
        assert_eq!(Store::open(&dir).state.apps[0].signer, [1, 2]);
        // A record from an older build, with fields missing, still opens.
        std::fs::write(dir.join("state.json"), r#"{"apps":[{"original_id":"x"}]}"#).unwrap();
        assert_eq!(Store::open(&dir).state.apps[0].original_id, "x");
        std::fs::write(dir.join("state.json"), "{").unwrap();
        assert!(Store::open(&dir).state.apps.is_empty());
        assert!(dir.join("state.broken.json").exists());
        std::fs::remove_dir_all(dir).unwrap();
    }
}
