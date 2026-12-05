import "../media_session.dart";

/// The [MediaSession] of the web build, over the browser's
/// `navigator.mediaSession`: metadata and artwork in the browser's media hub
/// and on Android's lock screen, and the media keys. There is no audio focus
/// on web.
///
/// Phase 6 contract. Implemented by the web platform parcel; until then the
/// web build has no media session.
MediaSession createWebMediaSession() => const NoMediaSession();
