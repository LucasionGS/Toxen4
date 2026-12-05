//! Discord rich presence over the local Discord IPC socket.
//!
//! A thin wrapper around `discord-rich-presence` that keeps one connection and
//! sends one activity at a time. Nothing here blocks on a timer: connecting to
//! a Discord that isn't running fails at once, and every failure drops the
//! connection so the caller's next [`Presence::connect`] starts fresh.

use discord_rich_presence::activity::{
    Activity as RawActivity, ActivityType, Assets, Button, Timestamps,
};
use discord_rich_presence::{DiscordIpc, DiscordIpcClient};

/// What went wrong talking to Discord.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// Discord isn't running, or its IPC socket can't be found or opened.
    #[error(
        "Couldn't reach Discord ({0}). Start the Discord desktop app, then change a song to try again."
    )]
    Connect(String),
    /// A call needed a connection and there is none.
    #[error("Not connected to Discord. Connect first.")]
    NotConnected,
    /// Discord closed the connection or didn't accept the activity.
    #[error("Discord stopped answering ({0}). Presence will reconnect on the next update.")]
    Send(String),
}

/// Which "Listening to" or "Watching" line Discord shows.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    /// "Listening to ..." (activity type 2).
    Listening,
    /// "Watching ..." (activity type 3).
    Watching,
}

/// A rich presence activity, in the plain form Toxen sends.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Activity {
    /// Listening or watching.
    pub kind: Kind,
    /// The first line.
    pub details: String,
    /// The second line, when there is one.
    pub state: Option<String>,
    /// When the activity started, in Unix seconds. Discord shows the elapsed time.
    pub start_timestamp: Option<i64>,
    /// Key of the large image uploaded to the Discord application.
    pub large_image: String,
    /// Tooltip of the large image.
    pub large_text: String,
    /// Label and URL of the one button.
    pub button: Option<(String, String)>,
}

/// Builds the `discord-rich-presence` activity for [`Activity`] `activity`.
pub fn build_activity(activity: &Activity) -> RawActivity<'_> {
    let mut built = RawActivity::new()
        .activity_type(match activity.kind {
            Kind::Listening => ActivityType::Listening,
            Kind::Watching => ActivityType::Watching,
        })
        .details(activity.details.as_str())
        .assets(
            Assets::new()
                .large_image(activity.large_image.as_str())
                .large_text(activity.large_text.as_str()),
        );
    if let Some(state) = &activity.state {
        built = built.state(state.as_str());
    }
    if let Some(start) = activity.start_timestamp {
        built = built.timestamps(Timestamps::new().start(start));
    }
    if let Some((label, url)) = &activity.button {
        built = built.buttons(vec![Button::new(label.as_str(), url.as_str())]);
    }
    built
}

/// The one connection to Discord.
#[derive(Default)]
pub struct Connection {
    client: Option<DiscordIpcClient>,
}

impl Connection {
    /// A connection that is not open yet.
    pub const fn new() -> Self {
        Self { client: None }
    }

    /// Whether a connection is open.
    pub fn is_connected(&self) -> bool {
        self.client.is_some()
    }

    /// Connects to Discord as the application `application_id`. Does nothing
    /// when already connected to it.
    pub fn connect(&mut self, application_id: &str) -> Result<(), Error> {
        if let Some(client) = &self.client {
            if client.get_client_id() == application_id {
                return Ok(());
            }
            self.disconnect();
        }
        let mut client = DiscordIpcClient::new(application_id);
        client
            .connect()
            .map_err(|error| Error::Connect(error.to_string()))?;
        self.client = Some(client);
        Ok(())
    }

    /// Shows `activity`. On a failure the connection is dropped.
    pub fn set_activity(&mut self, activity: &Activity) -> Result<(), Error> {
        let client = self.client.as_mut().ok_or(Error::NotConnected)?;
        // The reply isn't read: `recv` has no timeout, and a frozen Discord
        // would block every later call while the global lock is held.
        let result = client.set_activity(build_activity(activity));
        self.drop_on_error(result)
    }

    /// Removes the activity from the profile and keeps the connection.
    pub fn clear(&mut self) -> Result<(), Error> {
        let client = self.client.as_mut().ok_or(Error::NotConnected)?;
        let result = client.clear_activity();
        self.drop_on_error(result)
    }

    /// Clears the activity and closes the connection. Does nothing when not connected.
    pub fn disconnect(&mut self) {
        if let Some(mut client) = self.client.take() {
            // Closing is best effort: Discord drops the activity with the socket anyway
            let _ = client.clear_activity();
            let _ = client.close();
        }
    }

    fn drop_on_error(
        &mut self,
        result: Result<(), discord_rich_presence::error::Error>,
    ) -> Result<(), Error> {
        result.map_err(|error| {
            self.client = None;
            Error::Send(error.to_string())
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{Value, json};

    fn sample() -> Activity {
        Activity {
            kind: Kind::Listening,
            details: "Listening to Artist - Title".to_string(),
            state: Some("From YouTube".to_string()),
            start_timestamp: Some(1_700_000_000),
            large_image: "toxen".to_string(),
            large_text: "Toxen 4.0.0".to_string(),
            button: Some(("Get Toxen".to_string(), "https://toxen.net".to_string())),
        }
    }

    fn to_json(activity: &Activity) -> Value {
        serde_json::to_value(build_activity(activity)).unwrap_or(Value::Null)
    }

    #[test]
    fn full_activity_maps_every_field() {
        assert_eq!(
            to_json(&sample()),
            json!({
                "type": 2,
                "details": "Listening to Artist - Title",
                "state": "From YouTube",
                "timestamps": { "start": 1_700_000_000 },
                "assets": { "large_image": "toxen", "large_text": "Toxen 4.0.0" },
                "buttons": [{ "label": "Get Toxen", "url": "https://toxen.net" }],
            })
        );
    }

    #[test]
    fn watching_and_missing_fields() {
        let activity = Activity {
            kind: Kind::Watching,
            state: None,
            start_timestamp: None,
            button: None,
            ..sample()
        };
        let value = to_json(&activity);
        assert_eq!(value["type"], 3);
        assert!(value.get("state").is_none());
        assert!(value.get("timestamps").is_none());
        assert!(value.get("buttons").is_none());
    }

    #[test]
    fn calls_without_a_connection_fail_cleanly() {
        let mut connection = Connection::new();
        assert!(!connection.is_connected());
        assert!(matches!(
            connection.set_activity(&sample()),
            Err(Error::NotConnected)
        ));
        assert!(matches!(connection.clear(), Err(Error::NotConnected)));
        connection.disconnect();
    }
}
