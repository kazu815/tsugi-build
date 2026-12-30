//! Provisioning profiles: what one allows, and whether a new one can stand in for the one an
//! installed app was signed with. When it can, renewing the app is only a matter of installing
//! the new profile: the app itself isn't touched and doesn't quit.

use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

use apple_codesign_quick::ProvisioningProfile;
use plist::{Dictionary, Value};

use crate::fail::{Code, Result, fail};

#[derive(Debug, Clone)]
pub struct Profile {
    pub raw: Vec<u8>,
    pub uuid: String,
    pub team_id: String,
    pub created: i64,
    pub expires: i64,
    pub certs: Vec<Vec<u8>>,
    pub entitlements: Dictionary,
    pub devices: Vec<String>,
}

pub fn unix(t: SystemTime) -> i64 {
    match t.duration_since(UNIX_EPOCH) {
        Ok(d) => d.as_secs() as i64,
        Err(e) => -(e.duration().as_secs() as i64),
    }
}

pub fn now() -> i64 {
    unix(SystemTime::now())
}

impl Profile {
    pub fn parse(raw: &[u8]) -> Result<Self> {
        let bad = |what: &str| fail(Code::Other, format!("provisioning profile: {what}"));
        let p = ProvisioningProfile::parse(raw).map_err(|e| bad(&e.to_string()))?;
        let d = p.plist();
        let date = |key: &str| {
            d.get(key).and_then(Value::as_date).map(|x| unix(x.into())).ok_or_else(|| bad(&format!("no {key}")))
        };
        Ok(Self {
            uuid: d.get("UUID").and_then(Value::as_string).ok_or_else(|| bad("no UUID"))?.to_string(),
            team_id: p.team_id().to_string(),
            created: date("CreationDate")?,
            expires: date("ExpirationDate")?,
            certs: array(d, "DeveloperCertificates").filter_map(|v| v.as_data().map(<[u8]>::to_vec)).collect(),
            devices: array(d, "ProvisionedDevices").filter_map(|v| v.as_string().map(str::to_string)).collect(),
            entitlements: p.entitlements().clone(),
            raw: raw.to_vec(),
        })
    }

    /// `TEAMID.bundle.id`
    pub fn application_identifier(&self) -> &str {
        self.entitlements.get("application-identifier").and_then(Value::as_string).unwrap_or("")
    }

    pub fn bundle_id(&self) -> &str {
        self.application_identifier().split_once('.').map_or("", |(_, id)| id)
    }
}

fn array<'a>(d: &'a Dictionary, key: &str) -> impl Iterator<Item = &'a Value> {
    d.get(key).and_then(Value::as_array).into_iter().flatten()
}

/// The certificate an app's executable was signed with: the one of `certs` its signature holds.
pub fn signer_of(executable: &Path, certs: &[Vec<u8>]) -> Result<Option<Vec<u8>>> {
    let data = std::fs::read(executable)?;
    Ok(certs.iter().find(|c| memchr::memmem::find(&data, c).is_some()).cloned())
}

/// Why `new` can't take over from the profile an installed app runs under, if it can't.
/// `signer` is the certificate the app is signed with, `claimed` the entitlements in its signature.
pub fn cannot_replace(new: &Profile, app_id: &str, signer: &[u8], claimed: &Dictionary, udid: Option<&str>) -> Option<String> {
    if new.application_identifier() != app_id {
        return Some(format!("it is for {}", new.application_identifier()));
    }
    if !new.certs.iter().any(|c| c == signer) {
        return Some("it doesn't hold the certificate the app is signed with".into());
    }
    if let Some(udid) = udid
        && !new.devices.is_empty()
        && !new.devices.iter().any(|d| d.eq_ignore_ascii_case(udid))
    {
        return Some("this iPad isn't in it".into());
    }
    for (key, value) in claimed {
        if !new.entitlements.get(key).is_some_and(|granted| grants(granted, value)) {
            return Some(format!("it doesn't grant {key}"));
        }
    }
    None
}

/// Whether a profile's entitlement covers what an app claims, `*` at the end included.
fn grants(granted: &Value, claimed: &Value) -> bool {
    match (granted, claimed) {
        (Value::String(g), Value::String(c)) => g == c || g.strip_suffix('*').is_some_and(|p| c.starts_with(p)),
        (Value::Array(g), Value::Array(c)) => c.iter().all(|c| g.iter().any(|g| grants(g, c))),
        (Value::Array(g), c) => g.iter().any(|g| grants(g, c)),
        (g, c) => g == c,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn profile(ent: &[(&str, Value)]) -> Profile {
        Profile {
            raw: vec![], uuid: "U".into(), team_id: "TEAM".into(), created: 0, expires: 100,
            certs: vec![vec![1, 2, 3]], devices: vec!["AAAA-1".into()],
            entitlements: ent.iter().map(|(k, v)| (k.to_string(), v.clone())).collect(),
        }
    }
    fn s(v: &str) -> Value { Value::String(v.into()) }

    #[test]
    fn a_profile_replaces_only_its_like() {
        let base = [("application-identifier", s("TEAM.a.b")), ("get-task-allow", Value::Boolean(true)),
                    ("keychain-access-groups", Value::Array(vec![s("TEAM.*")]))];
        let new = profile(&base);
        let claimed: Dictionary = [("application-identifier", s("TEAM.a.b")), ("get-task-allow", Value::Boolean(true)),
                    ("keychain-access-groups", Value::Array(vec![s("TEAM.a.b")]))]
            .into_iter().map(|(k, v)| (k.to_string(), v)).collect();
        let check = |new: &Profile, signer: &[u8], claimed: &Dictionary, udid| cannot_replace(new, "TEAM.a.b", signer, claimed, udid);
        assert_eq!(check(&new, &[1, 2, 3], &claimed, Some("aaaa-1")), None);
        assert!(check(&new, &[9], &claimed, None).unwrap().contains("certificate"));
        assert!(check(&new, &[1, 2, 3], &claimed, Some("other")).unwrap().contains("iPad"));
        let mut more = claimed.clone();
        more.insert("com.apple.developer.x".into(), Value::Boolean(true));
        assert!(check(&new, &[1, 2, 3], &more, None).unwrap().contains("com.apple.developer.x"));
        assert!(cannot_replace(&new, "TEAM.other", &[1, 2, 3], &claimed, None).is_some());
    }

    #[test]
    fn groups_must_match() {
        assert!(!grants(&Value::Array(vec![s("group.a")]), &Value::Array(vec![s("group.a"), s("group.b")])));
        assert!(!grants(&s("TEAM.a"), &s("TEAM.ab")));
    }
}
