//! Pairing records: the one a computer makes and the one this iPad makes with itself (iOS 27).

use std::net::{Ipv4Addr, Ipv6Addr, SocketAddr};
use std::time::Duration;

use idevice::pairing_file::PairingFile;
use idevice::remote_pairing::{PairableHost, PairableHostInfo, RpPairingFile, RpPairingSocket};
use serde_json::{Map, Value, json};
use tokio::net::TcpListener;

use crate::events;
use crate::fail::{Code, Result, fail};

pub const SERVICE: &str = "_remotepairing-pairable-host._tcp.";
const SESSION: Duration = Duration::from_secs(300);
/// A mistyped code ends one exchange, not the session.
const TRIES: usize = 5;

/// What a pairing file is good for. One from iLoader holds both kinds.
#[derive(Default)]
pub struct Records {
    /// Opens lockdownd directly, with no VPN.
    pub lockdown: Option<PairingFile>,
    /// Opens the remote pairing service, through the loopback.
    pub remote: Option<RpPairingFile>,
    pub udid: Option<String>,
}

impl Records {
    pub fn parse(bytes: &[u8]) -> Self {
        let lockdown = PairingFile::from_bytes(bytes).ok();
        let udid = plist::from_bytes::<plist::Dictionary>(bytes)
            .ok()
            .and_then(|d| d.get("UDID").and_then(|v| v.as_string()).map(str::to_string));
        Self { lockdown, remote: RpPairingFile::from_bytes(bytes).ok(), udid }
    }

    pub fn is_empty(&self) -> bool {
        self.lockdown.is_none() && self.remote.is_none()
    }
}

/// Offers this app to Settings › Developer Mode as something to pair with, and answers when the
/// person picks it. The app does the Bonjour announcement, which needs no special entitlement
/// from there. Returns the record to keep.
pub async fn pair_with_self(name: &str) -> Result<Vec<u8>> {
    let listener = listen()?;

    let label = format!("Tsugi-{}", hex::encode(random_label()));
    let mut file = RpPairingFile::generate(&label);
    let info = PairableHostInfo::generate(name, "Mac17,7");
    let txt: Map<String, Value> =
        info.mdns_txt_records(&file.identifier).into_iter().map(|(k, v)| (k, Value::String(v))).collect();
    events::send(json!({
        "type": "pairing", "state": "waiting", "service": SERVICE,
        "name": file.identifier, "port": listener.local_addr()?.port(), "txt": txt,
    }));

    let work = async {
        let mut last = String::new();
        for _ in 0..TRIES {
            let (stream, _) = listener.accept().await?;
            events::send(json!({"type": "pairing", "state": "connected"}));
            let mut host = PairableHost::new(RpPairingSocket::new_device(stream), info.clone());
            let show = |pin: String| async move {
                events::send(json!({"type": "pairing", "state": "code", "code": pin}));
            };
            match host.accept(&mut file, show).await {
                Ok(_) if file.alt_irk().map(<[u8]>::len) == Some(16) => return Ok(file.to_bytes()),
                Ok(_) => last = "the iPad gave no identity".into(),
                Err(e) => last = e.to_string(),
            }
            events::log(format!("ペアリングをやり直します: {last}"));
            events::send(json!({"type": "pairing", "state": "retry"}));
        }
        Err(fail(Code::Other, format!("pairing: {last}")))
    };
    tokio::time::timeout(SESSION, work)
        .await
        .unwrap_or_else(|_| Err(fail(Code::Cancelled, "pairing: nobody picked it within five minutes")))
}

/// Settings dials whichever address Bonjour gives it, so take both kinds.
fn listen() -> std::io::Result<TcpListener> {
    use socket2::{Domain, Protocol, Socket, Type};
    let (socket, any): (Socket, SocketAddr) = match Socket::new(Domain::IPV6, Type::STREAM, Some(Protocol::TCP)) {
        Ok(s) => {
            s.set_only_v6(false)?;
            (s, (Ipv6Addr::UNSPECIFIED, 0).into())
        }
        Err(_) => (Socket::new(Domain::IPV4, Type::STREAM, Some(Protocol::TCP))?, (Ipv4Addr::UNSPECIFIED, 0).into()),
    };
    socket.set_nonblocking(true)?;
    socket.bind(&any.into())?;
    socket.listen(4)?;
    TcpListener::from_std(socket.into())
}

fn random_label() -> [u8; 8] {
    use rand_core::RngCore;
    let mut b = [0; 8];
    rand_core::OsRng.fill_bytes(&mut b);
    b
}
