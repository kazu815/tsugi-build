//! The IPAs Tsugi keeps, and what it reads out of them.

use std::io::Read;
use std::path::{Path, PathBuf};

use plist::{Dictionary, Value};

use crate::fail::{Code, Result, fail};

pub struct Facts {
    pub bundle_id: String,
    pub name: String,
    pub version: String,
    pub icon: Option<Vec<u8>>,
}

fn bad(e: impl std::fmt::Display) -> crate::fail::Fail {
    fail(Code::BadIpa, e.to_string())
}

/// Reads an IPA's Info.plist and picks its largest icon, without unpacking the rest.
pub fn inspect(ipa: &Path) -> Result<Facts> {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(ipa)?).map_err(bad)?;
    let names: Vec<String> = zip.file_names().filter_map(|n| n.ok().map(|n| n.to_string())).collect();
    let info_name = names
        .iter()
        .find(|n| {
            let parts: Vec<_> = n.split('/').collect();
            matches!(parts[..], ["Payload", app, "Info.plist"] if app.ends_with(".app"))
        })
        .cloned()
        .ok_or_else(|| bad("no Payload/*.app/Info.plist"))?;
    let mut data = Vec::new();
    zip.by_name(&info_name).map_err(bad)?.read_to_end(&mut data)?;
    let info: Dictionary = plist::from_bytes(&data).map_err(bad)?;
    let text = |key: &str| info.get(key).and_then(Value::as_string).map(str::to_string);

    let folder = info_name.trim_end_matches("Info.plist").to_string();
    let icon = names
        .into_iter()
        .filter(|n| n.strip_prefix(&folder).is_some_and(|f| f.starts_with("AppIcon") && f.ends_with(".png") && !f.contains('/')))
        .filter_map(|n| zip.by_name(&n).ok().map(|f| (f.size(), n)))
        .max()
        .and_then(|(_, n)| {
            let mut data = Vec::new();
            zip.by_name(&n).ok()?.read_to_end(&mut data).ok()?;
            Some(data)
        });
    Ok(Facts {
        bundle_id: text("CFBundleIdentifier").ok_or_else(|| bad("no CFBundleIdentifier"))?,
        name: text("CFBundleDisplayName").or_else(|| text("CFBundleName")).unwrap_or_else(|| "App".into()),
        version: text("CFBundleShortVersionString").or_else(|| text("CFBundleVersion")).unwrap_or_default(),
        icon,
    })
}

/// What a file is, whatever it's called: downloads lose their names, and zips hold IPAs.
#[derive(Debug, PartialEq, Eq, Clone, Copy)]
pub enum Kind {
    Ipa,
    /// A zip with one IPA in it.
    Wrapped,
    Pairing,
    Unknown,
}

pub fn identify(file: &Path) -> Kind {
    let Ok(f) = std::fs::File::open(file) else { return Kind::Unknown };
    if let Ok(zip) = zip::ZipArchive::new(f) {
        let names: Vec<String> = zip.file_names().filter_map(|n| n.ok().map(|n| n.to_string())).collect();
        return if names.iter().any(|n| n.starts_with("Payload/") && n.contains(".app/")) {
            Kind::Ipa
        } else if names.iter().any(|n| inner(n)) {
            Kind::Wrapped
        } else {
            Kind::Unknown
        };
    }
    // Pairing records are small; games aren't read into memory to find out.
    let small = std::fs::metadata(file).is_ok_and(|m| m.len() < 1 << 20);
    match small.then(|| std::fs::read(file).ok()).flatten() {
        Some(data) if !crate::pairing::Records::parse(&data).is_empty() => Kind::Pairing,
        _ => Kind::Unknown,
    }
}

fn inner(name: &str) -> bool {
    name.to_ascii_lowercase().ends_with(".ipa") && !name.starts_with("__MACOSX")
}

