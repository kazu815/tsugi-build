use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::{Duration, Instant};

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tsugi_veil::conf::{Conf, Wrong};
use tsugi_veil::peer::{self, Seen};
use tsugi_veil::stack::{DOWN, Shared, UP};
use tsugi_veil::{socks, stack};

/// A tiny web server: /N gives N bytes, anything that is sent comes back counted.
async fn web() -> u16 {
    let l = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = l.local_addr().unwrap().port();
    tokio::spawn(async move {
        loop {
            let (mut s, _) = l.accept().await.unwrap();
            tokio::spawn(async move {
                let mut head = vec![];
                while !head.ends_with(b"\r\n\r\n") { let mut b = [0]; if s.read_exact(&mut b).await.is_err() { return; } head.push(b[0]); }
                let n: usize = String::from_utf8_lossy(&head).split('/').nth(1).unwrap().split(' ').next().unwrap().parse().unwrap();
                let body: Vec<u8> = (0..n).map(|i| (i % 251) as u8).collect();
                let _ = s.write_all(format!("HTTP/1.1 200 OK\r\nContent-Length: {n}\r\nConnection: close\r\n\r\n").as_bytes()).await;
                let _ = s.write_all(&body).await;
            });
        }
    });
    port
}

async fn ask(door: u16, word: (&str, &str), host: &str, path: usize) -> Result<Vec<u8>, u8> {
    let mut s = TcpStream::connect(("127.0.0.1", door)).await.unwrap();
    s.write_all(&[5, 1, 2]).await.unwrap();
    let mut b = [0; 2];
    s.read_exact(&mut b).await.unwrap();
    assert_eq!(b, [5, 2]);
    let mut m = vec![1, word.0.len() as u8];
    m.extend(word.0.as_bytes()); m.push(word.1.len() as u8); m.extend(word.1.as_bytes());
    s.write_all(&m).await.unwrap();
    s.read_exact(&mut b).await.unwrap();
    if b[1] != 0 { return Err(99); }
    let mut m = vec![5, 1, 0, 3, host.len() as u8];
    m.extend(host.as_bytes()); m.extend(80u16.to_be_bytes());
    s.write_all(&m).await.unwrap();
    let mut b = [0; 10];
    s.read_exact(&mut b).await.unwrap();
    if b[1] != 0 { return Err(b[1]); }
    s.write_all(format!("GET /{path} HTTP/1.1\r\nHost: {host}\r\n\r\n").as_bytes()).await.unwrap();
    let mut all = vec![];
    s.read_to_end(&mut all).await.unwrap();
    let at = all.windows(4).position(|w| w == b"\r\n\r\n").expect("a head") + 4;
    Ok(all[at..].to_vec())
}

async fn open(text: &str) -> (u16, Arc<Shared>) {
    let (shared, (tx, rx)) = (Arc::new(Shared::default()), tokio::sync::mpsc::channel(64));
    let door = tsugi_veil::door(0).await.unwrap();
    let port = door.local_addr().unwrap().port();
    tokio::spawn(stack::run(Conf::parse(text).ok().unwrap(), rx, shared.clone()));
    tokio::spawn(socks::serve(door, "u".into(), "p".into(), tx, shared.clone()));
    (port, shared)
}

