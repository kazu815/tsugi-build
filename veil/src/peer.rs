//! The other end, for tests: it answers every name with one made-up address, and every connection
//! that comes through the tunnel ends at one port of this machine. What arrives there has been
//! through the tunnel, because nothing else knows those names.

use std::collections::VecDeque;
use std::net::Ipv4Addr;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use base64::prelude::*;
use boringtun::noise::{Tunn, TunnResult};
use boringtun::x25519::{PublicKey, StaticSecret};
use smoltcp::iface::{Config, Interface, SocketHandle, SocketSet};
use smoltcp::socket::tcp;
use smoltcp::wire::{HardwareAddress, IpAddress, IpCidr};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpStream, UdpSocket};
use tokio::sync::{Notify, mpsc};

use crate::stack::{Conn, Line, now, random, socket};

pub const INSIDE: Ipv4Addr = Ipv4Addr::new(10, 77, 0, 1);

#[derive(Default)]
pub struct Seen {
    pub names: AtomicU64,
    pub connections: AtomicU64,
}

fn key() -> [u8; 32] {
    let mut k = [0; 32];
    for b in k.chunks_mut(8) { b.copy_from_slice(&random().to_ne_bytes()); }
    k
}

/// Starts it and gives the file that leads to it.
pub async fn start(target: u16, seen: Arc<Seen>) -> std::io::Result<(String, tokio::task::JoinHandle<()>)> {
    let (mine, theirs) = (StaticSecret::from(key()), StaticSecret::from(key()));
    let udp = UdpSocket::bind("127.0.0.1:0").await?;
    let text = format!(
        "[Interface]\n# made for a test\nPrivateKey = {}\nAddress = 10.2.0.2/32\nDNS = 10.2.0.1\n\n[Peer]\nPublicKey = {}\nAllowedIPs = 0.0.0.0/0, ::/0\nEndpoint = 127.0.0.1:{}\n",
        BASE64_STANDARD.encode(theirs.to_bytes()), BASE64_STANDARD.encode(PublicKey::from(&mine).as_bytes()), udp.local_addr()?.port());
    let tunn = Tunn::new(mine, PublicKey::from(&theirs), None, None, 3, None);
    Ok((text, tokio::spawn(run(udp, tunn, target, seen))))
}

/// The answer to a question for a name, as a whole packet.
fn name(p: &[u8]) -> Option<Vec<u8>> {
    let h = (p.first()? & 15) as usize * 4;
    if p[0] >> 4 != 4 || p[9] != 17 || p.len() < h + 20 || p[h + 2..h + 4] != 53u16.to_be_bytes() { return None; }
    let ask = &p[h + 8..];
    let end = 12 + ask.get(12..)?.iter().position(|b| *b == 0)? + 5;
    let four = ask.get(end - 4..end - 2)? == [0, 1];
    let mut body = ask[..end].to_vec();
    body[2..4].copy_from_slice(&[0x81, 0x80]);
    body[4..12].copy_from_slice(&[0, 1, 0, four as u8, 0, 0, 0, 0]);
    if four {
        body.extend([0xc0, 12, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4]);
        body.extend(INSIDE.octets());
    }
    let mut out = vec![0x45, 0, 0, 0, 0, 0, 0, 0, 64, 17, 0, 0];
    out.extend(&p[16..20]);
    out.extend(&p[12..16]);
    out.extend(&p[h + 2..h + 4]);
    out.extend(&p[h..h + 2]);
    out.extend(((body.len() + 8) as u16).to_be_bytes());
    out.extend([0, 0]);
    out.extend(body);
    let n = out.len() as u16;
    out[2..4].copy_from_slice(&n.to_be_bytes());
    let mut sum: u32 = out[..20].chunks(2).map(|c| u16::from_be_bytes([c[0], c[1]]) as u32).sum();
    while sum >> 16 != 0 { sum = (sum & 0xffff) + (sum >> 16); }
    out[10..12].copy_from_slice(&(!(sum as u16)).to_be_bytes());
    Some(out)
}

