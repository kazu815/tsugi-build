//! The connection to the iPad's own services: installing profiles and apps.

use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::time::Duration;

use idevice::core_device_proxy::CoreDeviceProxy;
use idevice::heartbeat::HeartbeatClient;
use idevice::installation_proxy::InstallationProxyClient;
use idevice::lockdown::LockdownClient;
use idevice::misagent::MisagentClient;
use idevice::provider::IdeviceProvider;
use idevice::remote_pairing::{RemotePairingClient, RpPairingFile, RpPairingSocket, connect_tls_psk_tunnel_native};
use idevice::rsd::RsdHandshake;
use idevice::tcp::adapter::Adapter;
use idevice::tcp::handle::AdapterHandle;
use idevice::{IdeviceError, IdeviceService, RsdService};
use tokio::net::TcpStream;
use tokio::task::JoinHandle;
use tokio::time::timeout;

use crate::direct::{DirectProvider, LOCKDOWN_PORT, own_addresses};
use crate::events;
use crate::fail::{Code, Fail, Result, fail};
use crate::pairing::Records;
use crate::wireguard::{Keys, Mirror, PEER, PORT};

const PAIRING_PORT: u16 = 49152;

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Route {
    /// Wi-Fi, no VPN.
    Direct,
    /// Through the WireGuard app.
    Loopback,
}

pub struct Link {
    pub route: Route,
    pub udid: Option<String>,
    pub adapter: AdapterHandle,
    pub rsd: RsdHandshake,
    heartbeat: Option<JoinHandle<()>>,
    _lockdown: Option<LockdownClient>,
    _mirror: Option<Mirror>,
}

impl Drop for Link {
    fn drop(&mut self) {
        if let Some(h) = &self.heartbeat {
            h.abort();
        }
    }
}

impl Link {
    /// Tries every way the records allow, the one without a VPN first.
    pub async fn open(files: &[Records], keys: &Keys) -> Result<Self> {
        if files.iter().all(Records::is_empty) {
            return Err(fail(Code::NeedsPairing, "no pairing record"));
        }
        let addresses = own_addresses();
        let mut first: Option<Fail> = None;
        for pairing in files.iter().filter_map(|f| f.lockdown.as_ref()) {
            if addresses.is_empty() {
                first.get_or_insert(fail(Code::NoWifi, "no Wi-Fi address"));
            }
            for ip in &addresses {
                let provider = DirectProvider { ip: *ip, pairing: pairing.clone(), lockdown_port: LOCKDOWN_PORT };
                match timeout(Duration::from_secs(12), Self::direct(&provider)).await {
                    Ok(Ok(link)) => return Ok(link),
                    Ok(Err(e)) => note(&mut first, "Wi-Fi経由", e),
                    Err(_) => note(&mut first, "Wi-Fi経由", fail(Code::NoLink, "no answer in 12 s")),
                }
            }
        }
        let mut mirror = None;
        for file in files.iter().filter_map(|f| f.remote.as_ref()) {
            if mirror.is_none() {
                match Mirror::start(keys, PORT).await {
                    Ok(m) => mirror = Some(m),
                    Err(e) => {
                        note(&mut first, "WireGuard経由", fail(Code::NoLink, format!("port {PORT}: {e}")));
                        break;
                    }
                }
            }
            match timeout(Duration::from_secs(45), Self::loopback(file, IpAddr::V4(PEER), &addresses)).await {
                Ok(Ok(mut link)) => {
                    link._mirror = mirror;
                    return Ok(link);
                }
                Ok(Err(e)) => note(&mut first, "WireGuard経由", e),
                Err(_) => note(&mut first, "WireGuard経由", fail(Code::NoLink, "no answer in 45 s")),
            }
        }
        Err(first.unwrap_or_else(|| fail(Code::NoLink, "no way in")))
    }