/// Takes the IPA out of a zip.
pub fn unwrap(file: &Path, into: &Path) -> Result<()> {
    let mut zip = zip::ZipArchive::new(std::fs::File::open(file)?).map_err(bad)?;
    let name = zip.file_names().filter_map(|n| n.ok().map(|n| n.to_string())).find(|n| inner(n)).ok_or_else(|| bad("no IPA in the zip"))?;
    std::io::copy(&mut zip.by_name(&name).map_err(bad)?, &mut std::fs::File::create(into)?)?;
    Ok(())
}

/// A file name for an app's IPA that can't lead out of the library.
pub fn file_name(bundle_id: &str) -> String {
    let safe: String = bundle_id.chars().map(|c| if c.is_ascii_alphanumeric() || ".-_".contains(c) { c } else { '_' }).collect();
    format!("{}.ipa", safe.trim_start_matches('.'))
}

pub fn read_info(app: &Path) -> Result<Dictionary> {
    plist::from_file(app.join("Info.plist")).map_err(bad)
}

pub fn executable(app: &Path) -> Result<PathBuf> {
    let info = read_info(app)?;
    let name = info.get("CFBundleExecutable").and_then(Value::as_string).ok_or_else(|| bad("no CFBundleExecutable"))?;
    Ok(app.join(name))
}

/// Copies the running app out of its bundle and gives it back its original bundle ID, so it can
/// be signed as if it came from its IPA. What the last signing added is left behind.
pub fn stage_self(bundle: &Path, original_id: &str, installed_id: &str, into: &Path) -> Result<PathBuf> {
    let name = bundle.file_name().ok_or_else(|| bad("bundle path"))?;
    let app = into.join(name);
    if into.exists() {
        std::fs::remove_dir_all(into)?;
    }
    copy(bundle, &app)?;
    restore_ids(&app, original_id, installed_id)?;
    Ok(app)
}

fn copy(from: &Path, to: &Path) -> Result<()> {
    std::fs::create_dir_all(to)?;
    for entry in std::fs::read_dir(from)? {
        let entry = entry?;
        let name = entry.file_name();
        if name == "_CodeSignature" || name == "embedded.mobileprovision" || name == "SC_Info" {
            continue;
        }
        let (source, target) = (entry.path(), to.join(&name));
        if entry.file_type()?.is_dir() {
            copy(&source, &target)?;
        } else {
            std::fs::copy(&source, &target)?;
            // The bundle is read-only; the copy has to take a new signature.
            use std::os::unix::fs::PermissionsExt;
            let mode = std::fs::metadata(&target)?.permissions().mode();
            std::fs::set_permissions(&target, std::fs::Permissions::from_mode(mode | 0o600))?;
        }
    }
    Ok(())
}

