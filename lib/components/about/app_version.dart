/// The version of this build, as in `pubspec.yaml` without the build number.
/// `test/components/about/app_version_test.dart` fails when they differ, or
/// when `changenotes.md` has no section for it.
const appVersion = "4.0.0-alpha.0";

/// Where Toxen4's source lives.
const sourceUrl = "https://github.com/LucasionGS/Toxen4";

/// The direct dependencies shown on the About section's Dependencies tab, by
/// package name. `test/components/about/app_version_test.dart` checks them
/// against `pubspec.yaml`.
const appDependencies = <String, String>{
  "material_ui": "^1.12.0",
  "flutter_soloud": "^5.5.0",
  "flutter_rust_bridge": "2.13.0",
  "file_picker": "^13.4.1",
  "path": "^1.9.0",
  "path_provider": "^2.1.6",
  "web": "^1.1.1",
  "window_manager": "^0.7.2",
  "flutter_svg": "^2.5.1",
  "yaml": "^3.1.4",
  "audio_service": "^0.18.19",
  "audio_session": "^0.2.4",
  "audio_service_mpris": "1.0.0-beta.4",
  "audio_service_win": "^0.1.0",
  "http": "^1.6.0",
  "crypto": "^3.0.8",
  "uuid": "^4.5.0",
  "flutter_secure_storage": "11.2.0",
  "socket_io_client": "^3.1.6",
  "url_launcher": "^6.3.3",
  "archive": "^4.7.1",
  "desktop_drop": "^0.8.0",
  "media_kit": "^1.2.6",
  "media_kit_video": "^2.0.1",
  "media_kit_libs_video": "^1.0.7",
  "tray_manager": "^0.9.2",
};

/// The direct development dependencies, as [appDependencies].
const appDevDependencies = <String, String>{"flutter_lints": "^6.0.0"};
