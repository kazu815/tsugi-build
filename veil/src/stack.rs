//! The tunnel and, inside it, connections of its own: what one of the browser's pages sends goes into
//! WireGuard here, without iOS's own VPN, and so for no other app and for nothing else Tsugi does.

use std::collections::{HashMap, VecDeque};
use std::io;
use std::net::{IpAddr, SocketAddr};
use std::sync::Arc;
use std::sync::atomic::{AtomicU8, AtomicU64, Ordering};
use std::time::{Duration, Instant};

use boringtun::noise::{Tunn, TunnResult, errors::WireGuardError};
use boringtun::x25519::{PublicKey, StaticSecret};
use rand_core::RngCore;
use smoltcp::iface::{Config, Interface, SocketHandle, SocketSet};
use smoltcp::phy::{Device, DeviceCapabilities, Medium, RxToken, TxToken};
use smoltcp::socket::{dns, tcp};
use smoltcp::wire::{DnsQueryType, HardwareAddress, IpAddress, IpCidr};
use tokio::net::UdpSocket;
use tokio::sync::{Notify, mpsc, oneshot};

use crate::conf::Conf;

pub enum To {
    Name(String),
    Addr(IpAddr),
}
pub struct Open {
    pub to: To,
    pub port: u16,
    /// Whether it stands.
    pub reply: oneshot::Sender<bool>,
    pub up: mpsc::Receiver<Vec<u8>>,
    pub down: mpsc::Sender<Vec<u8>>,
}

pub const CONNECTING: u8 = 0;
pub const UP: u8 = 1;
pub const DOWN: u8 = 2;

/// What others may know of it.
#[derive(Default)]
pub struct Shared {
    pub state: AtomicU8,
    pub received: AtomicU64,
    pub wake: Notify,
}

/// Packets on their way in and out.
pub(crate) struct Line {
    pub rx: VecDeque<Vec<u8>>,
    pub tx: VecDeque<Vec<u8>>,
    pub mtu: usize,
}
pub(crate) struct In(Vec<u8>);
pub(crate) struct Out<'a>(&'a mut VecDeque<Vec<u8>>);
impl RxToken for In {
    fn consume<R, F: FnOnce(&[u8]) -> R>(self, f: F) -> R {
        f(&self.0)
    }
}
impl TxToken for Out<'_> {
    fn consume<R, F: FnOnce(&mut [u8]) -> R>(self, len: usize, f: F) -> R {
        let mut b = vec![0; len];
        let r = f(&mut b);
        self.0.push_back(b);
        r
    }
}
impl Device for Line {
    type RxToken<'a> = In;
    type TxToken<'a> = Out<'a>;
    fn receive(&mut self, _: smoltcp::time::Instant) -> Option<(In, Out<'_>)> {
        self.rx.pop_front().map(|p| (In(p), Out(&mut self.tx)))
    }
    fn transmit(&mut self, _: smoltcp::time::Instant) -> Option<Out<'_>> {
        // More than that waits in the connections, which then know how fast the line is.
        (self.tx.len() < 256).then(|| Out(&mut self.tx))
    }
    fn capabilities(&self) -> DeviceCapabilities {
        let mut c = DeviceCapabilities::default();
        c.medium = Medium::Ip;
        c.max_transmission_unit = self.mtu;
        c
    }
}

pub(crate) struct Conn {
    pub handle: SocketHandle,
    pub reply: Option<oneshot::Sender<bool>>,
    pub up: mpsc::Receiver<Vec<u8>>,
    pub down: Option<mpsc::Sender<Vec<u8>>>,
    rest: Option<(Vec<u8>, usize)>,
    closed: bool,
    ending: Option<Instant>,
}

impl Conn {
    pub fn new(handle: SocketHandle, reply: Option<oneshot::Sender<bool>>, up: mpsc::Receiver<Vec<u8>>, down: mpsc::Sender<Vec<u8>>) -> Self {
        Self { handle, reply, up, down: Some(down), rest: None, closed: false, ending: None }
    }

