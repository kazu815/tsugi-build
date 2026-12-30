//! The engine against stand-ins for the iPad's own services. They speak the real protocols, so
//! what this can't show is only what iOS itself decides: whether it takes the connections.

#![allow(deprecated)]

use std::net::Ipv4Addr;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use idevice::ReadWrite;
use idevice::pairing_file::PairingFile;
use idevice::remote_pairing::{RemotePairingClient, RpPairingFile, RpPairingSocket, RpPairingSocketProvider};
use plist::{Dictionary, Value};
use serde_json::json;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio_rustls::TlsAcceptor;
use tsugi_core::direct::DirectProvider;
use tsugi_core::link::Link;
use tsugi_core::{events, pairing};

const HOST_ID: &str = "11111111-2222-3333-4444-555555555555";

struct Certs {
    record: Vec<u8>,
    tls: TlsAcceptor,
}

fn certs() -> Certs {
    use rcgen::{BasicConstraints, CertificateParams, CertifiedIssuer, IsCa, KeyPair};
    let mut ca = CertificateParams::new(vec![]).unwrap();
    ca.is_ca = IsCa::Ca(BasicConstraints::Unconstrained);
    let root_key = KeyPair::generate().unwrap();
    let root_pem = root_key.serialize_pem();
    let root = CertifiedIssuer::self_signed(ca, root_key).unwrap();
    let make = || {
        let key = KeyPair::generate().unwrap();
        (CertificateParams::new(vec!["Device".into()]).unwrap().signed_by(&key, &root).unwrap(), key)
    };
    let ((device, device_key), (host, host_key)) = (make(), make());
    let mut d = Dictionary::new();
    for (k, v) in [("DeviceCertificate", device.pem()), ("HostCertificate", host.pem()), ("RootCertificate", root.pem()),
                   ("HostPrivateKey", host_key.serialize_pem()), ("RootPrivateKey", root_pem)] {
        d.insert(k.into(), Value::Data(v.into_bytes()));
    }
    for (k, v) in [("HostID", HOST_ID), ("SystemBUID", "B"), ("WiFiMACAddress", "aa:bb"), ("UDID", "00008130-TEST")] {
        d.insert(k.into(), Value::String(v.into()));
    }
    let mut record = Vec::new();
    plist::to_writer_xml(&mut record, &d).unwrap();

    let _ = rustls::crypto::ring::default_provider().install_default();
    let mut roots = rustls::RootCertStore::empty();
    roots.add(root.der().clone()).unwrap();
    // lockdownd checks the computer's certificate too: this is what proves the record is used.
    let clients = rustls::server::WebPkiClientVerifier::builder(Arc::new(roots)).build().unwrap();
    let config = rustls::ServerConfig::builder()
        .with_client_cert_verifier(clients)
        .with_single_cert(vec![device.der().clone()], rustls::pki_types::PrivateKeyDer::Pkcs8(device_key.serialize_der().into()))
        .unwrap();
    Certs { record, tls: TlsAcceptor::from(Arc::new(config)) }
}

async fn read(s: &mut Box<dyn ReadWrite>) -> Option<Dictionary> {
    let n = s.read_u32().await.ok()?;
    let mut b = vec![0; n as usize];
    s.read_exact(&mut b).await.ok()?;
    plist::from_bytes(&b).ok()
}

async fn write(s: &mut Box<dyn ReadWrite>, pairs: &[(&str, Value)]) {
    let d: Dictionary = pairs.iter().map(|(k, v)| (k.to_string(), v.clone())).collect();
    let mut b = Vec::new();
    plist::to_writer_xml(&mut b, &d).unwrap();
    s.write_u32(b.len() as u32).await.unwrap();
    s.write_all(&b).await.unwrap();
    s.flush().await.unwrap();
}

fn text(v: &str) -> Value {
    Value::String(v.into())
}

type Seen = Arc<Mutex<Vec<String>>>;

