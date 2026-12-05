//! Loopback tests: a local DTLS-PSK server stands in for the bridge.

use std::io::Read;
use std::net::{SocketAddr, UdpSocket as StdUdpSocket};
use std::process::{Command, Stdio};
use std::sync::{Arc, Mutex, mpsc};
use std::time::{Duration, Instant};

use webrtc_util::conn::Listener;

use super::*;

const IDENTITY: &str = "0f1e2d3c-4b5a-6978-8796-a5b4c3d2e1f0";
const KEY_HEX: &str = "00112233445566778899AABBCCDDEEFF";
const AREA_ID: &str = "1a8d99cc-967b-44f2-9202-43f976c0fa6b";

/// A HueStream v2 frame in Toxen3's byte layout (`HueAPI.ts`): sequence 1,
/// channel 0 red and channel 1 rgb(16, 32, 48).
fn sample_frame() -> Vec<u8> {
    let mut frame = b"HueStream".to_vec();
    frame.extend_from_slice(&[0x02, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00]);
    frame.extend_from_slice(AREA_ID.as_bytes());
    frame.extend_from_slice(&[0x00, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00]);
    frame.extend_from_slice(&[0x01, 0x10, 0x10, 0x20, 0x20, 0x30, 0x30]);
    frame
}

fn client_config(address: SocketAddr) -> Result<Config, Error> {
    Ok(Config {
        address,
        identity: IDENTITY.to_string(),
        psk: parse_psk_hex(KEY_HEX)?,
        handshake_timeout: Duration::from_secs(5),
    })
}

#[test]
fn parses_the_client_key() -> Result<(), Error> {
    assert_eq!(parse_psk_hex("00ff10")?, vec![0x00, 0xff, 0x10]);
    assert!(matches!(parse_psk_hex(""), Err(Error::InvalidKey)));
    assert!(matches!(parse_psk_hex("abc"), Err(Error::InvalidKey)));
    assert!(matches!(parse_psk_hex("zz"), Err(Error::InvalidKey)));
    Ok(())
}

/// What the loopback server saw.
#[derive(Debug, Default)]
struct Seen {
    identity: Option<Vec<u8>>,
    frame: Option<Vec<u8>>,
    closed: bool,
}

/// Runs a `webrtc-dtls` server that accepts one session, records the
/// client's identity and first datagram, then waits for the close_notify.
fn spawn_server() -> Result<(SocketAddr, mpsc::Receiver<Seen>), Box<dyn std::error::Error>> {
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(1)
        .enable_all()
        .build()?;
    let identity = Arc::new(Mutex::new(None::<Vec<u8>>));
    let seen_identity = Arc::clone(&identity);
    let psk = parse_psk_hex(KEY_HEX)?;
    let config = DtlsConfig {
        cipher_suites: vec![CipherSuiteId::Tls_Psk_With_Aes_128_Gcm_Sha256],
        psk: Some(Arc::new(move |client_identity: &[u8]| {
            if let Ok(mut slot) = seen_identity.lock() {
                *slot = Some(client_identity.to_vec());
            }
            Ok(psk.clone())
        })),
        extended_master_secret: ExtendedMasterSecretType::Request,
        ..Default::default()
    };
    let listener = runtime.block_on(webrtc_dtls::listener::listen("127.0.0.1:0", config))?;
    let address = runtime.block_on(listener.addr())?;

    let (sender, receiver) = mpsc::channel();
    std::thread::spawn(move || {
        let seen = runtime.block_on(async move {
            let mut seen = Seen::default();
            let Ok((conn, _)) = listener.accept().await else {
                return seen;
            };
            let mut buffer = vec![0u8; 1500];
            if let Ok(length) = conn.recv(&mut buffer).await {
                seen.frame = buffer.get(..length).map(<[u8]>::to_vec);
            }
            let closed = tokio::time::timeout(Duration::from_secs(3), conn.recv(&mut buffer));
            seen.closed = matches!(closed.await, Ok(Err(_)));
            seen.identity = identity.lock().ok().and_then(|slot| slot.clone());
            seen
        });
        let _ = sender.send(seen);
    });
    Ok((address, receiver))
}

