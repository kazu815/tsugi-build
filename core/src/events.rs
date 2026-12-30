//! What the engine tells the app while it works: log lines, progress and questions.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

use serde_json::{Value, json};
use tokio::sync::oneshot;

use crate::fail::{Code, Result, fail};

type Sink = Box<dyn Fn(&Value) + Send + Sync>;

static SINK: OnceLock<Sink> = OnceLock::new();
static NEXT: AtomicU64 = AtomicU64::new(1);

fn waiting() -> &'static Mutex<HashMap<u64, oneshot::Sender<Value>>> {
    static WAITING: OnceLock<Mutex<HashMap<u64, oneshot::Sender<Value>>>> = OnceLock::new();
    WAITING.get_or_init(Default::default)
}

/// The first sink stays for the life of the process.
pub fn set_sink(sink: Sink) {
    let _ = SINK.set(sink);
}

pub fn send(event: Value) {
    if let Some(sink) = SINK.get() {
        sink(&event);
    }
}

pub fn log(text: impl AsRef<str>) {
    send(json!({"type": "log", "text": text.as_ref()}));
}

/// `fraction` runs from 0 to 1 over the whole job.
pub fn progress(step: &str, app: Option<&str>, fraction: f64) {
    send(json!({"type": "progress", "step": step, "app": app, "fraction": fraction.clamp(0.0, 1.0)}));
}

/// Asks the person something and waits for `answer`. The app answers null to give up.
pub async fn ask(kind: &str, body: Value) -> Result<Value> {
    let id = NEXT.fetch_add(1, Ordering::Relaxed);
    let (tx, rx) = oneshot::channel();
    waiting().lock().unwrap().insert(id, tx);
    send(json!({"type": "prompt", "id": id, "kind": kind, "body": body}));
    match rx.await {
        Ok(Value::Null) | Err(_) => Err(fail(Code::Cancelled, format!("{kind}: no answer"))),
        Ok(v) => Ok(v),
    }
}

pub fn answer(id: u64, value: Value) {
    if let Some(tx) = waiting().lock().unwrap().remove(&id) {
        let _ = tx.send(value);
    }
}

/// Forwards what the libraries log, from INFO up. Their DEBUG lines print pairing keys and
/// whole responses from Apple, so there is no switch that lets those through.
pub struct Forward;

impl<S: tracing::Subscriber> tracing_subscriber::Layer<S> for Forward {
    fn enabled(&self, meta: &tracing::Metadata<'_>, _: tracing_subscriber::layer::Context<'_, S>) -> bool {
        *meta.level() <= tracing::Level::INFO
            && ["idevice", "isideload", "tsugi_core"].iter().any(|t| meta.target().starts_with(t))
    }

    fn on_event(&self, event: &tracing::Event<'_>, _: tracing_subscriber::layer::Context<'_, S>) {
        struct Message(String);
        impl tracing::field::Visit for Message {
            fn record_debug(&mut self, field: &tracing::field::Field, value: &dyn std::fmt::Debug) {
                // Only the sentence: structured fields can hold anything.
                if field.name() == "message" {
                    self.0 = format!("{value:?}");
                }
            }
        }
        let mut m = Message(String::new());
        event.record(&mut m);
        if !m.0.is_empty() {
            log(m.0.chars().take(400).collect::<String>());
        }
    }
}