    /// Passes on what there is, both ways. False once it is over.
    pub fn pump(&mut self, s: &mut tcp::Socket) -> bool {
        if let Some(r) = self.reply.take() {
            if s.may_send() {
                if r.send(true).is_err() {
                    s.abort();
                    return false;
                }
            } else if s.state() == tcp::State::Closed {
                let _ = r.send(false);
                return false;
            } else {
                self.reply = Some(r);
                return true;
            }
        }
        while s.can_send() {
            if self.rest.is_none() {
                match self.up.try_recv() {
                    Ok(b) => self.rest = Some((b, 0)),
                    Err(mpsc::error::TryRecvError::Empty) => break,
                    Err(mpsc::error::TryRecvError::Disconnected) => {
                        if !self.closed {
                            self.closed = true;
                            s.close();
                        }
                        break;
                    }
                }
            }
            if let Some((b, at)) = &mut self.rest {
                *at += s.send_slice(&b[*at..]).unwrap_or(b.len());
                if *at >= b.len() {
                    self.rest = None;
                }
            }
        }
        while let Some(down) = &self.down {
            if !s.can_recv() {
                // The other side is done, and all of it has been passed on.
                if !s.may_recv() {
                    self.down = None;
                }
                break;
            }
            match down.try_reserve() {
                Ok(place) => match s.recv(|b| { let n = b.len().min(32 << 10); (n, b[..n].to_vec()) }) {
                    Ok(b) => place.send(b),
                    Err(_) => break,
                },
                Err(mpsc::error::TrySendError::Full(())) => break,
                Err(mpsc::error::TrySendError::Closed(())) => {
                    s.abort();
                    return false;
                }
            }
        }
        if s.state() == tcp::State::Closed || s.state() == tcp::State::TimeWait && self.closed && self.down.is_none() {
            return false;
        }
        // One that is half over for long has been forgotten by the other side.
        if self.closed || self.down.is_none() {
            return self.ending.get_or_insert_with(Instant::now).elapsed() < Duration::from_secs(60);
        }
        true
    }
}

pub(crate) fn now() -> smoltcp::time::Instant {
    smoltcp::time::Instant::now()
}
pub(crate) fn socket(rx: usize, tx: usize) -> tcp::Socket<'static> {
    let mut s = tcp::Socket::new(tcp::SocketBuffer::new(vec![0; rx]), tcp::SocketBuffer::new(vec![0; tx]));
    s.set_nagle_enabled(false);
    s.set_timeout(Some(smoltcp::time::Duration::from_secs(30)));
    s.set_keep_alive(Some(smoltcp::time::Duration::from_secs(25)));
    s
}
pub(crate) fn random() -> u64 {
    rand_core::OsRng.next_u64()
}

struct Asking {
    query: dns::QueryHandle,
    open: Open,
    name: String,
    /// IPv6 was asked for after IPv4 gave nothing.
    six: bool,
}