fn restore_ids(app: &Path, original_id: &str, installed_id: &str) -> Result<()> {
    let path = app.join("Info.plist");
    let mut info = read_info(app)?;
    let id = info.get("CFBundleIdentifier").and_then(Value::as_string).unwrap_or_default().to_string();
    if let Some(rest) = id.strip_prefix(installed_id) {
        info.insert("CFBundleIdentifier".into(), Value::String(format!("{original_id}{rest}")));
        plist::to_file_binary(&path, &info).map_err(bad)?;
    }
    if let Ok(plugins) = std::fs::read_dir(app.join("PlugIns")) {
        for p in plugins.flatten().filter(|p| p.path().join("Info.plist").exists()) {
            restore_ids(&p.path(), original_id, installed_id)?;
        }
    }
    Ok(())
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use std::io::Write;

    pub fn make_ipa(path: &Path, id: &str, executable: &[u8]) {
        let mut info = Dictionary::new();
        for (k, v) in [("CFBundleIdentifier", id), ("CFBundleName", "Game"), ("CFBundleDisplayName", "ゲーム"),
                       ("CFBundleShortVersionString", "1.2"), ("CFBundleExecutable", "Game"), ("CFBundlePackageType", "APPL")] {
            info.insert(k.into(), Value::String(v.into()));
        }
        let mut data = Vec::new();
        plist::to_writer_binary(&mut data, &info).unwrap();
        let mut zip = zip::ZipWriter::new(std::fs::File::create(path).unwrap());
        let o = zip::write::SimpleFileOptions::default();
        for (name, body) in [("Payload/Game.app/Info.plist", &data[..]), ("Payload/Game.app/Game", executable),
                             ("Payload/Game.app/AppIcon60x60@2x.png", b"small"), ("Payload/Game.app/AppIcon76x76@2x~ipad.png", b"larger"),
                             ("Payload/Game.app/Data/level0", b"data")] {
            zip.start_file(name, o).unwrap();
            zip.write_all(body).unwrap();
        }
        zip.finish().unwrap();
    }

    #[test]
    fn files_are_known_by_what_is_in_them() {
        let dir = std::env::temp_dir().join(format!("tsugi-kind-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let ipa = dir.join("game.bin");
        make_ipa(&ipa, "com.me.game", b"x");
        assert_eq!(identify(&ipa), Kind::Ipa);
        let zip = dir.join("game.zip");
        let mut z = zip::ZipWriter::new(std::fs::File::create(&zip).unwrap());
        z.start_file("folder/Game.ipa", zip::write::SimpleFileOptions::default()).unwrap();
        z.write_all(&std::fs::read(&ipa).unwrap()).unwrap();
        z.finish().unwrap();
        assert_eq!(identify(&zip), Kind::Wrapped);
        let out = dir.join("out.ipa");
        unwrap(&zip, &out).unwrap();
        assert_eq!(inspect(&out).unwrap().bundle_id, "com.me.game");
        let other = dir.join("notes.plist");
        std::fs::write(&other, b"<plist><dict/></plist>").unwrap();
        assert_eq!(identify(&other), Kind::Unknown);
        assert_eq!(identify(&dir.join("missing")), Kind::Unknown);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn an_ipa_says_what_it_is() {
        let path = std::env::temp_dir().join(format!("tsugi-ipa-{}.ipa", std::process::id()));
        make_ipa(&path, "com.me.game", b"x");
        let f = inspect(&path).unwrap();
        assert_eq!((f.bundle_id.as_str(), f.name.as_str(), f.version.as_str()), ("com.me.game", "ゲーム", "1.2"));
        assert_eq!(f.icon.unwrap(), b"larger");
        std::fs::write(&path, b"not a zip").unwrap();
        assert_eq!(inspect(&path).err().unwrap().code, Code::BadIpa);
        std::fs::remove_file(path).unwrap();
        assert_eq!(file_name("../../a b"), "_.._a_b.ipa");
    }

    #[test]
    fn staging_gives_the_original_id_back() {
        let dir = std::env::temp_dir().join(format!("tsugi-stage-{}", std::process::id()));
        let app = dir.join("Tsugi.app");
        std::fs::create_dir_all(app.join("_CodeSignature")).unwrap();
        std::fs::create_dir_all(app.join("PlugIns/W.appex")).unwrap();
        for (at, id) in [("Info.plist", "a.b.TEAM"), ("PlugIns/W.appex/Info.plist", "a.b.TEAM.w")] {
            let mut d = Dictionary::new();
            d.insert("CFBundleIdentifier".into(), Value::String(id.into()));
            plist::to_file_xml(app.join(at), &d).unwrap();
        }
        std::fs::write(app.join("embedded.mobileprovision"), b"x").unwrap();
        let out = stage_self(&app, "a.b", "a.b.TEAM", &dir.join("stage")).unwrap();
        assert!(!out.join("_CodeSignature").exists() && !out.join("embedded.mobileprovision").exists());
        let id = |p: &str| read_info(&out.join(p)).unwrap().get("CFBundleIdentifier").unwrap().as_string().unwrap().to_string();
        assert_eq!((id("").as_str(), id("PlugIns/W.appex").as_str()), ("a.b", "a.b.w"));
        std::fs::remove_dir_all(dir).unwrap();
    }
}
