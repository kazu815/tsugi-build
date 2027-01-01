//! The door between WebKit and the tunnel: a SOCKS5 proxy on this device alone, that only opens for
//! who knows its password, so that no other app goes through the person's VPN.

use std::io;
use std::net::IpAddr;
use std::sync::Arc;
use std::time::Duration;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{mpsc, oneshot};

use crate::stack::{DOWN, Open, Shared, To};

pub async fn serve(door: TcpListener, user: String, pass: String, opens: mpsc::Sender<Open>, shared: Arc<Shared>) -> io::Result<()> {
    let word = Arc::new((user, pass));
    loop {
        match door.accept().await {
            Ok((s, _)) => {
                let (word, opens, shared) = (word.clone(), opens.clone(), shared.clone());
                tokio::spawn(async move { let _ = one(s, &word, opens, shared).await; });
            }
            // None left for the moment; or iOS has taken the door away, which the app finds out.
            Err(e) if e.raw_os_error() == Some(24) => tokio::time::sleep(Duration::from_millis(100)).await,
            Err(e) => return Err(e),
        }
    }
}

fn same(a: &[u8], b: &[u8]) -> bool {
    a.len() == b.len() && a.iter().zip(b).fold(0, |n, (x, y)| n | (x ^ y)) == 0
}

async fn one(mut s: TcpStream, word: &(String, String), opens: mpsc::Sender<Open>, shared: Arc<Shared>) -> io::Result<()> {
    s.set_nodelay(true)?;
    let bad = || io::Error::from(io::ErrorKind::InvalidData);
    let Some((to, port)) = tokio::time::timeout(Duration::from_secs(10), greet(&mut s, word)).await?? else { return Err(bad()) };
    let say = |code: u8| [5, code, 0, 1, 0, 0, 0, 0, 0, 0];
    if shared.state.load(std::sync::atomic::Ordering::Relaxed) == DOWN {
        s.write_all(&say(3)).await?;
        return s.shutdown().await;
    }
    let ((reply, stands), (up, from_up), (to_down, mut down)) = (oneshot::channel(), mpsc::channel(8), mpsc::channel::<Vec<u8>>(16));
    opens.send(Open { to, port, reply, up: from_up, down: to_down }).await.map_err(|_| bad())?;
    if !matches!(tokio::time::timeout(Duration::from_secs(20), stands).await, Ok(Ok(true))) {
        s.write_all(&say(4)).await?;
        return s.shutdown().await;
    }
    s.write_all(&say(0)).await?;
    let (mut read, mut write) = s.into_split();
    let bell = shared.clone();
    let sending = tokio::spawn(async move {
        loop {
            let mut b = vec![0; 16 << 10];
            match read.read(&mut b).await {
                Ok(n) if n > 0 => {
                    b.truncate(n);
                    if up.send(b).await.is_err() { break; }
                    bell.wake.notify_one();
                }
                _ => break,
            }
        }
        drop(up);
        bell.wake.notify_one();
    });
    while let Some(b) = down.recv().await {
        if write.write_all(&b).await.is_err() { break; }
        shared.wake.notify_one();
    }
    drop(down);
    let _ = write.shutdown().await;
    shared.wake.notify_one();
    let _ = tokio::time::timeout(Duration::from_secs(60), sending).await;
    Ok(())
}

async fn greet(s: &mut TcpStream, word: &(String, String)) -> io::Result<Option<(To, u16)>> {
    let mut b = [0u8; 256];
    s.read_exact(&mut b[..2]).await?;
    let n = b[1] as usize;
    if b[0] != 5 { return Ok(None); }
    s.read_exact(&mut b[..n]).await?;
    if !b[..n].contains(&2) {
        s.write_all(&[5, 0xff]).await?;
        return Ok(None);
    }
    s.write_all(&[5, 2]).await?;
    s.read_exact(&mut b[..2]).await?;
    let n = b[1] as usize;
    s.read_exact(&mut b[..n + 1]).await?;
    let (user, n) = (b[..n].to_vec(), b[n] as usize);
    s.read_exact(&mut b[..n]).await?;
    if !(same(&user, word.0.as_bytes()) & same(&b[..n], word.1.as_bytes())) {
        s.write_all(&[1, 1]).await?;
        return Ok(None);
    }
    s.write_all(&[1, 0]).await?;
    s.read_exact(&mut b[..4]).await?;
    let (what, kind) = (b[1], b[3]);
    let to = match kind {
        1 => { s.read_exact(&mut b[..4]).await?; To::Addr(IpAddr::from(<[u8; 4]>::try_from(&b[..4]).unwrap())) }
        4 => { s.read_exact(&mut b[..16]).await?; To::Addr(IpAddr::from(<[u8; 16]>::try_from(&b[..16]).unwrap())) }
        3 => {
            s.read_exact(&mut b[..1]).await?;
            let n = b[0] as usize;
            s.read_exact(&mut b[..n]).await?;
            let Ok(name) = std::str::from_utf8(&b[..n]) else { return Ok(None) };
            let name = name.trim_end_matches('.').to_ascii_lowercase();
            match name.trim_matches(['[', ']']).parse::<IpAddr>() { Ok(a) => To::Addr(a), Err(_) => To::Name(name) }
        }
        _ => return Ok(None),
    };
    s.read_exact(&mut b[..2]).await?;
    let port = u16::from_be_bytes([b[0], b[1]]);
    // Only connections. What would need more than that (UDP) is refused and never goes beside the tunnel.
    if what != 1 {
        s.write_all(&[5, 7, 0, 1, 0, 0, 0, 0, 0, 0]).await?;
        return Ok(None);
    }
    Ok(Some((to, port)))
}
