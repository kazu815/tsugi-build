//! Tsugi's engine: signs apps with the user's own Apple ID and keeps them from expiring,
//! talking to the iPad it runs on. The app's Swift side only draws screens and passes JSON
//! back and forth through `ffi`.

pub mod apple;
pub mod direct;
pub mod engine;
pub mod events;
pub mod fail;
pub mod ffi;
pub mod library;
pub mod link;
pub mod pairing;
pub mod profile;
pub mod store;
pub mod wireguard;

/// The browser's side of the library. Only its C functions are used, and none of ours use it.
pub use tsugi_shield;
/// And its VPN.
pub use tsugi_veil;