    /// lockdownd → heartbeat, which keeps the connection allowed → CoreDeviceProxy's tunnel.
    pub async fn direct(provider: &DirectProvider) -> Result<Self> {
        let mut lockdown = LockdownClient::new(provider.connect(LOCKDOWN_PORT).await.map_err(no_link)?);
        let legacy = lockdown.start_session(&provider.pairing).await.map_err(|e| match format!("{e:?}") {
            t if t.contains("InvalidHostID") || t.contains("InvalidPairRecord") => fail(Code::PairingRefused, t),
            t => fail(Code::NoLink, t),
        })?;
        let udid = match lockdown.get_value(Some("UniqueDeviceID"), None).await {
            Ok(v) => v.as_string().map(str::to_string),
            Err(_) => None,
        };
        let mut heart = HeartbeatClient::new(service::<HeartbeatClient>(&mut lockdown, provider, legacy).await?);
        let heartbeat = tokio::spawn(async move {
            let mut wait = 15;
            while let Ok(next) = heart.get_marco(wait).await {
                if heart.send_polo().await.is_err() {
                    break;
                }
                wait = next + 5;
            }
        });
        let opened = async {
            let proxy = CoreDeviceProxy::new(service::<CoreDeviceProxy>(&mut lockdown, provider, legacy).await?).await?;
            let port = proxy.tunnel_info().server_rsd_port;
            let mut adapter = proxy.create_software_tunnel()?.to_async_handle();
            let stream = adapter.connect(port).await?;
            Ok::<_, Fail>((adapter, RsdHandshake::new(stream).await?))
        }
        .await;
        match opened {
            Ok((adapter, rsd)) => Ok(Self {
                route: Route::Direct,
                udid,
                adapter,
                rsd,
                heartbeat: Some(heartbeat),
                _lockdown: Some(lockdown),
                _mirror: None,
            }),
            Err(e) => {
                heartbeat.abort();
                Err(e)
            }
        }
    }

    async fn loopback(file: &RpPairingFile, peer: IpAddr, own: &[Ipv4Addr]) -> Result<Self> {
        let mut client = find_listener(peer).await?;
        let mut file = file.clone();
        client.validate_pairing(&mut file).await.map_err(|e| fail(Code::PairingRefused, format!("{e:?}")))?;

        // The iPad says which port it opened for the tunnel but not where, so try the ways
        // in turn, and again: the listener can take a moment.
        let hosts: Vec<IpAddr> = std::iter::once(peer).chain(own.iter().map(|ip| IpAddr::V4(*ip))).collect();
        let mut last = String::from("no tunnel");
        for _ in 0..3 {
            let port = client.create_tcp_listener().await?;
            for host in hosts.iter().cycle().take(hosts.len() * 4) {
                let stream = match timeout(Duration::from_millis(800), TcpStream::connect((*host, port))).await {
                    Ok(Ok(s)) => s,
                    Ok(Err(e)) => {
                        last = format!("tunnel {host}: {e}");
                        tokio::time::sleep(Duration::from_millis(150)).await;
                        continue;
                    }
                    Err(_) => {
                        last = format!("tunnel {host}: no answer");
                        continue;
                    }
                };
                match connect_tls_psk_tunnel_native(stream, client.encryption_key()).await {
                    Ok(tunnel) => {
                        let info = tunnel.info.clone();
                        let ip = |s: &str| s.parse::<IpAddr>().map_err(|e| fail(Code::NoLink, e.to_string()));
                        let (ours, theirs) = (ip(&info.client_address)?, ip(&info.server_address)?);
                        let mut adapter = Adapter::new(Box::new(tunnel.into_inner()), ours, theirs);
                        adapter.set_mss((info.mtu as usize).clamp(1280, 8192) - 60);
                        let mut adapter = adapter.to_async_handle();
                        let stream = adapter.connect(info.server_rsd_port).await?;
                        let rsd = RsdHandshake::new(stream).await?;
                        return Ok(Self {
                            route: Route::Loopback, udid: None, adapter, rsd,
                            heartbeat: None, _lockdown: None, _mirror: None,
                        });
                    }
                    Err(e) => {
                        // That used the listener up; ask for another.
                        last = format!("tunnel {host}: {e:?}");
                        break;
                    }
                }
            }
        }
        Err(fail(Code::NoLink, last))
    }