pub async fn run(conf: Conf, mut opens: mpsc::Receiver<Open>, shared: Arc<Shared>) -> io::Result<()> {
    let mut udp = dial(&conf.endpoint).await?;
    let mut tunn = Tunn::new(StaticSecret::from(conf.private), PublicKey::from(conf.public), conf.shared, conf.keepalive.or(Some(25)), random() as u32 >> 8, None);

    let mut line = Line { rx: VecDeque::new(), tx: VecDeque::new(), mtu: conf.mtu };
    let mut c = Config::new(HardwareAddress::Ip);
    c.random_seed = random();
    let mut iface = Interface::new(c, &mut line, now());
    iface.update_ip_addrs(|a| {
        if let Some(v4) = conf.v4 {
            let _ = a.push(IpCidr::new(IpAddress::Ipv4(v4), 32));
        }
        if let Some(v6) = conf.v6 {
            let _ = a.push(IpCidr::new(IpAddress::Ipv6(v6), 128));
        }
    });
    if let Some(v4) = conf.v4 {
        let _ = iface.routes_mut().add_default_ipv4_route(v4);
    }
    if let Some(v6) = conf.v6 {
        let _ = iface.routes_mut().add_default_ipv6_route(v6);
    }
    // Names are asked for in the tunnel as well. Without a server of its own the provider's line has none,
    // and a public one is asked, through the tunnel all the same.
    let server = conf.dns.iter().copied().find(|d| if d.is_ipv4() { conf.v4.is_some() } else { conf.v6.is_some() })
        .unwrap_or(if conf.v4.is_some() { IpAddr::from([9, 9, 9, 9]) } else { "2620:fe::fe".parse().unwrap() });
    let mut sockets = SocketSet::new(vec![]);
    let names = sockets.add(dns::Socket::new(&[IpAddress::from(server)], vec![]));
    let mut asking: Vec<Asking> = vec![];
    let mut known: HashMap<String, (IpAddress, Instant)> = HashMap::new();
    let mut conns: Vec<Conn> = vec![];
    let mut port = 49152 + (random() % 16000) as u16;

    let (mut net, mut out) = (vec![0u8; 65536], vec![0u8; 65536]);
    let (started, mut last, mut waiting) = (Instant::now(), None::<Instant>, None::<Instant>);
    let mut ticked = Instant::now() - Duration::from_secs(1);

    if let TunnResult::WriteToNetwork(p) = tunn.format_handshake_initiation(&mut out, false) {
        let _ = udp.send(p).await;
    }
    loop {
        let wait = iface.poll_delay(now(), &sockets).map(|d| Duration::from_micros(d.total_micros())).unwrap_or(Duration::from_millis(200)).clamp(Duration::from_millis(1), Duration::from_millis(200));
        tokio::select! {
            got = udp.recv(&mut net) => {
                let mut got = got;
                // All that has come, so that a fast line isn't looked after packet by packet.
                for _ in 0..128 {
                    match got {
                        Ok(n) => {
                            let mut d = &net[..n];
                            loop {
                                match tunn.decapsulate(None, d, &mut out) {
                                    TunnResult::WriteToNetwork(p) => { let _ = udp.try_send(p); d = &[]; }
                                    TunnResult::WriteToTunnelV4(p, _) | TunnResult::WriteToTunnelV6(p, _) => {
                                        line.rx.push_back(p.to_vec());
                                        (last, waiting) = (Some(Instant::now()), None);
                                        break;
                                    }
                                    TunnResult::Err(_) => break,
                                    TunnResult::Done => { if n > 0 { (last, waiting) = (Some(Instant::now()), None); } break; }
                                }
                            }
                            shared.received.fetch_add(n as u64, Ordering::Relaxed);
                        }
                        Err(e) if e.kind() == io::ErrorKind::WouldBlock => break,
                        // Refused just now, or iOS took the socket away while Tsugi slept.
                        Err(_) => { tokio::time::sleep(Duration::from_millis(300)).await; if let Ok(u) = dial(&conf.endpoint).await { udp = u; } break; }
                    }
                    got = udp.try_recv(&mut net);
                }
            }
            o = opens.recv() => match o {
                None => return Ok(()),
                Some(o) => {
                    let known = match &o.to {
                        To::Addr(a) => Some(IpAddress::from(*a)),
                        To::Name(n) => known.get(n).filter(|(_, at)| at.elapsed() < Duration::from_secs(60)).map(|(a, _)| *a),
                    };
                    match (known, &o.to) {
                        (Some(a), _) => connect(a, o, &mut iface, &mut sockets, &mut conns, &mut port),
                        (None, To::Name(n)) => {
                            let (name, kind) = (n.clone(), if conf.v4.is_some() { DnsQueryType::A } else { DnsQueryType::Aaaa });
                            match sockets.get_mut::<dns::Socket>(names).start_query(iface.context(), &name, kind) {
                                Ok(query) => asking.push(Asking { query, open: o, name, six: conf.v4.is_none() }),
                                Err(_) => { let _ = o.reply.send(false); }
                            }
                        }
                        _ => {}
                    }
                }
            },
            _ = shared.wake.notified() => {}
            _ = tokio::time::sleep(wait) => {}
        }

        iface.poll(now(), &mut line, &mut sockets);
        let mut i = 0;
        while i < asking.len() {
            let got = sockets.get_mut::<dns::Socket>(names).get_query_result(asking[i].query);
            match got {
                Err(dns::GetQueryResultError::Pending) => i += 1,
                Ok(all) if !all.is_empty() => {
                    let a = asking.swap_remove(i);
                    known.insert(a.name, (all[0], Instant::now()));
                    connect(all[0], a.open, &mut iface, &mut sockets, &mut conns, &mut port);
                }
                _ => {
                    let mut a = asking.swap_remove(i);
                    let again = (!a.six && conf.v6.is_some()).then(|| sockets.get_mut::<dns::Socket>(names).start_query(iface.context(), &a.name, DnsQueryType::Aaaa).ok()).flatten();
                    if let Some(q) = again {
                        (a.query, a.six) = (q, true);
                        asking.push(a);
                    } else {
                        let _ = a.open.reply.send(false);
                    }
                }
            }
        }
        conns.retain_mut(|c| {
            let on = c.pump(sockets.get_mut(c.handle));
            if !on {
                // What tells the other side so has to go out first.
                let s = sockets.get_mut::<tcp::Socket>(c.handle);
                if s.state() != tcp::State::Closed && s.state() != tcp::State::TimeWait { s.abort(); }
            }
            on
        });
        iface.poll(now(), &mut line, &mut sockets);
        let live: std::collections::HashSet<SocketHandle> = conns.iter().map(|c| c.handle).collect();
        let gone: Vec<SocketHandle> = sockets.iter().map(|(h, _)| h).filter(|h| *h != names && !live.contains(h)).collect();
        for h in gone {
            sockets.remove(h);
        }

        if ticked.elapsed() > Duration::from_millis(200) {
            ticked = Instant::now();
            match tunn.update_timers(&mut out) {
                TunnResult::WriteToNetwork(p) => { let _ = udp.try_send(p); }
                TunnResult::Err(WireGuardError::ConnectionExpired) => if let TunnResult::WriteToNetwork(p) = tunn.format_handshake_initiation(&mut out, true) { let _ = udp.try_send(p); },
                _ => {}
            }
            known.retain(|_, (_, at)| at.elapsed() < Duration::from_secs(60));
        }
        while let Some(p) = line.tx.pop_front() {
            waiting = waiting.or(Some(Instant::now()));
            if let TunnResult::WriteToNetwork(p) = tunn.encapsulate(&p, &mut out) {
                if let Err(e) = udp.try_send(p) && e.kind() == io::ErrorKind::WouldBlock {
                    let _ = udp.writable().await;
                    let _ = udp.try_send(p);
                }
            }
        }
        let state = match (last, waiting) {
            // Asked for long and no answer: the line is gone. It goes on trying.
            (Some(_), Some(w)) if w.elapsed() > Duration::from_secs(12) => DOWN,
            (Some(_), _) => UP,
            (None, _) if started.elapsed() > Duration::from_secs(12) => DOWN,
            _ => CONNECTING,
        };
        shared.state.store(state, Ordering::Relaxed);
    }
}

async fn dial(endpoint: &str) -> io::Result<UdpSocket> {
    let to: SocketAddr = tokio::net::lookup_host(endpoint).await?.next().ok_or(io::ErrorKind::NotFound)?;
    let s = UdpSocket::bind(if to.is_ipv4() { "0.0.0.0:0" } else { "[::]:0" }).await?;
    s.connect(to).await?;
    Ok(s)
}

fn connect(a: IpAddress, o: Open, iface: &mut Interface, sockets: &mut SocketSet, conns: &mut Vec<Conn>, port: &mut u16) {
    let mut s = socket(192 << 10, 64 << 10);
    *port = if *port >= 65500 { 49152 } else { *port + 1 };
    if s.connect(iface.context(), (a, o.port), *port).is_err() {
        let _ = o.reply.send(false);
        return;
    }
    let handle = sockets.add(s);
    conns.push(Conn::new(handle, Some(o.reply), o.up, o.down));
}
