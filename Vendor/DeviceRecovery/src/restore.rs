//! Adapted from Poki native/launcher/src/{remote,ddi}.rs.
//! Only the owner's phone via its local external loopback. No lockdown files or arbitrary URLs.
use crate::{Emitter, HOST, Problem, Result, image, pair};
use idevice::{
    IdeviceError,
    cryptexd::{CryptexdError, install_ddi},
    remote_pairing::{RemotePairingClient, RpPairingSocket, connect_tls_psk_tunnel_native},
    rsd::RsdHandshake,
    tcp::adapter::Adapter,
};
use std::{
    net::{IpAddr, Ipv4Addr},
    path::Path,
    time::Duration,
};
use tokio::{net::TcpStream, time::timeout};

const LOOPBACK: Ipv4Addr = Ipv4Addr::new(10, 7, 0, 1);
const CRYPTEXD: &str = "com.apple.security.cryptexd.remote";
const MOUNTED: [&str; 2] = [
    "com.apple.instruments.dtservicehub",
    "com.apple.dt.testmanagerd.remote",
];

fn classify(error: IdeviceError) -> Problem {
    match error {
        IdeviceError::DeveloperModeNotEnabled => Problem::Developer,
        IdeviceError::UnexpectedResponse(text)
            if idevice::tss::tss_error_status(&text)
                == Some(idevice::tss::TSS_STATUS_NOT_ELIGIBLE) =>
        {
            Problem::Refused
        }
        IdeviceError::Http(text) if idevice::tss::is_non_apple_tss_reply(&text) => Problem::Proxy,
        IdeviceError::Http(_) => Problem::Internet,
        IdeviceError::Socket(_) => Problem::Disconnected,
        IdeviceError::Cryptexd(CryptexdError::BadDdiBundle(_)) => Problem::Image,
        _ => Problem::Mount,
    }
}

async fn connect(port: u16) -> Result<TcpStream> {
    timeout(Duration::from_secs(4), TcpStream::connect((LOOPBACK, port)))
        .await
        .map_err(|_| Problem::Route)?
        .map_err(|_| Problem::Route)
}

pub async fn run(emit: &Emitter, saved: &[u8], port: u16, root: Option<&Path>) -> Result<()> {
    if port < 49152 {
        return Err(Problem::Route);
    }
    let mut pairing = pair::read(saved)?;
    let stream = connect(port).await?;
    let mut control = RemotePairingClient::new(RpPairingSocket::new(stream), HOST);
    timeout(Duration::from_secs(5), control.attempt_pair_verify())
        .await
        .map_err(|_| Problem::Handshake)?
        .map_err(|_| Problem::Handshake)?;
    // Never fall back to pair-setup or prompt on an expired record.
    control
        .validate_pairing(&mut pairing)
        .await
        .map_err(|_| Problem::Rejected)?;
    let server = control
        .create_tcp_listener()
        .await
        .map_err(|_| Problem::Tunnel)?;
    let stream = connect(server).await.map_err(|_| Problem::Tunnel)?;
    let tunnel = connect_tls_psk_tunnel_native(stream, control.encryption_key())
        .await
        .map_err(|_| Problem::Tunnel)?;
    let ip = |s: &str| s.parse::<IpAddr>().map_err(|_| Problem::Tunnel);
    let (client, server) = (
        ip(&tunnel.info.client_address)?,
        ip(&tunnel.info.server_address)?,
    );
    let port = tunnel.info.server_rsd_port;
    let mtu = tunnel.info.mtu as usize;
    let mut adapter = Adapter::new(Box::new(tunnel.into_inner()), client, server);
    adapter.set_mss(mtu.clamp(1280, 8192) - 60);
    let mut adapter = adapter.to_async_handle();
    let stream = adapter.connect(port).await.map_err(|_| Problem::Tunnel)?;
    let mut rsd = RsdHandshake::new(stream)
        .await
        .map_err(|_| Problem::Tunnel)?;
    let mounted = MOUNTED.iter().all(|s| rsd.services.contains_key(*s));
    if !mounted && !rsd.services.contains_key(CRYPTEXD) {
        return Err(Problem::Developer);
    }
    if !emit.send(4, &[]) {
        return Err(Problem::Cancelled);
    }
    // A connection test never personalizes or installs an image.
    if let Some(dir) = root.filter(|_| !mounted) {
        let assets = image::load(dir)?;
        if !emit.send(5, &[]) {
            return Err(Problem::Cancelled);
        }
        install_ddi(&mut adapter, &mut rsd, &assets)
            .await
            .map_err(classify)?;
    }
    drop(control);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn authorization_and_network_errors_do_not_erase_pairing() {
        assert_eq!(
            classify(IdeviceError::DeveloperModeNotEnabled),
            Problem::Developer
        );
        assert_eq!(
            classify(IdeviceError::Http("network".into())),
            Problem::Internet
        );
        assert_eq!(classify(IdeviceError::ImageNotMounted), Problem::Mount);
    }
}
