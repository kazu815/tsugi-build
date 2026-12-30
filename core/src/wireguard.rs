//! The backup way in, for an iPad that paired with itself: its pairing service only answers a
//! caller that isn't the iPad, so the traffic goes out through the WireGuard app and comes back.
//!
//! WireGuard only carries packets to a peer, so the engine is that peer, on 127.0.0.1. Each
//! packet for 10.7.0.1 goes back with source and destination swapped, and iOS takes it for one
//! from another machine. (SideStore's em_proxy works this way.) The keys are made on this iPad.

use std::net::Ipv4Addr;
use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use base64::prelude::*;
use boringtun::noise::{Tunn, TunnResult};
use boringtun::x25519::{PublicKey, StaticSecret};
use serde::{Deserialize, Serialize};
use tokio::net::UdpSocket;
use tokio::task::JoinHandle;

use crate::fail::Result;

/// The address that stands for "this iPad, from outside".
pub const PEER: Ipv4Addr = Ipv4Addr::new(10, 7, 0, 1);
const OWN: Ipv4Addr = Ipv4Addr::new(10, 7, 0, 10);
pub const PORT: u16 = 51837;

#[derive(Serialize, Deserialize, Clone)]
pub struct Keys {
    engine: [u8; 32],
    app: [u8; 32],
}

impl Keys {
    pub fn load_or_make(path: &Path) -> Result<Self> {
        if let Ok(data) = std::fs::read(path)
            && let Ok(keys) = serde_json::from_slice(&data)
        {
            return Ok(keys);
        }
        let keys = Self { engine: random(), app: random() };
        crate::store::write_private(path, &serde_json::to_vec(&keys).unwrap())?;
        Ok(keys)
    }

    /// The tunnel to import in the WireGuard app.
    pub fn config(&self) -> String {
        let public = PublicKey::from(&StaticSecret::from(self.engine));
        format!(
            "[Interface]\nPrivateKey = {}\nAddress = {OWN}/32\nMTU = 1420\n\n[Peer]\nPublicKey = {}\nAllowedIPs = {PEER}/32\nEndpoint = 127.0.0.1:{PORT}\n",
            BASE64_STANDARD.encode(self.app),
            BASE64_STANDARD.encode(public.as_bytes()),
        )
    }
}

fn random() -> [u8; 32] {
    use rand_core::RngCore;
    let mut b = [0; 32];
    rand_core::OsRng.fill_bytes(&mut b);
    b
}

/// Answers WireGuard until it is dropped.
pub struct Mirror {
    task: JoinHandle<()>,
    seen: Arc<AtomicU64>,
}

impl Drop for Mirror {
    fn drop(&mut self) {
        self.task.abort();
    }
}

impl Mirror {
    pub async fn start(keys: &Keys, port: u16) -> std::io::Result<Self> {
        let socket = UdpSocket::bind((Ipv4Addr::LOCALHOST, port)).await?;
        let seen = Arc::new(AtomicU64::new(0));
        let peer = PublicKey::from(&StaticSecret::from(keys.app));
        let tunn = Tunn::new(StaticSecret::from(keys.engine), peer, None, None, 1, None);
        Ok(Self { task: tokio::spawn(run(socket, tunn, seen.clone())), seen })
    }

    /// How many packets came back so far: none means the tunnel is off.
    pub fn packets(&self) -> u64 {
        self.seen.load(Ordering::Relaxed)
    }
}

