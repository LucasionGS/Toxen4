# Releasing Toxen 4

There are two channels:

- **Releases** are tags. Pushing `v<version>` makes CI build every platform and publish a GitHub release with the artifacts and a `SHA256SUMS` file.
- **Alphas** are automatic. Every push to `master` is built and published as a pre-release `v<x.y.z>-alpha.<N>` ([Alpha channel](#alpha-channel)), which installed alpha builds find and install themselves.

Other branches only run the checks and the builds.

| Workflow | Runs on | Does |
|---|---|---|
| `build.yml` | Pushes to branches other than `master`, pull requests, and as a reusable workflow | Checks and builds every platform. Called with `version` and `build-number` inputs, it stamps them in first |
| `publish.yml` | Reusable only | Calls `build.yml` with a version stamped in and the release key required, then publishes `v<version>` at the built commit with the artifacts and `SHA256SUMS`, and deletes old automatic alphas. The publish job is never cancelled by a newer run |
| `release.yml` | `v*` tags | Checks the tag against `pubspec.yaml`, then calls `publish.yml` |
| `alpha.yml` | Pushes to `master` | Works out the next alpha with `tool/ci_version.sh`, then calls `publish.yml` (or only `build.yml` when nothing is published, see Skipping) |

## Cutting a release

1. Set the version everywhere and commit it:

   ```bash
   dart run tool/set_version.dart 4.0.0-alpha.1
   git commit -am "Bumped to 4.0.0-alpha.1"
   ```

   `tool/set_version.dart` updates `pubspec.yaml` (the build number after `+` goes up by one on its own, or pass `4.0.0-alpha.1+7` or `--build-number 7`), `lib/components/about/app_version.dart` (`appVersion`), `packaging/aur/PKGBUILD` (`pkgver`, where `-` becomes `_`) and `ipm-package.yaml` (IPM only takes `x.y.z`, so the prerelease suffix is dropped). `dart run tool/set_version.dart --check` verifies that they agree. CI runs it on every push.

   Pick a version above every alpha already out (see [Alpha channel](#alpha-channel)), such as `4.0.0-beta.1` or `4.0.0`, or installed alphas won't take it.

2. Tag and push:

   ```bash
   git tag v4.0.0-alpha.1
   git push origin master v4.0.0-alpha.1
   ```

3. `.github/workflows/release.yml` checks that the tag equals the `pubspec.yaml` version and calls `publish.yml`, which builds all platforms with the build number stamped in (see [Alpha channel](#alpha-channel)) and runs `gh release create` with generated notes. A version with a `-` suffix is marked as a pre-release. The Android build fails without the signing secrets.

4. Afterwards, update the AUR package (below), and deploy the web build if you want it live (below).

## Artifacts

`<ver>` is the version without the `v` and without the build number.

| File | What it is |
|---|---|
| `toxen4-<ver>-linux-x64.tar.gz` | The Flutter bundle (`toxen`, `lib/`, `data/`) plus `dev.ionnet.toxen.desktop`, `toxen4.png` and `LICENSE`, in a folder of the same name. Runs in place. The AUR package installs this |
| `toxen4-<ver>-linux-x64.deb` | Installs to `/opt/toxen4`, with a `toxen4` command, desktop entry and icons. Depends on `ffmpeg`, `libmpv2 \| libmpv1`, `libsecret-1-0`, `libgtk-3-0` |
| `toxen4-<ver>-linux-x64.rpm` | The same for rpm distributions. Requires `ffmpeg` (or `ffmpeg-free`), `mpv-libs`, `libsecret`, `gtk3` |
| `toxen4-<ver>-windows-x64-setup.exe` | Inno Setup installer (`windows/installer/toxen4.iss`). Unsigned, per-user (`%LOCALAPPDATA%\Programs\Toxen`, no administrator rights), Start menu entry, registers `toxen://`. SmartScreen warns on the first run ("More info", "Run anyway") |
| `toxen4-<ver>-macos.zip` | `Toxen.app`, unsigned. Gatekeeper blocks the first launch: right-click the app, "Open", then confirm. Paused for now: macOS and iOS only build when the Build workflow is run by hand with `apple` ticked, so alphas and releases don't include it |
| `toxen4-<ver>-android.apk` | Release APK, signed with the release key from the secrets below (published builds fail without them). Installed from here, it updates itself |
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

## Alpha channel

Every push to `master` becomes a GitHub **pre-release**: an automatic development build, with no promises of anything working. Its notes say so, name the commit and list the commits since the previous alpha. Nothing is committed for it: CI stamps the version into its own checkout with `tool/set_version.dart` before building.

**Versions.** `tool/ci_version.sh alpha` works out `<base>-alpha.<N>` from `pubspec.yaml`:

| `pubspec.yaml` | Alpha | Why |
|---|---|---|
| `4.0.0-alpha.0` | `4.0.0-alpha.<N>`, with N one above both `0` and the highest `v4.0.0-alpha.*` tag or release (drafts too) | Sorts above the version in the repository, and never reuses a name, whether an earlier alpha was automatic or made by hand |
| `4.0.0` | `4.0.1-alpha.<N>` | `4.0.0` is out, so development continues towards the next patch, and alphas sort above the release |
| `4.0.0-beta.1` | Nothing is published (the build and checks still run, with a notice) | `4.0.0-alpha.N` would sort below the beta, so installed betas would never take it. Release `4.0.0`, or set `pubspec.yaml` to the next version's alpha |

N comes from the tags and the releases rather than the run number, so a hand-made `v4.0.0-alpha.K` tag in between just moves the next alpha to K+1. Releases are read too because `gh release create` makes a draft, uploads the files, publishes it and only then creates the tag, so a draft can exist without a tag. A hand-made release after alphas must use a higher version (`4.0.0-alpha.<highest+1>`, `4.0.0-beta.1`, `4.0.0`), or installed alphas won't see it as newer.

**Build numbers.** Releases and alphas both use the number of commits up to the built commit as the build number (`tool/ci_version.sh build-number`, or `pubspec.yaml`'s own build number when that is higher). It is the Android versionCode, and Android refuses to install an update with a lower one. The commit count only grows along `master`, so every alpha installs over the one before, and a release cut after an alpha installs over it, without anything being committed. Don't rewrite `master`'s history: a shorter history would lower the versionCode.

**Skipping.** Three things build a push as a check without publishing it: a head commit with `[skip alpha]` in its message, a run that isn't `master`'s head any more ("Re-run all jobs" on an older push would otherwise publish old code as the newest alpha, with a lower Android versionCode), and a `pubspec.yaml` at a beta or release candidate.

**Cancelling.** A newer push cancels an older run's build, so a burst of pushes publishes only the last one. The publish job is never cancelled: it runs in its own group (`publish-<workflow>`) with `cancel-in-progress: false`, so a run is never cut off halfway through `gh release create`. A publish that is still waiting is replaced by a newer one. If a publish dies anyway and leaves a draft, the next publish of that version deletes the draft (by id, only with the marker) and the next alpha number skips it.

**Tidying.** After publishing, `publish.yml` deletes automatic alphas beyond the newest 10, with their tags, and any leftover drafts of automatic alphas. Releases are deleted by id (`DELETE /releases/<id>`, then the tag ref). It only deletes pre-releases with a `v<x.y.z>-alpha.<N>` tag whose notes start with the `<!-- toxen-alpha-channel -->` marker that `tool/ci_version.sh` writes, so releases and hand-made alphas are never touched. The alpha tags are created by `gh release create` with `GITHUB_TOKEN`, which doesn't start other workflows, so `release.yml` doesn't run for them.

**What installed apps do.** A build whose version has a prerelease part also considers pre-releases, so alpha builds move to the newest alpha (and on to releases); release builds never see alphas.

| Platform | `autoUpdate` default | What happens |
|---|---|---|
| Windows | On | Downloads the installer, checks it against `SHA256SUMS`, installs silently and restarts |
| macOS | On | Downloads the zip, checks it, swaps `Toxen.app` and restarts |
| Linux tarball | Off | Downloads the tarball, checks it, swaps the folder and restarts. Packages (`.deb`, `.rpm`, AUR) only get the "Update available" notice |
| Android | On | Downloads the APK in the background when not on mobile data, checks it, then an "Update ready" toast offers **Install**. Android always asks to confirm; the first time it also asks to allow "Install unknown apps" for Toxen, and the install continues once that's allowed (if Android restarts the app instead, the next check offers the APK still in the cache again once its checksum matches). A newer download closes the older toast. On mobile data, or with the setting off, only the notice with a link to the release |

Android is on by default because nothing installs without the user's tap and Android's own prompt, so "on" only saves the manual download. The Android update only installs over an APK signed with the same key, which is why published builds must have the signing secrets.

## Updating the AUR package

After the release exists:

```bash
cd packaging/aur
updpkgsums                              # fills in the tarball checksum (pacman-contrib)
makepkg --printsrcinfo > .SRCINFO
```

Then copy `PKGBUILD` and `.SRCINFO` into a clone of `ssh://aur@aur.archlinux.org/toxen4-bin.git`, commit and push. The checksum is `SKIP` in the repository until then, because the tarball doesn't exist before the release.

## Secrets

Add these under the repository's Settings, Secrets and variables, Actions. None are needed for the GitHub release itself: the publish job uses the built-in `GITHUB_TOKEN` with `contents: write`.

| Secret | Used by | Needed for |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | `build.yml` | The release keystore, base64-encoded on one line |
| `ANDROID_KEYSTORE_PASSWORD` | `build.yml` | The keystore's password |
| `ANDROID_KEY_ALIAS` | `build.yml` | The key's alias in the keystore (`toxen` below) |
| `ANDROID_KEY_PASSWORD` | `build.yml` | The key's password (the same as the keystore's, from the command below) |
| `WEB_DEPLOY_TARGET` | `deploy-web.yml` | An rsync destination, e.g. `user@host:/path/to/site/`. **Placeholder: the host isn't decided or stored in the repository** |
| `WEB_DEPLOY_SSH_KEY` | `deploy-web.yml` | The private key of a deploy-only SSH user on that host |
| `WEB_DEPLOY_KNOWN_HOSTS` | `deploy-web.yml` | The host's line from `ssh-keyscan`, so the connection is pinned |

The four Android secrets are **required** for every published build (`publish.yml`, so releases and alphas): without them the Android job stops with "Android signing secrets missing" and names the empty ones, and a keystore that doesn't open with the password and alias stops it too. Branch builds and pull requests still fall back to the debug key, and so does a local `flutter build apk --release` without the environment variables.

Make the keystore once, on any machine with a JDK:

```bash
keytool -genkeypair -v -keystore toxen-release.jks -storetype PKCS12 \
  -keyalg RSA -keysize 4096 -validity 10000 -alias toxen
# Asks for a password (PKCS12 uses it for the key as well) and a name for the certificate
base64 -w0 toxen-release.jks > toxen-release.jks.b64   # macOS: base64 -i toxen-release.jks -o toxen-release.jks.b64
```

Then set `ANDROID_KEYSTORE_BASE64` to the content of `toxen-release.jks.b64`, `ANDROID_KEY_ALIAS` to `toxen`, and both `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_PASSWORD` to the password, for example with `gh secret set ANDROID_KEYSTORE_BASE64 < toxen-release.jks.b64`.

**Keep the keystore and its password somewhere safe, outside the repository.** Android only installs an update signed with the key the installed app has: a lost key means every phone has to uninstall Toxen (losing its app data) to move to a new one. An APK installed earlier with the debug key has to be uninstalled once for the same reason.

## Web deploy

`deploy-web.yml` is a manual workflow (Actions, "Deploy web", Run workflow). It downloads `toxen4-<ver>-web.zip` of the chosen release (the latest by default), unpacks it and rsyncs it to `WEB_DEPLOY_TARGET` with `--delete`. It fails with a message naming the secret if any of the three is missing. It uses the `web-production` environment, which you can set up with required reviewers for a confirmation click.

The host has to send the headers from `web/_headers` (docs/web.md has the nginx, Caddy and Apache versions). Cloudflare Pages and Netlify read `_headers` themselves, but they publish from git or their own CLI, so rsync fits a plain server only. Pointing the workflow at a different host type means replacing the `Upload` step.

Toxen3's web build is deployed by `deploy.sh` on its own server (Docker Compose, run by hand). There is no CI deploy to copy from.

## Not tested from this repository

The Windows installer script, the macOS zip, the APK signing and the Windows, macOS and Android CI steps have only run on CI. Run a tag on a pre-release first and install each artifact on a real machine. The alpha workflow, the alpha tidying and the Android self-update (download, "Install unknown apps", the system installer) can only be checked on GitHub and a real phone.