#[tokio::test(flavor = "multi_thread")]
async fn pages_come_through_the_tunnel() {
    let seen = Arc::new(Seen::default());
    let (text, task) = peer::start(web().await, seen.clone()).await.unwrap();
    let (door, shared) = open(&text).await;
    let got = ask(door, ("u", "p"), "only.inside", 1000).await.unwrap();
    assert_eq!(got.len(), 1000);
    assert!(got.iter().enumerate().all(|(i, b)| *b == (i % 251) as u8));
    assert_eq!((seen.names.load(Ordering::Relaxed), seen.connections.load(Ordering::Relaxed)), (1, 1));
    assert_eq!(shared.state.load(Ordering::Relaxed), UP);
    // Much at once, and whole.
    let start = Instant::now();
    let got = ask(door, ("u", "p"), "only.inside", 20_000_000).await.unwrap();
    let t = start.elapsed().as_secs_f64();
    assert!(got.len() == 20_000_000 && got.iter().enumerate().all(|(i, b)| *b == (i % 251) as u8));
    println!("20 MB in {t:.2} s: {:.0} Mbit/s", 160.0 / t);
    // Many at the same time.
    let all: Vec<_> = (0..40).map(|i| tokio::spawn(async move { ask(door, ("u", "p"), &format!("h{i}.inside"), 50_000 + i).await.map(|b| b.len()) })).collect();
    for (i, a) in all.into_iter().enumerate() { assert_eq!(a.await.unwrap(), Ok(50_000 + i)); }
    // Nobody gets in without the password.
    assert_eq!(ask(door, ("u", "x"), "only.inside", 10).await, Err(99));
    // The other end goes away: soon it says so, and nothing is let past it.
    task.abort();
    let _ = tokio::time::timeout(Duration::from_secs(25), ask(door, ("u", "p"), "new.inside", 10)).await;
    for _ in 0..40 { if shared.state.load(Ordering::Relaxed) == DOWN { break; } tokio::time::sleep(Duration::from_millis(250)).await; }
    assert_eq!(shared.state.load(Ordering::Relaxed), DOWN);
    assert_eq!(ask(door, ("u", "p"), "localhost", 10).await, Err(3));
}

#[tokio::test]
async fn no_other_end_means_no_connection() {
    let (text, task) = peer::start(9, Arc::default()).await.unwrap();
    task.abort();
    let (door, shared) = open(&text).await;
    let start = Instant::now();
    assert!(ask(door, ("u", "p"), "example.com", 10).await.is_err());
    assert!(start.elapsed() < Duration::from_secs(22));
    for _ in 0..60 { if shared.state.load(Ordering::Relaxed) == DOWN { return; } tokio::time::sleep(Duration::from_millis(250)).await; }
    panic!("it never said that it is down");
}

#[test]
fn files_of_providers() {
    let k = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAE=";
    // As Proton VPN writes them.
    let good = format!("[Interface]\n# Key for tsugi\n# Bouncing = 0\n# NAT-PMP (Port Forwarding) = off\nPrivateKey = {k}\nAddress = 10.2.0.2/32\nDNS = 10.2.0.1\n\n[Peer]\n# JP-FREE#1\nPublicKey = {k}\nAllowedIPs = 0.0.0.0/0, ::/0\nEndpoint = 203.0.113.7:51820\nPersistentKeepalive = 25\n");
    let c = Conf::parse(&good).ok().unwrap();
    assert_eq!((c.v4.unwrap().to_string(), c.dns.len(), c.mtu, c.endpoint.as_str(), c.keepalive), ("10.2.0.2".into(), 1, 1420, "203.0.113.7:51820", Some(25)));
    let crlf = good.replace('\n', "\r\n").replace("10.2.0.2/32", "10.2.0.2/32, 2a07:b944::2:2/128").replace("DNS = 10.2.0.1", "DNS = 10.2.0.1, 2a07:b944::2:1");
    let c = Conf::parse(&("\u{feff}".to_string() + &crlf)).ok().unwrap();
    assert!(c.v6.is_some() && c.dns.len() == 2);
    for (from, to, wrong) in [("PrivateKey = A", "PrivateKey = !", Wrong::Private), ("PublicKey = A", "PublicKey = !", Wrong::Public), ("Address = 10.2.0.2/32\n", "", Wrong::Address), (":51820", "", Wrong::Endpoint)] {
        assert_eq!(Conf::parse(&good.replace(from, to)).err(), Some(wrong));
    }
    assert_eq!(Conf::parse("hello").err(), Some(Wrong::Private));
}