async fn run(socket: UdpSocket, mut tunn: Tunn, seen: Arc<AtomicU64>) {
    let mut from_net = vec![0u8; 65536];
    let mut out = vec![0u8; 65536];
    let mut back = vec![0u8; 65536];
    let mut tick = tokio::time::interval(Duration::from_millis(250));
    let mut client = None;
    loop {
        tokio::select! {
            got = socket.recv_from(&mut from_net) => {
                let Ok((n, addr)) = got else {
                    tokio::time::sleep(Duration::from_millis(50)).await;
                    continue;
                };
                client = Some(addr);
                let mut datagram = &from_net[..n];
                loop {
                    match tunn.decapsulate(Some(addr.ip()), datagram, &mut out) {
                        TunnResult::WriteToNetwork(reply) => {
                            let _ = socket.send_to(reply, addr).await;
                            datagram = &[];     // ask for what else is queued
                        }
                        TunnResult::WriteToTunnelV4(packet, _) => {
                            if swap(packet) {
                                seen.fetch_add(1, Ordering::Relaxed);
                                if let TunnResult::WriteToNetwork(reply) = tunn.encapsulate(packet, &mut back) {
                                    let _ = socket.send_to(reply, addr).await;
                                }
                            }
                            break;
                        }
                        _ => break,
                    }
                }
            }
            _ = tick.tick() => {
                if let (TunnResult::WriteToNetwork(packet), Some(addr)) = (tunn.update_timers(&mut out), client) {
                    let _ = socket.send_to(packet, addr).await;
                }
            }
        }
    }
}

/// Turns a packet for `PEER` around. The checksums cover both addresses, so they still hold.
fn swap(packet: &mut [u8]) -> bool {
    if packet.len() < 20 || packet[0] >> 4 != 4 || packet[16..20] != PEER.octets() {
        return false;
    }
    let (source, destination) = packet[12..20].split_at_mut(4);
    source.swap_with_slice(destination);
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ipv4(from: Ipv4Addr, to: Ipv4Addr, body: &[u8]) -> Vec<u8> {
        let mut p = vec![0x45, 0, 0, 0, 0, 0, 0, 0, 64, 17, 0, 0];
        p.extend(from.octets());
        p.extend(to.octets());
        p.extend(body);
        let n = p.len() as u16;
        p[2..4].copy_from_slice(&n.to_be_bytes());
        p
    }

    /// Plays the WireGuard app with the keys of the exported tunnel.
    #[tokio::test]
    async fn packets_for_the_peer_come_back_swapped() {
        let keys = Keys { engine: random(), app: random() };
        let text = keys.config();
        assert!(text.contains("Address = 10.7.0.10/32") && text.contains("AllowedIPs = 10.7.0.1/32"));
        let key_of = |name: &str| -> [u8; 32] {
            let line = text.lines().find(|l| l.starts_with(name)).unwrap();
            BASE64_STANDARD.decode(line.split_once(" = ").unwrap().1).unwrap().try_into().unwrap()
        };
        let mirror = Mirror::start(&keys, 0).await;
        // Port 0 can't be asked back through Mirror, so take a fixed free one.
        drop(mirror);
        let port = std::net::UdpSocket::bind("127.0.0.1:0").unwrap().local_addr().unwrap().port();
        let mirror = Mirror::start(&keys, port).await.unwrap();

        let mut app = Tunn::new(key_of("PrivateKey").into(), PublicKey::from(key_of("PublicKey")), None, None, 7, None);
        let s = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        s.connect(("127.0.0.1", port)).await.unwrap();
        let (mut buf, mut rx) = (vec![0u8; 65536], vec![0u8; 65536]);
        let mut returned = vec![];
        for i in 0..20u8 {
            let to = if i == 3 { Ipv4Addr::new(10, 7, 0, 9) } else { PEER };
            if let TunnResult::WriteToNetwork(p) = app.encapsulate(&ipv4(OWN, to, &[i; 1000]), &mut buf) {
                s.send(p).await.unwrap();
            }
            while let Ok(Ok(n)) = tokio::time::timeout(Duration::from_millis(60), s.recv(&mut rx)).await {
                let mut d = &rx[..n];
                loop {
                    match app.decapsulate(None, d, &mut buf) {
                        TunnResult::WriteToNetwork(p) => { s.send(p).await.unwrap(); d = &[]; }
                        TunnResult::WriteToTunnelV4(p, from) => { returned.push((from, p.to_vec())); break; }
                        _ => break,
                    }
                }
            }
        }
        assert!(returned.len() >= 18, "{} came back", returned.len());
        for (from, p) in &returned {
            assert_eq!(*from, PEER);
            assert_eq!(p[16..20], OWN.octets());
            assert_ne!(p[20], 3, "only packets for the peer are returned");
        }
        assert_eq!(mirror.packets() as usize, returned.len());
    }
}
