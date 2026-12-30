//! Reaching this iPad's own lockdownd over Wi-Fi with no VPN.
//!
//! iOS turns down an ordinary connection from an app to port 62078 on the device it runs on,
//! and since 26.4 lockdownd hangs up on one that comes from a VPN's address. A dual-stack
//! IPv6 socket bound to the loopback interface, dialling the iPad's own Wi-Fi address in its
//! IPv4-mapped form, is taken. That this works was found by zhosix/ldprobe and measured on an
//! iPhone with iOS 27.3.1 by SideInstaller's authors; this is written from that description,
//! with no code of theirs. It needs a pairing record made by a computer.

use std::future::Future;
use std::net::{IpAddr, Ipv4Addr, SocketAddr, SocketAddrV6};
use std::pin::Pin;
use std::time::Duration;

use idevice::pairing_file::PairingFile;
use idevice::provider::IdeviceProvider;
use idevice::{Idevice, IdeviceError};
use socket2::{Domain, Protocol, Socket, Type};
use tokio::net::{TcpSocket, TcpStream};

pub const LOCKDOWN_PORT: u16 = 62078;
const CONNECT_LIMIT: Duration = Duration::from_millis(2500);

/// This iPad's own addresses on a network it shares with others: Wi-Fi first (`en0`, then
/// any other `en`), then Personal Hotspot's bridge.
pub fn own_addresses() -> Vec<Ipv4Addr> {
    let all = if_addrs::get_if_addrs().unwrap_or_default();
    pick(all.into_iter().filter_map(|i| match i.addr.ip() {
        IpAddr::V4(ip) => Some((i.name, ip)),
        IpAddr::V6(_) => None,
    }))
}

fn pick(all: impl Iterator<Item = (String, Ipv4Addr)>) -> Vec<Ipv4Addr> {
    let mut usable: Vec<(u8, Ipv4Addr)> = all
        .filter(|(_, ip)| !ip.is_loopback() && !ip.is_link_local() && !ip.is_unspecified())
        .filter_map(|(name, ip)| match name.as_str() {
            "en0" => Some((0, ip)),
            n if n.starts_with("en") => Some((1, ip)),
            n if n.starts_with("bridge") => Some((2, ip)),
            _ => None,
        })
        .collect();
    usable.sort_by_key(|(rank, _)| *rank);
    usable.into_iter().map(|(_, ip)| ip).collect()
}

#[derive(Debug, Clone)]
pub struct DirectProvider {
    pub ip: Ipv4Addr,
    pub pairing: PairingFile,
    /// lockdownd's port, another one only in tests.
    pub lockdown_port: u16,
}

impl DirectProvider {
    pub async fn dial(ip: Ipv4Addr, port: u16) -> std::io::Result<TcpStream> {
        let socket = match Socket::new(Domain::IPV6, Type::STREAM, Some(Protocol::TCP)) {
            Ok(socket) => socket,
            // Test machines can lack IPv6; an iPad always has it.
            #[cfg(not(any(target_os = "ios", target_os = "macos")))]
            Err(_) => return TcpStream::connect((ip, port)).await,
            #[cfg(any(target_os = "ios", target_os = "macos"))]
            Err(e) => return Err(e),
        };
        socket.set_only_v6(false)?;
        #[cfg(any(target_os = "ios", target_os = "macos"))]
        {
            let lo0 = unsafe { libc::if_nametoindex(c"lo0".as_ptr()) };
            let index = std::num::NonZeroU32::new(lo0).ok_or_else(std::io::Error::last_os_error)?;
            socket.bind_device_by_index_v6(Some(index))?;
            socket.set_nosigpipe(true)?;
        }
        socket.set_nonblocking(true)?;
        let to = SocketAddr::V6(SocketAddrV6::new(ip.to_ipv6_mapped(), port, 0, 0));
        let socket = TcpSocket::from_std_stream(socket.into());
        tokio::time::timeout(CONNECT_LIMIT, socket.connect(to))
            .await
            .map_err(|_| std::io::Error::from(std::io::ErrorKind::TimedOut))?
    }
}

impl IdeviceProvider for DirectProvider {
    fn connect(&self, port: u16) -> Pin<Box<dyn Future<Output = Result<Idevice, IdeviceError>> + Send>> {
        let (ip, port) = (self.ip, if port == LOCKDOWN_PORT { self.lockdown_port } else { port });
        Box::pin(async move { Ok(Idevice::new(Box::new(Self::dial(ip, port).await?), "Tsugi")) })
    }

    fn label(&self) -> &str {
        "Tsugi"
    }

    fn get_pairing_file(&self) -> Pin<Box<dyn Future<Output = Result<PairingFile, IdeviceError>> + Send>> {
        let pairing = self.pairing.clone();
        Box::pin(async move { Ok(pairing) })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wifi_comes_first_and_tunnels_never() {
        let list = [("lo0", "127.0.0.1"), ("utun3", "10.7.0.10"), ("bridge100", "172.20.10.1"), ("en2", "192.168.1.9"),
                    ("pdp_ip0", "10.1.2.3"), ("en0", "192.168.1.5"), ("en1", "169.254.3.3"), ("awdl0", "10.0.0.1")];
        let got = pick(list.iter().map(|(n, ip)| (n.to_string(), ip.parse().unwrap())));
        assert_eq!(got.iter().map(|x| x.to_string()).collect::<Vec<_>>(), ["192.168.1.5", "192.168.1.9", "172.20.10.1"]);
    }

    #[tokio::test]
    async fn a_dual_stack_socket_reaches_ipv4() {
        let l = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let port = l.local_addr().unwrap().port();
        let _stream = DirectProvider::dial(Ipv4Addr::LOCALHOST, port).await.unwrap();
        assert_eq!(l.accept().await.unwrap().1.ip().to_string(), "127.0.0.1");
    }
}