#[test]
fn streams_a_frame_over_a_loopback_handshake() -> Result<(), Box<dyn std::error::Error>> {
    let (address, seen) = spawn_server()?;
    let session = Session::connect(client_config(address)?)?;
    assert!(session.is_open());
    session.send(&sample_frame())?;
    session.close();

    let seen = seen.recv_timeout(Duration::from_secs(10))?;
    assert_eq!(seen.identity.as_deref(), Some(IDENTITY.as_bytes()));
    assert_eq!(seen.frame, Some(sample_frame()));
    assert!(seen.closed, "the server never saw the close_notify");
    Ok(())
}

#[test]
fn a_wrong_key_fails_the_handshake() -> Result<(), Box<dyn std::error::Error>> {
    let (address, _seen) = spawn_server()?;
    let mut config = client_config(address)?;
    config.psk = parse_psk_hex("ffeeddccbbaa99887766554433221100")?;
    config.handshake_timeout = Duration::from_secs(3);
    assert!(Session::connect(config).is_err());
    Ok(())
}

#[test]
fn a_silent_bridge_times_out() -> Result<(), Box<dyn std::error::Error>> {
    // Bound but never answered
    let silent = StdUdpSocket::bind("127.0.0.1:0")?;
    let mut config = client_config(silent.local_addr()?)?;
    config.handshake_timeout = Duration::from_millis(400);
    assert!(matches!(Session::connect(config), Err(Error::Timeout(400))));
    Ok(())
}

/// Interoperability with OpenSSL's DTLS server, a second implementation of
/// the same suite (closer to the bridge's mbedTLS than our own server).
/// Skipped when the `openssl` binary isn't installed.
#[test]
fn streams_a_frame_to_openssl_s_server() -> Result<(), Box<dyn std::error::Error>> {
    if Command::new("openssl").arg("version").output().is_err() {
        eprintln!("openssl isn't installed; skipping the interop test");
        return Ok(());
    }
    let port = StdUdpSocket::bind("127.0.0.1:0")?.local_addr()?.port();
    let mut server = Command::new("openssl")
        .args(["s_server", "-dtls1_2", "-nocert", "-naccept", "1"])
        .args(["-accept", &format!("127.0.0.1:{port}")])
        .args(["-psk", KEY_HEX, "-cipher", "PSK-AES128-GCM-SHA256"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let mut stdout = server.stdout.take().ok_or("no stdout")?;
    let (sender, output) = mpsc::channel();
    std::thread::spawn(move || {
        let mut all = Vec::new();
        let mut chunk = [0u8; 4096];
        while let Ok(length) = stdout.read(&mut chunk) {
            if length == 0 {
                break;
            }
            all.extend_from_slice(chunk.get(..length).unwrap_or_default());
            let _ = sender.send(all.clone());
        }
    });

    // Wait for the server to listen
    let deadline = Instant::now() + Duration::from_secs(5);
    let mut printed = Vec::new();
    while !String::from_utf8_lossy(&printed).contains("ACCEPT") {
        let left = deadline.saturating_duration_since(Instant::now());
        printed = output.recv_timeout(left)?;
    }

    let address: SocketAddr = ([127, 0, 0, 1], port).into();
    let result = (|| -> Result<(), Box<dyn std::error::Error>> {
        let session = Session::connect(client_config(address)?)?;
        session.send(&sample_frame())?;
        let frame = sample_frame();
        let deadline = Instant::now() + Duration::from_secs(5);
        while !printed.windows(frame.len()).any(|window| window == frame) {
            let left = deadline.saturating_duration_since(Instant::now());
            printed = output.recv_timeout(left)?;
        }
        session.close();
        let text = String::from_utf8_lossy(&printed);
        assert!(text.contains("PSK-AES128-GCM-SHA256"), "{text}");
        Ok(())
    })();
    let _ = server.kill();
    let _ = server.wait();
    result
}
