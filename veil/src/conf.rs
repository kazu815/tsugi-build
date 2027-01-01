//! The file a WireGuard provider hands out.

use std::net::{IpAddr, Ipv4Addr, Ipv6Addr};

use base64::prelude::*;

/// Holds a secret key: it has no `Debug` and is never written anywhere.
pub struct Conf {
    pub private: [u8; 32],
    pub public: [u8; 32],
    pub shared: Option<[u8; 32]>,
    pub v4: Option<Ipv4Addr>,
    pub v6: Option<Ipv6Addr>,
    pub dns: Vec<IpAddr>,
    pub mtu: usize,
    /// "host:port"
    pub endpoint: String,
    pub keepalive: Option<u16>,
}

/// What is missing or can't be read, never what it said.
#[derive(Debug, PartialEq, Clone, Copy)]
#[repr(i32)]
pub enum Wrong {
    Private = -1,
    Address = -2,
    Public = -3,
    Endpoint = -4,
    Shared = -5,
}

fn key(s: &str) -> Option<[u8; 32]> {
    BASE64_STANDARD.decode(s).ok()?.try_into().ok()
}

impl Conf {
    pub fn parse(text: &str) -> Result<Self, Wrong> {
        let (mut private, mut public, mut shared, mut endpoint) = (None, None, None, None);
        let (mut v4, mut v6, mut dns, mut mtu, mut keepalive) = (None, None, vec![], 1420, None);
        let (mut part, mut peers) = (String::new(), 0);
        for line in text.trim_start_matches('\u{feff}').lines() {
            let line = line.split('#').next().unwrap_or("").trim();
            if line.starts_with('[') {
                part = line.trim_matches(['[', ']']).trim().to_ascii_lowercase();
                peers += (part == "peer") as i32;
                continue;
            }
            let Some((name, value)) = line.split_once('=') else { continue };
            let (name, value) = (name.trim().to_ascii_lowercase(), value.trim());
            match (part.as_str(), name.as_str()) {
                ("interface", "privatekey") => private = key(value),
                ("interface", "address") => {
                    for a in value.split(',') {
                        match a.trim().split('/').next().and_then(|a| a.parse::<IpAddr>().ok()) {
                            Some(IpAddr::V4(a)) => v4 = v4.or(Some(a)),
                            Some(IpAddr::V6(a)) => v6 = v6.or(Some(a)),
                            None => {}
                        }
                    }
                }
                ("interface", "dns") => dns.extend(value.split(',').filter_map(|d| d.trim().parse::<IpAddr>().ok())),
                ("interface", "mtu") => mtu = value.parse().unwrap_or(1420),
                // One peer carries everything; a second one would be for something else.
                ("peer", _) if peers > 1 => {}
                ("peer", "publickey") => public = key(value),
                ("peer", "presharedkey") => shared = Some(key(value).ok_or(Wrong::Shared)?),
                ("peer", "endpoint") => endpoint = value.rsplit_once(':').filter(|(h, p)| !h.is_empty() && p.parse::<u16>().is_ok_and(|p| p > 0)).map(|_| value.to_string()),
                ("peer", "persistentkeepalive") => keepalive = value.parse().ok().filter(|k| *k > 0),
                _ => {}
            }
        }
        if v4.is_none() && v6.is_none() {
            return Err(if private.is_none() { Wrong::Private } else { Wrong::Address });
        }
        Ok(Self {
            private: private.ok_or(Wrong::Private)?,
            public: public.ok_or(Wrong::Public)?,
            shared,
            v4,
            v6,
            dns,
            mtu: mtu.clamp(1280, 1420),
            endpoint: endpoint.ok_or(Wrong::Endpoint)?,
            keepalive,
        })
    }
}