async fn run(udp: UdpSocket, mut tunn: Tunn, target: u16, seen: Arc<Seen>) {
    let mut line = Line { rx: VecDeque::new(), tx: VecDeque::new(), mtu: 1420 };
    let mut c = Config::new(HardwareAddress::Ip);
    c.random_seed = random();
    let mut iface = Interface::new(c, &mut line, now());
    iface.update_ip_addrs(|a| { let _ = a.push(IpCidr::new(IpAddress::Ipv4(INSIDE), 24)); });
    let _ = iface.routes_mut().add_default_ipv4_route(INSIDE);
    iface.set_any_ip(true);
    let mut sockets = SocketSet::new(vec![]);
    let mut idle: Vec<(SocketHandle, u16)> = vec![];
    let (mut conns, bell): (Vec<Conn>, _) = (vec![], Arc::new(Notify::new()));
    let (mut net, mut out) = (vec![0u8; 65536], vec![0u8; 65536]);
    let mut from = None;
    loop {
        for port in [80u16, 443] {
            while idle.iter().filter(|i| i.1 == port).count() < 64 {
                let mut s = socket(64 << 10, 192 << 10);
                s.listen(port).unwrap();
                idle.push((sockets.add(s), port));
            }
        }
        tokio::select! {
            got = udp.recv_from(&mut net) => if let Ok((n, addr)) = got {
                from = Some(addr);
                let mut d = &net[..n];
                loop {
                    match tunn.decapsulate(Some(addr.ip()), d, &mut out) {
                        TunnResult::WriteToNetwork(p) => { let _ = udp.send_to(p, addr).await; d = &[]; }
                        TunnResult::WriteToTunnelV4(p, _) => {
                            if let Some(a) = name(p) { seen.names.fetch_add(1, Ordering::Relaxed); line.tx.push_back(a); } else { line.rx.push_back(p.to_vec()); }
                            break;
                        }
                        _ => break,
                    }
                }
            },
            _ = bell.notified() => {}
            _ = tokio::time::sleep(Duration::from_millis(5)) => {}
        }
        iface.poll(now(), &mut line, &mut sockets);
        idle.retain(|(h, _)| {
            let s = sockets.get_mut::<tcp::Socket>(*h);
            if !s.may_send() { return true; }
            seen.connections.fetch_add(1, Ordering::Relaxed);
            let ((up, from_up), (to_down, mut down), bell) = (mpsc::channel(8), mpsc::channel::<Vec<u8>>(16), bell.clone());
            conns.push(Conn::new(*h, None, from_up, to_down));
            tokio::spawn(async move {
                let Ok(t) = TcpStream::connect(("127.0.0.1", target)).await else { return };
                let (mut r, mut w) = t.into_split();
                let b = bell.clone();
                let back = tokio::spawn(async move { loop { let mut x = vec![0; 16 << 10]; match r.read(&mut x).await { Ok(n) if n > 0 => { x.truncate(n); if up.send(x).await.is_err() { break; } b.notify_one(); } _ => break } } drop(up); b.notify_one(); });
                while let Some(x) = down.recv().await { if w.write_all(&x).await.is_err() { break; } bell.notify_one(); }
                let _ = w.shutdown().await;
                let _ = back.await;
            });
            false
        });
        conns.retain_mut(|c| { let on = c.pump(sockets.get_mut(c.handle)); if !on { sockets.remove(c.handle); } on });
        iface.poll(now(), &mut line, &mut sockets);
        if let Some(addr) = from {
            if let TunnResult::WriteToNetwork(p) = tunn.update_timers(&mut out) { let _ = udp.send_to(p, addr).await; }
            while let Some(p) = line.tx.pop_front() { if let TunnResult::WriteToNetwork(p) = tunn.encapsulate(&p, &mut out) { let _ = udp.send_to(p, addr).await; } }
        }
    }
}

/// For the simulator: runs until the app ends. Writes the file into `out`, which has room for `size` bytes.
///
/// # Safety
/// `out` points to `size` bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tsugi_veil_peer(target: u16, out: *mut std::ffi::c_char, size: usize) -> bool {
    let (to, got) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        let Ok(r) = tokio::runtime::Builder::new_current_thread().enable_all().build() else { return };
        r.block_on(async move { if let Ok((text, task)) = start(target, Arc::default()).await { let _ = to.send(text); let _ = task.await; } });
    });
    let Ok(text) = got.recv_timeout(Duration::from_secs(5)) else { return false };
    if text.len() + 1 > size { return false; }
    unsafe { std::ptr::copy_nonoverlapping(text.as_ptr(), out.cast(), text.len()); *out.add(text.len()) = 0 };
    true
}
