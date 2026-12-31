//! Adapted from Poki native/launcher/src/pair.rs. Local Settings, explicit PIN only.
//! The app receives one opaque record synchronously for the device-only Keychain.
use crate::{Emitter, HOST, Problem, Result};
use idevice::remote_pairing::{PairableHost, PairableHostInfo, RpPairingFile, RpPairingSocket};
use serde_json::json;
use std::{collections::HashMap, net::IpAddr};
use tokio::net::TcpListener;
use zeroize::Zeroizing;

pub const HOST_ID_LENGTH: usize = 16;

fn same_device(peer: IpAddr, local: IpAddr) -> bool {
    let (peer, local) = (peer.to_canonical(), local.to_canonical());
    (peer == local && !peer.is_unspecified()) || (peer.is_loopback() && local.is_loopback())
}

pub async fn begin(emit: &Emitter, saved: &[u8]) -> Result<()> {
    let mut info = PairableHostInfo::generate(HOST, "Mac17,7");
    info.allows_pinless_pairing = false;
    if let Some(previous) = saved.get(..HOST_ID_LENGTH) {
        info.alt_irk.copy_from_slice(previous);
    }
    let identity = Zeroizing::new(info.alt_irk);
    let mut record = RpPairingFile::generate(HOST);
    let name = record.identifier();
    let txt: HashMap<_, _> = info.mdns_txt_records(name).into_iter().collect();
    #[cfg(test)]
    let listener = TcpListener::bind(("127.0.0.1", 0))
        .await
        .map_err(|_| Problem::Bonjour)?;
    #[cfg(not(test))]
    let listener = match TcpListener::bind(("::", 0)).await {
        Ok(listener) => listener,
        Err(_) => TcpListener::bind(("0.0.0.0", 0))
            .await
            .map_err(|_| Problem::Bonjour)?,
    };
    let port = listener.local_addr().map_err(|_| Problem::Bonjour)?.port();
    let advertisement = json!({"name":name,"port":port,"txt":txt}).to_string();
    if !emit.send(1, advertisement.as_bytes()) {
        return Err(Problem::Bonjour);
    }
    let stream = loop {
        let (stream, peer) = listener.accept().await.map_err(|_| Problem::Bonjour)?;
        let local = stream.local_addr().map_err(|_| Problem::Bonjour)?;
        if same_device(peer.ip(), local.ip()) {
            break stream;
        }
    };
    let mut host = PairableHost::new(RpPairingSocket::new_device(stream), info);
    host.accept(&mut record, |pin| {
        let pin = Zeroizing::new(pin);
        emit.send(2, pin.as_bytes());
        async {}
    })
    .await
    .map_err(|_| Problem::Pairing)?;
    drop(listener);
    let mut bytes = Zeroizing::new(identity.to_vec());
    bytes.extend_from_slice(&Zeroizing::new(record.to_bytes()));
    if !emit.send(3, &bytes) {
        return Err(Problem::Keychain);
    }
    Ok(())
}

pub fn read(bytes: &[u8]) -> Result<RpPairingFile> {
    let data = bytes.get(HOST_ID_LENGTH..).ok_or(Problem::Record)?;
    let record = RpPairingFile::from_bytes(data).map_err(|_| Problem::Record)?;
    if record.alt_irk().is_none_or(|id| id.len() != HOST_ID_LENGTH) {
        return Err(Problem::Record);
    }
    Ok(record)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rejects_other_devices_before_pairing() {
        let ip = |s: &str| s.parse().unwrap();
        assert!(!same_device(ip("192.168.0.2"), ip("192.168.0.1")));
        assert!(!same_device(ip("fe80::2"), ip("fe80::1")));
        assert!(!same_device(ip("::"), ip("::")));
        assert!(same_device(ip("::ffff:192.168.0.1"), ip("192.168.0.1")));
        assert!(same_device(ip("::1"), ip("127.0.0.1")));
    }
    #[test]
    fn rejects_partial_and_malformed_records() {
        for n in [0, 1, 15, 16, 100] {
            assert!(read(&vec![0; n]).is_err());
        }
        let mut record = RpPairingFile::generate("test");
        let mut data = vec![0; 16];
        data.extend_from_slice(&record.to_bytes());
        assert!(read(&data).is_err());
        record.alt_irk = Some(vec![1; 16]);
        data.truncate(16);
        data.extend_from_slice(&record.to_bytes());
        assert!(read(&data).is_ok());
    }
}
