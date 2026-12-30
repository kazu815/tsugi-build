//! The C interface: `tsugi_start` once, then JSON calls answered through the same callback.

use std::ffi::{CStr, CString, c_char, c_void};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, OnceLock};

use serde_json::{Value, json};
use tokio::runtime::Runtime;
use tokio::task::AbortHandle;
use tracing_subscriber::layer::SubscriberExt;

use crate::engine::{Engine, Me};
use crate::events;
use crate::fail::{Code, Fail, Result, fail};

/// Called from any thread with a JSON object that is valid only during the call.
pub type Callback = extern "C" fn(context: *mut c_void, json: *const c_char);

struct Context(*mut c_void);
unsafe impl Send for Context {}
unsafe impl Sync for Context {}
impl Context {
    fn get(&self) -> *mut c_void {
        self.0
    }
}

struct Running {
    runtime: Runtime,
    engine: Arc<Engine>,
    calls: Mutex<Vec<(u64, AbortHandle)>>,
}

static RUNNING: OnceLock<Running> = OnceLock::new();

fn text<'a>(p: *const c_char) -> Option<&'a str> {
    if p.is_null() { None } else { unsafe { CStr::from_ptr(p) }.to_str().ok() }
}

/// `options`: {"folder", "bundle", "device_name"}. Returns 0, or 1 if the engine can't start.
///
/// # Safety
/// `options` is a C string; `callback` and `context` stay valid as long as the process.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_start(options: *const c_char, callback: Callback, context: *mut c_void) -> i32 {
    let context = Context(context);
    events::set_sink(Box::new(move |v| {
        if let Ok(s) = CString::new(v.to_string()) {
            callback(context.get(), s.as_ptr());
        }
    }));
    let _ = tracing::subscriber::set_global_default(tracing_subscriber::registry().with(events::Forward));
    let _ = isideload::init();
    // A connection that the other side has closed is an error to report, not the end of the app.
    unsafe { libc::signal(libc::SIGPIPE, libc::SIG_IGN) };
    let before = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |p| {
        events::log(format!("panic: {}", p.location().map(|l| format!("{}:{}", l.file(), l.line())).unwrap_or_default()));
        before(p);
    }));

    let start = || -> Result<Running> {
        let o: Value = text(options).and_then(|t| serde_json::from_str(t).ok()).ok_or_else(|| fail(Code::Other, "options"))?;
        let folder = o["folder"].as_str().ok_or_else(|| fail(Code::Other, "folder"))?;
        std::fs::create_dir_all(folder)?;
        let me = o["bundle"].as_str().map(|b| Me {
            bundle: PathBuf::from(b),
            device_name: o["device_name"].as_str().unwrap_or("iPad").to_string(),
        });
        Ok(Running {
            runtime: tokio::runtime::Builder::new_multi_thread().worker_threads(3).thread_stack_size(16 << 20).enable_all().build()?,
            engine: Arc::new(Engine::open(Path::new(folder), me)?),
            calls: Mutex::default(),
        })
    };
    if RUNNING.get().is_some() {
        return 0;
    }
    match start() {
        Ok(r) => {
            let _ = RUNNING.set(r);
            0
        }
        Err(e) => {
            events::log(e.to_string());
            1
        }
    }
}

/// Starts `{"do": name, ...}`. Its end comes as {"type":"result","call":id,"ok":...} or "error".
///
/// # Safety
/// `request` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_call(call: u64, request: *const c_char) {
    let request: Value = text(request).and_then(|t| serde_json::from_str(t).ok()).unwrap_or(Value::Null);
    let Some(r) = RUNNING.get() else {
        return finish(call, Err(fail(Code::Other, "the engine isn't running")));
    };
    let engine = r.engine.clone();
    let task = r.runtime.spawn(async move { run(&engine, &request).await });
    let mut calls = r.calls.lock().unwrap();
    calls.push((call, task.abort_handle()));
    drop(calls);
    r.runtime.spawn(async move {
        let result = match task.await {
            Ok(result) => result,
            Err(e) if e.is_cancelled() => Err(fail(Code::Cancelled, "stopped")),
            Err(e) => Err(fail(Code::Broken, format!("the engine failed: {e}"))),
        };
        if let Some(r) = RUNNING.get() {
            r.calls.lock().unwrap().retain(|(id, _)| *id != call);
        }
        finish(call, result);
    });
}

fn finish(call: u64, result: Result<Value>) {
    events::send(match result {
        Ok(v) => json!({"type": "result", "call": call, "ok": v}),
        Err(e) => json!({"type": "result", "call": call, "error": Value::from(&e)}),
    });
}

async fn run(engine: &Engine, r: &Value) -> Result<Value> {
    let arg = |key: &str| r[key].as_str().ok_or_else(|| Fail { code: Code::Other, detail: format!("missing {key}") });
    match r["do"].as_str().unwrap_or_default() {
        "status" => Ok(engine.status().await),
        "import_pairing" => engine.import_pairing(Path::new(arg("path")?)).await,
        "pair" => engine.pair_with_self(arg("name")?).await,
        "sign_in" => engine.sign_in(arg("email")?, arg("password")?).await,
        "sign_out" => engine.sign_out().await,
        "check_link" => engine.check_link().await,
        "identify" => Ok(json!({"kind": match crate::library::identify(Path::new(arg("path")?)) {
            crate::library::Kind::Ipa | crate::library::Kind::Wrapped => "ipa",
            crate::library::Kind::Pairing => "pairing",
            crate::library::Kind::Unknown => "unknown",
        }})),
        #[cfg(debug_assertions)]
        "panic" => panic!("asked to"),
        "resume" => engine.resume().await,
        "add_app" => engine.add_app(Path::new(arg("path")?)).await,
        "forget_app" => engine.forget_app(arg("id")?).await,
        "renew" => engine.renew(r["force"].as_bool().unwrap_or(false), r["ask"].as_bool().unwrap_or(false), r["quiet"].as_bool().unwrap_or(false)).await,
        "wireguard" => Ok(json!({"config": engine.wireguard_config()?})),
        other => Err(fail(Code::Other, format!("unknown request {other}"))),
    }
}

/// Answers a prompt. `null` gives up.
///
/// # Safety
/// `answer` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_answer(prompt: u64, answer: *const c_char) {
    events::answer(prompt, text(answer).and_then(|t| serde_json::from_str(t).ok()).unwrap_or(Value::Null));
}

#[unsafe(no_mangle)]
pub extern "C" fn tsugi_cancel(call: u64) {
    if let Some(r) = RUNNING.get()
        && let Some((_, task)) = r.calls.lock().unwrap().iter().find(|(id, _)| *id == call)
    {
        task.abort();
    }
}
