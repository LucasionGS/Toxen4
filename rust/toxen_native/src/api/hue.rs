//! Philips Hue Entertainment streaming for the desktop and Android apps.
//!
//! The functions exist on every target so the generated bridge compiles to
//! WebAssembly and iOS too; where `toxen_hue` isn't built (the web, and iOS,
//! where its `nix` dependency doesn't compile), each one returns the same
//! "not available" error.

#[cfg(not(any(target_family = "wasm", target_os = "ios")))]
static SESSION: std::sync::Mutex<Option<toxen_hue::Session>> = std::sync::Mutex::new(None);

/// The shared session slot. A poisoned lock still holds a usable slot.
#[cfg(not(any(target_family = "wasm", target_os = "ios")))]
fn session() -> std::sync::MutexGuard<'static, Option<toxen_hue::Session>> {
    SESSION
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

#[cfg(any(target_family = "wasm", target_os = "ios"))]
const UNAVAILABLE: &str = "Philips Hue isn't available on this platform.";

/// Opens the entertainment stream to the bridge at `bridge_ip` (UDP 2100),
/// with `identity` as the PSK identity and the hex `client_key` as the key.
/// Closes a session that is already open first.
pub fn hue_connect(
    bridge_ip: String,
    identity: String,
    client_key: String,
    timeout_ms: u32,
) -> Result<(), String> {
    #[cfg(not(any(target_family = "wasm", target_os = "ios")))]
    {
        let mut slot = session();
        if let Some(previous) = slot.take() {
            previous.close();
        }
        let ip: std::net::IpAddr = bridge_ip
            .trim()
            .parse()
            .map_err(|_| format!("\"{bridge_ip}\" isn't an IP address."))?;
        let config = toxen_hue::Config {
            address: std::net::SocketAddr::new(ip, toxen_hue::STREAM_PORT),
            identity,
            psk: toxen_hue::parse_psk_hex(&client_key).map_err(|error| error.to_string())?,
            handshake_timeout: std::time::Duration::from_millis(u64::from(timeout_ms)),
        };
        *slot = Some(toxen_hue::Session::connect(config).map_err(|error| error.to_string())?);
        Ok(())
    }
    #[cfg(any(target_family = "wasm", target_os = "ios"))]
    {
        let _ = (bridge_ip, identity, client_key, timeout_ms);
        Err(UNAVAILABLE.to_string())
    }
}

/// Sends one HueStream frame. Fails when no session is open or the bridge
/// dropped it.
pub fn hue_send(frame: Vec<u8>) -> Result<(), String> {
    #[cfg(not(any(target_family = "wasm", target_os = "ios")))]
    {
        match session().as_ref() {
            Some(session) => session.send(&frame).map_err(|error| error.to_string()),
            None => Err(toxen_hue::Error::Closed.to_string()),
        }
    }
    #[cfg(any(target_family = "wasm", target_os = "ios"))]
    {
        let _ = frame;
        Err(UNAVAILABLE.to_string())
    }
}

/// Whether a session is open and the bridge still holds it.
pub fn hue_is_open() -> bool {
    #[cfg(not(any(target_family = "wasm", target_os = "ios")))]
    {
        session().as_ref().is_some_and(toxen_hue::Session::is_open)
    }
    #[cfg(any(target_family = "wasm", target_os = "ios"))]
    {
        false
    }
}

/// Sends the close_notify and closes the session, waiting at most 800 ms.
/// Does nothing when no session is open.
pub fn hue_close() {
    #[cfg(not(any(target_family = "wasm", target_os = "ios")))]
    {
        let previous = session().take();
        if let Some(previous) = previous {
            previous.close();
        }
    }
}