    pub fn udid(&self) -> Option<String> {
        self.udid.clone().or_else(|| {
            self.rsd.properties.get("UniqueDeviceID").and_then(|v| v.as_string()).map(str::to_string)
        })
    }

    pub async fn profiles(&mut self) -> Result<MisagentClient> {
        Ok(MisagentClient::connect_rsd(&mut self.adapter, &mut self.rsd).await?)
    }

    /// Of `ids`, the ones installed on the iPad.
    pub async fn installed(&mut self, ids: Vec<String>) -> Result<Vec<String>> {
        let mut client = InstallationProxyClient::connect_rsd(&mut self.adapter, &mut self.rsd).await?;
        Ok(client.get_apps(Some("Any"), Some(ids)).await?.into_keys().collect())
    }
}

fn note(first: &mut Option<Fail>, way: &str, e: Fail) {
    events::log(format!("{way}の接続: {}", e.detail));
    // A refused record says more than the silence of the way after it.
    if first.is_none() || (e.code == Code::PairingRefused && first.as_ref().is_some_and(|f| f.code == Code::NoLink)) {
        *first = Some(e);
    }
}

fn no_link(e: IdeviceError) -> Fail {
    fail(Code::NoLink, format!("{e:?}"))
}

async fn service<S: IdeviceService>(lockdown: &mut LockdownClient, provider: &DirectProvider, legacy: bool) -> Result<idevice::Idevice> {
    let (port, tls) = lockdown.start_service(S::service_name()).await.map_err(no_link)?;
    let mut stream = provider.connect(port).await.map_err(no_link)?;
    if tls {
        stream.start_session(&provider.pairing, legacy).await.map_err(no_link)?;
    }
    Ok(stream)
}

type Client = RemotePairingClient<RpPairingSocket<TcpStream>>;

async fn knock(at: SocketAddr, connect: Duration, answer: Duration) -> std::result::Result<Client, String> {
    let stream = timeout(connect, TcpStream::connect(at)).await.map_err(|_| "no answer".to_string())?.map_err(|e| e.to_string())?;
    let mut client = RemotePairingClient::new(RpPairingSocket::new(stream), "Tsugi");
    match timeout(answer, client.attempt_pair_verify()).await {
        Ok(Ok(_)) => Ok(client),
        Ok(Err(e)) => Err(format!("not the pairing service: {e:?}")),
        Err(_) => Err("silent".into()),
    }
}

/// The pairing service is on 49152 unless something else took that port first after a restart;
/// ports are handed out in order, so it is on one soon after.
async fn find_listener(peer: IpAddr) -> Result<Client> {
    let first = match knock(SocketAddr::new(peer, PAIRING_PORT), Duration::from_secs(5), Duration::from_secs(8)).await {
        Ok(client) => return Ok(client),
        Err(e) => e,
    };
    if first == "no answer" {
        return Err(fail(Code::NoLink, format!("{peer}: no answer (is WireGuard on?)")));
    }
    let ports: Vec<u16> = (PAIRING_PORT + 1..=PAIRING_PORT + 4096).filter(|p| *p != LOCKDOWN_PORT).collect();
    for group in ports.chunks(32) {
        let mut set = tokio::task::JoinSet::new();
        for port in group {
            let at = SocketAddr::new(peer, *port);
            set.spawn(async move { knock(at, Duration::from_secs(1), Duration::from_secs(2)).await.ok() });
        }
        while let Some(got) = set.join_next().await {
            if let Ok(Some(client)) = got {
                return Ok(client);
            }
        }
    }
    Err(fail(Code::NoLink, format!("{peer}:{PAIRING_PORT}: {first}")))
}
