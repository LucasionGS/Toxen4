# Releasing Toxen 4

A release is a tag. Pushing `v<version>` makes CI build every platform and publish a GitHub release with the artifacts and a `SHA256SUMS` file. Nothing is published from a branch push; those only run the checks and the builds.

## Cutting a release

1. Set the version everywhere and commit it:

   ```bash
   dart run tool/set_version.dart 4.0.0-alpha.1
   git commit -am "Bumped to 4.0.0-alpha.1"
   ```

   `tool/set_version.dart` updates `pubspec.yaml` (the build number after `+` goes up by one on its own, or pass `4.0.0-alpha.1+7`), `packaging/aur/PKGBUILD` (`pkgver`, where `-` becomes `_`) and `ipm-package.yaml` (IPM only takes `x.y.z`, so the prerelease suffix is dropped). `dart run tool/set_version.dart --check` verifies that they agree. CI runs it on every push.

2. Tag and push:

   ```bash
   git tag v4.0.0-alpha.1
   git push origin master v4.0.0-alpha.1
   ```

3. `.github/workflows/release.yml` checks that the tag equals the `pubspec.yaml` version, calls `build.yml` for all platforms, then runs `gh release create` with generated notes. A version with a `-` suffix is marked as a pre-release.

4. Afterwards, update the AUR package (below), and deploy the web build if you want it live (below).

## Artifacts

`<ver>` is the version without the `v` and without the build number.

| File | What it is |
|---|---|
| `toxen4-<ver>-linux-x64.tar.gz` | The Flutter bundle (`toxen`, `lib/`, `data/`) plus `dev.ionnet.toxen.desktop`, `toxen4.png` and `LICENSE`, in a folder of the same name. Runs in place. The AUR package installs this |
| `toxen4-<ver>-linux-x64.deb` | Installs to `/opt/toxen4`, with a `toxen4` command, desktop entry and icons. Depends on `ffmpeg`, `libmpv2 \| libmpv1`, `libsecret-1-0`, `libgtk-3-0` |
| `toxen4-<ver>-linux-x64.rpm` | The same for rpm distributions. Requires `ffmpeg` (or `ffmpeg-free`), `mpv-libs`, `libsecret`, `gtk3` |
| `toxen4-<ver>-windows-x64-setup.exe` | Inno Setup installer (`windows/installer/toxen4.iss`). Unsigned, per-user (`%LOCALAPPDATA%\Programs\Toxen`, no administrator rights), Start menu entry, registers `toxen://`. SmartScreen warns on the first run ("More info", "Run anyway") |
| `toxen4-<ver>-macos.zip` | `Toxen.app`, unsigned. Gatekeeper blocks the first launch: right-click the app, "Open", then confirm |
| `toxen4-<ver>-android.apk` | Release APK. Signed with the debug key unless the keystore secrets below are set |
| `toxen4-<ver>-web.zip` | `build/web` with `_headers`. Needs the COOP/COEP headers (docs/web.md) |
| `SHA256SUMS` | SHA-256 of every file above, in `sha256sum` format. The in-app updater checks downloads against it |

The Linux packages are made by `tool/package_linux.sh` (plain `dpkg-deb` and `rpmbuild`), which also works locally after `flutter build linux --release`. It writes to `dist/` (ignored by git).

iOS is built in CI as a check (`flutter build ios --no-codesign`) but isn't published, because an iOS app can't be distributed unsigned.

## Install

**Arch Linux** (AUR, binary package):

```bash
yay -S toxen4-bin
```

Or from a clone of this repository: `makepkg -si` in `packaging/aur` downloads the release tarball. It depends on `ffmpeg`, `mpv`, `libsecret` and `gtk3`.

**Debian and Ubuntu:**

```bash
sudo apt install ./toxen4-4.0.0-alpha.1-linux-x64.deb
```

**Fedora and other rpm distributions:**

```bash
sudo dnf install ./toxen4-4.0.0-alpha.1-linux-x64.rpm
```

**IPM:** `ipm install toxen4`. The package points at the `.deb` that `tool/package_linux.sh` writes to `dist/deb/`.

**Any Linux:** unpack the tarball and run `./toxen`. Copy `dev.ionnet.toxen.desktop` to `~/.local/share/applications/` and `toxen4.png` to `~/.local/share/icons/hicolor/512x512/apps/` for a menu entry, and install `ffmpeg`, `mpv` (for `libmpv`), `libsecret` and `gtk3`.

## Updating the AUR package

After the release exists:

```bash
cd packaging/aur
updpkgsums                              # fills in the tarball checksum (pacman-contrib)
makepkg --printsrcinfo > .SRCINFO
```

Then copy `PKGBUILD` and `.SRCINFO` into a clone of `ssh://aur@aur.archlinux.org/toxen4-bin.git`, commit and push. The checksum is `SKIP` in the repository until then, because the tarball doesn't exist before the release.

## Secrets

Add these under the repository's Settings, Secrets and variables, Actions. None are needed for the GitHub release itself: it uses the built-in `GITHUB_TOKEN`.

| Secret | Used by | Needed for |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | `build.yml` | Release-signed APK: `base64 -w0 release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | `build.yml` | The same |
| `ANDROID_KEY_ALIAS` | `build.yml` | The same |
| `ANDROID_KEY_PASSWORD` | `build.yml` | The same |
| `WEB_DEPLOY_TARGET` | `deploy-web.yml` | An rsync destination, e.g. `user@host:/path/to/site/`. **Placeholder: the host isn't decided or stored in the repository** |
| `WEB_DEPLOY_SSH_KEY` | `deploy-web.yml` | The private key of a deploy-only SSH user on that host |
| `WEB_DEPLOY_KNOWN_HOSTS` | `deploy-web.yml` | The host's line from `ssh-keyscan`, so the connection is pinned |

Without the Android secrets the APK is signed with the debug key and installs fine, but can't update an APK signed with another key. Keep the keystore: Android refuses updates signed with a different one.

## Web deploy

`deploy-web.yml` is a manual workflow (Actions, "Deploy web", Run workflow). It downloads `toxen4-<ver>-web.zip` of the chosen release (the latest by default), unpacks it and rsyncs it to `WEB_DEPLOY_TARGET` with `--delete`. It fails with a message naming the secret if any of the three is missing. It uses the `web-production` environment, which you can set up with required reviewers for a confirmation click.

The host has to send the headers from `web/_headers` (docs/web.md has the nginx, Caddy and Apache versions). Cloudflare Pages and Netlify read `_headers` themselves, but they publish from git or their own CLI, so rsync fits a plain server only. Pointing the workflow at a different host type means replacing the `Upload` step.

Toxen3's web build is deployed by `deploy.sh` on its own server (Docker Compose, run by hand). There is no CI deploy to copy from.

## Not tested from this repository

The Windows installer script, the macOS zip, the APK signing and the Windows, macOS and Android CI steps have only run on CI. Run a tag on a pre-release first and install each artifact on a real machine.