/// lockdownd, the heartbeat and CoreDeviceProxy.
async fn lockdownd(certs: &Certs, seen: Seen) -> u16 {
    let l = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = l.local_addr().unwrap().port();
    let tls = certs.tls.clone();
    tokio::spawn(async move {
        while let Ok((s, _)) = l.accept().await {
            let (tls, seen) = (tls.clone(), seen.clone());
            tokio::spawn(async move {
                let mut s: Box<dyn ReadWrite> = Box::new(s);
                let mut session = false;
                while let Some(r) = read(&mut s).await {
                    let req = r.get("Request").and_then(Value::as_string).unwrap_or_default().to_string();
                    match req.as_str() {
                        "GetValue" => {
                            let v = match r.get("Key").and_then(Value::as_string) {
                                Some("UniqueDeviceID") if session => "00008130-TEST",
                                _ => "27.2.1",
                            };
                            write(&mut s, &[("Value", text(v))]).await;
                        }
                        "StartSession" if r.get("HostID") != Some(&text(HOST_ID)) => {
                            write(&mut s, &[("Error", text("InvalidHostID"))]).await;
                        }
                        "StartSession" => {
                            write(&mut s, &[("EnableSessionSSL", Value::Boolean(true)), ("SessionID", text("S"))]).await;
                            s = Box::new(tls.accept(s).await.expect("the record's certificate"));
                            session = true;
                            seen.lock().unwrap().push("session".into());
                        }
                        "StartService" => {
                            assert!(session, "a service needs a session");
                            let name = r.get("Service").and_then(Value::as_string).unwrap().to_string();
                            seen.lock().unwrap().push(name.clone());
                            let port = service(&name, tls.clone(), seen.clone()).await;
                            write(&mut s, &[("Port", Value::Integer(port.into())), ("EnableServiceSSL", Value::Boolean(true))]).await;
                        }
                        _ => return,
                    }
                }
            });
        }
    });
    port
}

async fn service(name: &str, tls: TlsAcceptor, seen: Seen) -> u16 {
    let l = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = l.local_addr().unwrap().port();
    let heartbeat = name == "com.apple.mobile.heartbeat";
    tokio::spawn(async move {
        let (s, _) = l.accept().await.unwrap();
        let mut s: Box<dyn ReadWrite> = Box::new(tls.accept(s).await.unwrap());
        if heartbeat {
            for _ in 0..3 {
                write(&mut s, &[("Command", text("Marco")), ("Interval", Value::Integer(1.into()))]).await;
                match read(&mut s).await {
                    Some(r) if r.get("Command") == Some(&text("Polo")) => seen.lock().unwrap().push("polo".into()),
                    _ => return,
                }
                tokio::time::sleep(Duration::from_millis(50)).await;
            }
            return std::future::pending().await;
        }
        let mut magic = [0; 8];
        s.read_exact(&mut magic).await.unwrap();
        assert_eq!(&magic, b"CDTunnel");
        let n = s.read_u16().await.unwrap();
        let mut b = vec![0; n as usize];
        s.read_exact(&mut b).await.unwrap();
        let answer = json!({
            "clientParameters": {"address": "fd00::2", "netmask": "ffff:ffff:ffff:ffff::", "mtu": 16000},
            "serverAddress": "fd00::1", "serverRSDPort": 58783, "type": "serverHandshakeResponse",
        })
        .to_string();
        s.write_all(b"CDTunnel").await.unwrap();
        s.write_u16(answer.len() as u16).await.unwrap();
        s.write_all(answer.as_bytes()).await.unwrap();
        s.flush().await.unwrap();
        // The first packet has to be a SYN to the RSD port, from the address we handed out.
        let mut p = [0; 60];
        s.read_exact(&mut p).await.unwrap();
        assert_eq!(p[0] >> 4, 6);
        assert_eq!((p[23], p[39]), (2, 1), "from fd00::2 to fd00::1");
        assert_eq!(u16::from_be_bytes([p[42], p[43]]), 58783);
        assert_eq!(p[53] & 0x02, 0x02, "SYN");
        seen.lock().unwrap().push("syn".into());
        std::future::pending::<()>().await;
    });
    port
}

