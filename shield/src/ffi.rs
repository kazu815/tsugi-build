//! The C side: a pointer to the shield, JSON text back. Every text returned is freed with
//! `tsugi_shield_free`.

use std::ffi::{CStr, CString, c_char};
use std::path::Path;

use serde_json::json;

use crate::face::Faces;
use crate::{Shield, moves, webkit};

fn text<'a>(p: *const c_char) -> &'a str {
    if p.is_null() { "" } else { unsafe { CStr::from_ptr(p) }.to_str().unwrap_or("") }
}

fn give(s: String) -> *mut c_char {
    CString::new(s).unwrap_or_default().into_raw()
}

/// Reads `folder/lists.json` and what it names, and writes `engine.dat` and `rules-N.json`
/// (for WebKit) into the same folder. Returns {"rules": [counts]} or {"error": text}.
///
/// # Safety
/// `folder` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_build(folder: *const c_char) -> *mut c_char {
    let folder = Path::new(text(folder));
    let done = || -> Result<Vec<usize>, String> {
        let (shield, lists) = Shield::build(folder)?;
        shield.save(folder)?;
        webkit::write(&lists, folder)
    };
    give(match done() {
        Ok(rules) => json!({"rules": rules}).to_string(),
        Err(e) => json!({"error": e}).to_string(),
    })
}

/// Null if there is nothing (readable) in the folder yet.
///
/// # Safety
/// `folder` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_open(folder: *const c_char) -> *mut Shield {
    match Shield::open(Path::new(text(folder))) {
        Ok(s) => Box::into_raw(Box::new(s)),
        Err(_) => std::ptr::null_mut(),
    }
}

/// # Safety
/// `shield` comes from `tsugi_shield_open` and isn't used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_close(shield: *mut Shield) {
    if !shield.is_null() {
        drop(unsafe { Box::from_raw(shield) });
    }
}

/// # Safety
/// `shield` comes from `tsugi_shield_open`; `url` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_page(shield: *const Shield, url: *const c_char) -> *mut c_char {
    let page = unsafe { shield.as_ref() }.map(|s| s.page(text(url))).unwrap_or_default();
    give(serde_json::to_string(&page).unwrap_or_default())
}

/// What takes the place of `/*DOUBLES*/[]` in page.js.
///
/// # Safety
/// `shield` comes from `tsugi_shield_open`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_doubles(shield: *const Shield) -> *mut c_char {
    give(unsafe { shield.as_ref() }.map_or("[]".into(), |s| s.doubles().to_string()))
}

/// `names` is {"classes": [], "ids": [], "keep": []}. Returns a list of selectors.
///
/// # Safety
/// `shield` comes from `tsugi_shield_open`; `names` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_more(shield: *const Shield, names: *const c_char) -> *mut c_char {
    #[derive(serde::Deserialize, Default)]
    #[serde(default)]
    struct Names {
        classes: Vec<String>,
        ids: Vec<String>,
        keep: Vec<String>,
    }
    let n: Names = serde_json::from_str(text(names)).unwrap_or_default();
    let found = unsafe { shield.as_ref() }.map(|s| s.more(&n.classes, &n.ids, &n.keep)).unwrap_or_default();
    give(serde_json::to_string(&found).unwrap_or_default())
}

/// # Safety
/// `shield` comes from `tsugi_shield_open`; the rest are C strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_check(shield: *const Shield, url: *const c_char, page: *const c_char, kind: *const c_char) -> *mut c_char {
    let v = unsafe { shield.as_ref() }.map(|s| s.check(text(url), text(page), text(kind))).unwrap_or_default();
    give(serde_json::to_string(&v).unwrap_or_default())
}

/// `request` is a `moves::Move`; the answer a `moves::Answer`. Works without a shield, too.
///
/// # Safety
/// `shield` is null or comes from `tsugi_shield_open`; `request` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_move(shield: *const Shield, request: *const c_char) -> *mut c_char {
    let m: moves::Move = serde_json::from_str(text(request)).unwrap_or_default();
    give(serde_json::to_string(&moves::judge(unsafe { shield.as_ref() }, &m)).unwrap_or_default())
}

/// The part of an address that says whose it is: example.co.jp of https://www.example.co.jp/x.
///
/// # Safety
/// `url` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_site(url: *const c_char) -> *mut c_char {
    give(moves::site(text(url)))
}

/// # Safety
/// `s` comes from one of the functions above and isn't used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_shield_free(s: *mut c_char) {
    if !s.is_null() {
        drop(unsafe { CString::from_raw(s) });
    }
}

/// Reads faces with the two models in `folder` (detector.tflite and landmarks.tflite). Null if they don't open.
///
/// # Safety
/// `folder` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_faces_open(folder: *const c_char) -> *mut Faces {
    let folder = Path::new(text(folder));
    let read = |n: &str| std::fs::read(folder.join(n)).unwrap_or_default();
    Faces::open(&read("detector.tflite"), &read("landmarks.tflite")).map_or(std::ptr::null_mut(), |f| Box::into_raw(Box::new(f)))
}

/// # Safety
/// `faces` comes from `tsugi_faces_open` and isn't used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_faces_close(faces: *mut Faces) {
    if !faces.is_null() {
        drop(unsafe { Box::from_raw(faces) });
    }
}

/// Looks for a face in a picture (four bytes a point: blue, green, red, one more), `fov` degrees
/// wide along its longer side. True if it was read; then `out` holds eye x y z in millimetres,
/// line x y z, how open the eyes are, the mouth's gap, light and red, and the face's size.
///
/// # Safety
/// `faces` comes from `tsugi_faces_open` and is used by one thread at a time; `bgra` holds
/// `stride` × `height` bytes; `out` has room for eleven numbers.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_faces_look(faces: *mut Faces, bgra: *const u8, width: usize, height: usize, stride: usize, fov: f32, out: *mut f32) -> bool {
    let Some(faces) = (unsafe { faces.as_mut() }) else { return false };
    if bgra.is_null() || out.is_null() {
        return false;
    }
    let picture = unsafe { std::slice::from_raw_parts(bgra, stride * height) };
    let Some(s) = faces.look(picture, width, height, stride, fov) else { return false };
    let all = [s.eye[0], s.eye[1], s.eye[2], s.line[0], s.line[1], s.line[2], s.open, s.mouth.gap, s.mouth.light, s.mouth.red, s.size];
    unsafe { std::ptr::copy_nonoverlapping(all.as_ptr(), out, all.len()) };
    true
}
