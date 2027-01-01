//! A VPN for the browser alone: WireGuard, a network stack of its own and a SOCKS5 door, all in
//! the app. The secret key is handed over by the app at the start, stays in memory and is never
//! written or logged.

pub mod conf;
#[cfg(feature = "peer")]
pub mod peer;
pub mod socks;
pub mod stack;

use std::ffi::{CStr, c_char};
use std::sync::atomic::Ordering;
use std::sync::{Arc, Mutex};

use tokio::net::{TcpListener, TcpSocket};
use tokio::runtime::Runtime;

use conf::Conf;
use stack::Shared;

struct Running {
    runtime: Option<Runtime>,
    shared: Arc<Shared>,
    port: u16,
}
impl Drop for Running {
    fn drop(&mut self) {
        if let Some(r) = self.runtime.take() { r.shutdown_background(); }
    }
}
static RUNNING: Mutex<Option<Running>> = Mutex::new(None);

fn text<'a>(p: *const c_char) -> &'a str {
    if p.is_null() { "" } else { unsafe { CStr::from_ptr(p) }.to_str().unwrap_or("") }
}

/// The same place as before, if it can be had: open pages go on there.
pub async fn door(port: u16) -> std::io::Result<TcpListener> {
    for want in [port, 0] {
        let s = TcpSocket::new_v4()?;
        s.set_reuseaddr(true)?;
        if s.bind(([127, 0, 0, 1], want).into()).is_ok() && let Ok(l) = s.listen(256) { return Ok(l); }
    }
    Err(std::io::ErrorKind::AddrInUse.into())
}

/// 0 if the file can be used, else what is wrong with it (`conf::Wrong`).
///
/// # Safety
/// `conf` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_veil_check(conf: *const c_char) -> i32 {
    Conf::parse(text(conf)).map_or_else(|w| w as i32, |_| 0)
}

/// Starts it, instead of one that runs. The port of the door, or what is wrong.
///
/// # Safety
/// All are C strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_veil_start(conf: *const c_char, user: *const c_char, pass: *const c_char, port: u16) -> i32 {
    let conf = match Conf::parse(text(conf)) { Ok(c) => c, Err(w) => return w as i32 };
    let (user, pass) = (text(user).to_string(), text(pass).to_string());
    if user.is_empty() || pass.is_empty() || user.len() > 255 || pass.len() > 255 { return -9; }
    let mut running = RUNNING.lock().unwrap();
    *running = None;
    let Ok(runtime) = tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build() else { return -9 };
    let Ok(door) = runtime.block_on(door(port)) else { return -9 };
    let port = door.local_addr().map_or(0, |a| a.port());
    let (shared, (opens, asked)) = (Arc::new(Shared::default()), tokio::sync::mpsc::channel(64));
    let (a, b) = (shared.clone(), shared.clone());
    runtime.spawn(async move {
        // Without the internet there is no address for the other end yet.
        if stack::run(conf, asked, a.clone()).await.is_err() { a.state.store(stack::DOWN, Ordering::Relaxed); }
    });
    runtime.spawn(async move { let _ = socks::serve(door, user, pass, opens, b).await; });
    *running = Some(Running { runtime: Some(runtime), shared, port });
    port as i32
}

/// 0 on its way, 1 it stands, 2 it is gone, -1 it isn't running.
#[unsafe(no_mangle)]
pub extern "C" fn tsugi_veil_state() -> i32 {
    RUNNING.lock().unwrap().as_ref().map_or(-1, |r| r.shared.state.load(Ordering::Relaxed) as i32)
}

/// Whether its door still opens: iOS shuts such doors of an app that sleeps.
#[unsafe(no_mangle)]
pub extern "C" fn tsugi_veil_open() -> bool {
    let Some(port) = RUNNING.lock().unwrap().as_ref().map(|r| r.port) else { return false };
    std::net::TcpStream::connect_timeout(&([127, 0, 0, 1], port).into(), std::time::Duration::from_millis(300)).is_ok()
}

#[unsafe(no_mangle)]
pub extern "C" fn tsugi_veil_stop() {
    *RUNNING.lock().unwrap() = None;
}