#[tokio::test]
async fn direct_route_reaches_the_tunnel() {
    let certs = certs();
    let seen = Seen::default();
    let port = lockdownd(&certs, seen.clone()).await;
    let provider = DirectProvider { ip: Ipv4Addr::LOCALHOST, pairing: PairingFile::from_bytes(&certs.record).unwrap(), lockdown_port: port };
    let open = tokio::spawn(async move { Link::direct(&provider).await.map(|_| ()) });
    let wanted = ["session", "com.apple.mobile.heartbeat", "com.apple.internal.devicecompute.CoreDeviceProxy", "syn", "polo"];
    for _ in 0..200 {
        if wanted.iter().all(|w| seen.lock().unwrap().iter().any(|s| s == w)) {
            open.abort();
            return;
        }
        if open.is_finished() {
            panic!("{:?}", open.await);
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    panic!("only got to {:?}", seen.lock().unwrap());
}

#[tokio::test]
async fn a_refused_record_is_said_to_be_refused() {
    let certs = certs();
    let port = lockdownd(&certs, Seen::default()).await;
    let mut pairing = PairingFile::from_bytes(&certs.record).unwrap();
    pairing.host_id = "someone-else".into();
    let provider = DirectProvider { ip: Ipv4Addr::LOCALHOST, pairing, lockdown_port: port };
    let e = Link::direct(&provider).await.err().unwrap();
    assert_eq!(e.code, tsugi_core::fail::Code::PairingRefused, "{e}");
}

/// Plays Settings: finds the announced port, types the code wrong once, then right.
#[tokio::test]
async fn the_ipad_pairs_with_itself() {
    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    events::set_sink(Box::new(move |v| {
        let _ = tx.send(v.clone());
    }));
    let host = tokio::spawn(pairing::pair_with_self("Tsugi"));
    let mut next = async |state: &str| loop {
        let v = tokio::time::timeout(Duration::from_secs(20), rx.recv()).await.unwrap().unwrap();
        if v["type"] == "pairing" && v["state"] == state {
            return v;
        }
    };
    let hello = next("waiting").await;
    assert_eq!(hello["service"], "_remotepairing-pairable-host._tcp.");
    assert_eq!(hello["txt"]["identifier"], hello["name"]);
    let port = hello["port"].as_u64().unwrap() as u16;

    for right in [false, true] {
        let mut s = RpPairingSocket::new(TcpStream::connect(("127.0.0.1", port)).await.unwrap());
        s.send_plain(json!({"request": {"_0": {"handshake": {"_0": {
            "hostOptions": {"attemptPairVerify": false}, "wireProtocolVersion": 26}}}}}), 0).await.unwrap();
        s.recv_plain().await.unwrap();
        let mut client = RemotePairingClient::new(s, "Settings");
        let mut file = RpPairingFile::generate("Settings");
        let (code_tx, code_rx) = tokio::sync::oneshot::channel::<String>();
        let code_rx = Arc::new(tokio::sync::Mutex::new(Some(code_rx)));
        let pair = client.pair(&mut file, || {
            let code_rx = code_rx.clone();
            async move { code_rx.lock().await.take().unwrap().await.unwrap() }
        });
        let type_code = async {
            let code = next("code").await["code"].as_str().unwrap().to_string();
            assert_eq!(code.len(), 6);
            let other = if code == "000000" { "111111" } else { "000000" };
            code_tx.send(if right { code } else { other.into() }).unwrap();
        };
        let (paired, ()) = tokio::join!(pair, type_code);
        assert!(paired.is_err());
        // idevice's client plays a computer, which has no device identity to give at the end,
        // so the right code gets as far as that and the wrong one doesn't.
        let why = next("retry").await;
        assert_eq!(why["state"], "retry");
    }
    host.abort();
}
