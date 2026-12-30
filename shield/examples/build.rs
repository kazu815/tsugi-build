//! cargo run --release --example build FOLDER: turns fetched lists into what the app ships with.
use std::ffi::{CStr, CString};
fn main() {
    let folder = CString::new(std::env::args().nth(1).expect("a folder")).unwrap();
    let t = std::time::Instant::now();
    let said = unsafe { CStr::from_ptr(tsugi_shield::ffi::tsugi_shield_build(folder.as_ptr())) }.to_str().unwrap().to_string();
    println!("{said} {:?}", t.elapsed());
    assert!(!said.contains("error"));
    let t = std::time::Instant::now();
    assert!(!unsafe { tsugi_shield::ffi::tsugi_shield_open(folder.as_ptr()) }.is_null());
    println!("open {:?}", t.elapsed());
}
