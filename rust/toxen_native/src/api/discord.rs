//! Discord rich presence for the desktop app.
//!
//! The functions exist on every target so the generated bridge compiles to
//! WebAssembly too; where `toxen_discord` isn't built (the web), each one
//! returns the same "not available" error.

/// Which "Listening to" or "Watching" line Discord shows.
pub enum DiscordActivityKind {
    /// "Listening to ..."
    Listening,
    /// "Watching ..."
    Watching,
}

/// A rich presence activity.
pub struct DiscordActivity {
    /// Listening or watching.
    pub kind: DiscordActivityKind,
    /// The first line.
    pub details: String,
    /// The second line.
    pub state: Option<String>,
    /// When the activity started, in Unix seconds.
    pub start_timestamp: Option<i64>,
    /// Key of the large image uploaded to the Discord application.
    pub large_image: String,
    /// Tooltip of the large image.
    pub large_text: String,
    /// Label of the one button.
    pub button_label: Option<String>,
    /// URL of the one button.
    pub button_url: Option<String>,
}

#[cfg(not(target_family = "wasm"))]
static CONNECTION: std::sync::Mutex<toxen_discord::Connection> =
    std::sync::Mutex::new(toxen_discord::Connection::new());

/// The shared connection. A poisoned lock still holds a usable connection.
#[cfg(not(target_family = "wasm"))]
fn connection() -> std::sync::MutexGuard<'static, toxen_discord::Connection> {
    CONNECTION
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

#[cfg(not(target_family = "wasm"))]
fn to_native(activity: DiscordActivity) -> toxen_discord::Activity {
    toxen_discord::Activity {
        kind: match activity.kind {
            DiscordActivityKind::Listening => toxen_discord::Kind::Listening,
            DiscordActivityKind::Watching => toxen_discord::Kind::Watching,
        },
        details: activity.details,
        state: activity.state,
        start_timestamp: activity.start_timestamp,
        large_image: activity.large_image,
        large_text: activity.large_text,
        button: activity.button_label.zip(activity.button_url),
    }
}

#[cfg(target_family = "wasm")]
const UNAVAILABLE: &str = "Discord presence isn't available in the web app.";

/// Connects to the Discord desktop app as the application `application_id`.
/// Does nothing when already connected. Fails at once when Discord isn't running.
pub fn discord_connect(application_id: String) -> Result<(), String> {
    #[cfg(not(target_family = "wasm"))]
    {
        connection()
            .connect(&application_id)
            .map_err(|error| error.to_string())
    }
    #[cfg(target_family = "wasm")]
    {
        let _ = application_id;
        Err(UNAVAILABLE.to_string())
    }
}

/// Shows `activity` on the user's Discord profile. Fails when not connected
/// or when Discord closed the connection; the connection is then dropped.
pub fn discord_set_activity(activity: DiscordActivity) -> Result<(), String> {
    #[cfg(not(target_family = "wasm"))]
    {
        connection()
            .set_activity(&to_native(activity))
            .map_err(|error| error.to_string())
    }
    #[cfg(target_family = "wasm")]
    {
        let _ = activity;
        Err(UNAVAILABLE.to_string())
    }
}

/// Clears the activity and closes the connection. Does nothing when not connected.
pub fn discord_disconnect() {
    #[cfg(not(target_family = "wasm"))]
    connection().disconnect();
}
