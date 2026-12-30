//! Tsugi as it is after a restart: signed in and set up long ago, and the first thing it does is
//! renew. This file is a process of its own and prepares nothing, so whatever the engine leaves
//! to an earlier step is missing here too.

use std::ffi::{CStr, CString, c_char, c_void};
use std::sync::Mutex;
use std::time::{Duration, Instant};

use serde_json::{Value, json};
use tsugi_core::ffi::{tsugi_call, tsugi_start};

static EVENTS: Mutex<Vec<Value>> = Mutex::new(Vec::new());

extern "C" fn heard(_: *mut c_void, text: *const c_char) {
    let v = serde_json::from_slice(unsafe { CStr::from_ptr(text) }.to_bytes()).unwrap();
    EVENTS.lock().unwrap().push(v);
}

fn call(id: u64, request: Value) -> Value {
    unsafe { tsugi_call(id, CString::new(request.to_string()).unwrap().as_ptr()) };
    let end = Instant::now() + Duration::from_secs(60);
    while Instant::now() < end {
        if let Some(v) = EVENTS.lock().unwrap().iter().find(|v| v["type"] == "result" && v["call"] == id) {
            return v.clone();
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    panic!("no answer: {:?}", EVENTS.lock().unwrap());
}

#[test]
fn renewing_is_the_first_thing_after_a_restart() {
    // Nothing leaves this machine: every request goes to a proxy that isn't there.
    for name in ["HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy", "ALL_PROXY"] {
        unsafe { std::env::set_var(name, "http://127.0.0.1:9") };
    }
    let dir = std::env::temp_dir().join(format!("tsugi-cold-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    let state = json!({
        "account": {
            "email": "", "adsid": "", "token": {"token": "", "duration": 0, "expiry": 0}, "team_id": "T1", "team_name": "",
            "server": "https://localhost:9",
        },
        "apps": [{"original_id": "com.me.tsugi", "bundle_id": "com.me.tsugi.T1", "name": "Tsugi", "is_self": true, "installed": true}],
    });
    std::fs::write(dir.join("state.json"), state.to_string()).unwrap();
    let options = CString::new(json!({"folder": dir}).to_string()).unwrap();
    assert_eq!(unsafe { tsugi_start(options.as_ptr(), heard, std::ptr::null_mut()) }, 0);

    // Getting as far as "no internet" means that the client was made and asked.
    // The button, and then what Shortcuts and iOS's background time do.
    for (id, how) in [(1, json!({"do": "renew", "force": true, "ask": true})), (2, json!({"do": "renew", "force": false, "ask": false}))] {
        let r = call(id, how);
        assert_eq!(r["error"]["code"], "no_internet", "{r}");
    }
    // A bug in the engine comes out as words, too.
    let r = call(3, json!({"do": "panic"}));
    assert_eq!(r["error"]["code"], "broken", "{r}");
    assert!(EVENTS.lock().unwrap().iter().any(|e| e["type"] == "log" && e["text"].as_str().is_some_and(|t| t.contains("ffi.rs"))));
    std::fs::remove_dir_all(dir).unwrap();
}
