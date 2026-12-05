//! Philips Hue Entertainment streaming: a DTLS 1.2 session with a pre-shared
//! key (`TLS_PSK_WITH_AES_128_GCM_SHA256`) to the bridge's UDP port 2100.
//!
//! The session carries HueStream v2 frames, which the Dart side encodes.
//! Toxen3 used `node-dtls-client` for the same handshake.

use std::net::SocketAddr;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

use tokio::net::UdpSocket;
use tokio::runtime::Runtime;
use webrtc_dtls::cipher_suite::CipherSuiteId;
use webrtc_dtls::config::{Config as DtlsConfig, ExtendedMasterSecretType};
use webrtc_dtls::conn::DTLSConn;

/// UDP port the bridge streams on.
pub const STREAM_PORT: u16 = 2100;

/// How long [Session::close] waits for the close_notify to go out.
const CLOSE_WAIT: Duration = Duration::from_millis(800);

/// What can go wrong with a session.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The client key isn't hex.
    #[error(
        "The Hue client key isn't a hexadecimal string. Register with the bridge again to get a new one."
    )]
    InvalidKey,

    /// The PSK identity is empty.
    #[error("The Hue application id is empty. Register with the bridge again.")]
    EmptyIdentity,

    /// The local UDP socket couldn't be opened.
    #[error("Couldn't open a UDP socket to the Hue bridge: {0}")]
    Socket(#[from] std::io::Error),

    /// The background runtime couldn't start.
    #[error("Couldn't start the Hue stream worker: {0}")]
    Runtime(std::io::Error),

    /// The bridge didn't finish the handshake in time.
    #[error(
        "The DTLS handshake with the Hue bridge timed out after {0} ms. Check that the entertainment area was started and that nothing else is streaming to it."
    )]
    Timeout(u128),

    /// The bridge refused the handshake.
    #[error("The DTLS handshake with the Hue bridge failed: {0}")]
    Handshake(String),

    /// The session is closed.
    #[error("The Hue entertainment stream is closed.")]
    Closed,

    /// A frame couldn't be sent.
    #[error("Sending to the Hue bridge failed: {0}")]
    Send(String),
}

/// Where and how to connect.
pub struct Config {
    /// The bridge's address, normally its IP and [STREAM_PORT].
    pub address: SocketAddr,
    /// The PSK identity: the `hue-application-id` of the app's key.
    pub identity: String,
    /// The pre-shared key: the bridge's `clientkey` decoded from hex.
    pub psk: Vec<u8>,
    /// How long the handshake may take.
    pub handshake_timeout: Duration,
}

/// Decodes the `clientkey` the bridge returned at registration (32 hex digits).
pub fn parse_psk_hex(hex: &str) -> Result<Vec<u8>, Error> {
    let hex = hex.trim();
    if hex.is_empty() || !hex.len().is_multiple_of(2) {
        return Err(Error::InvalidKey);
    }
    (0..hex.len())
        .step_by(2)
        .map(|i| {
            hex.get(i..i + 2)
                .and_then(|pair| u8::from_str_radix(pair, 16).ok())
                .ok_or(Error::InvalidKey)
        })
        .collect()
}

/// The DTLS settings both the bridge and the tests' server agree on.
fn dtls_config(identity: &str, psk: Vec<u8>) -> DtlsConfig {
    DtlsConfig {
        cipher_suites: vec![CipherSuiteId::Tls_Psk_With_Aes_128_Gcm_Sha256],
        psk: Some(Arc::new(move |_hint: &[u8]| Ok(psk.clone()))),
        // The client sends this as its PSK identity
        psk_identity_hint: Some(identity.as_bytes().to_vec()),
        extended_master_secret: ExtendedMasterSecretType::Request,
        ..Default::default()
    }
}

/// An open entertainment stream.
pub struct Session {
    runtime: Runtime,
    conn: Arc<DTLSConn>,
    open: Arc<AtomicBool>,
}

impl Session {
    /// Opens the UDP socket and runs the handshake. Blocks the calling
    /// thread, which must not be inside a Tokio runtime.
    pub fn connect(config: Config) -> Result<Session, Error> {
        if config.identity.is_empty() {
            return Err(Error::EmptyIdentity);
        }
        let runtime = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(1)
            .thread_name("toxen-hue")
            .enable_all()
            .build()
            .map_err(Error::Runtime)?;

        let timeout = config.handshake_timeout;
        let conn = runtime.block_on(async move {
            let bind: SocketAddr = if config.address.is_ipv4() {
                ([0, 0, 0, 0], 0).into()
            } else {
                ([0u16; 8], 0).into()
            };
            let socket = UdpSocket::bind(bind).await?;
            socket.connect(config.address).await?;
            let handshake = DTLSConn::new(
                Arc::new(socket),
                dtls_config(&config.identity, config.psk),
                true,
                None,
            );
            match tokio::time::timeout(timeout, handshake).await {
                Ok(Ok(conn)) => Ok(Arc::new(conn)),
                Ok(Err(error)) => Err(Error::Handshake(error.to_string())),
                Err(_) => Err(Error::Timeout(timeout.as_millis())),
            }
        })?;

        let open = Arc::new(AtomicBool::new(true));
        // The bridge sends nothing but a close_notify; reading notices it,
        // and any other read error, so the app can reconnect
        let reader = Arc::clone(&conn);
        let reader_open = Arc::clone(&open);
        runtime.spawn(async move {
            let mut buffer = vec![0u8; 1500];
            while reader.read(&mut buffer, None).await.is_ok() {}
            reader_open.store(false, Ordering::SeqCst);
        });

        Ok(Session {
            runtime,
            conn,
            open,
        })
    }

    /// Whether the bridge still holds the session.
    pub fn is_open(&self) -> bool {
        self.open.load(Ordering::SeqCst)
    }

    /// Sends one datagram, normally a HueStream v2 frame.
    pub fn send(&self, frame: &[u8]) -> Result<(), Error> {
        if !self.is_open() {
            return Err(Error::Closed);
        }
        let conn = Arc::clone(&self.conn);
        match self
            .runtime
            .block_on(async move { conn.write(frame, Some(Duration::from_secs(1))).await })
        {
            Ok(_) => Ok(()),
            Err(error) => {
                self.open.store(false, Ordering::SeqCst);
                Err(Error::Send(error.to_string()))
            }
        }
    }

    /// Sends the close_notify and waits for it to leave, bounded by 800 ms.
    /// The bridge frees its single entertainment slot at once on a clean
    /// close, but locks it for a minute or more when a session just vanishes.
    pub fn close(self) {
        self.open.store(false, Ordering::SeqCst);
        let conn = Arc::clone(&self.conn);
        // A close that fails or times out still drops the socket below
        let _ = self
            .runtime
            .block_on(async move { tokio::time::timeout(CLOSE_WAIT, conn.close()).await });
        self.runtime.shutdown_timeout(CLOSE_WAIT);
    }
}

#[cfg(test)]
mod tests;
