#!/bin/bash
# Packages a `flutter build linux --release` bundle into the Linux release artifacts:
#   dist/toxen4-<ver>-linux-x64.tar.gz   the bundle plus the .desktop file and icon
#   dist/deb/toxen4-<ver>-linux-x64.deb  /opt/toxen4, a `toxen4` command, desktop entry, icons
#   dist/rpm/toxen4-<ver>-linux-x64.rpm  the same, for rpm-based distributions
# <ver> is the pubspec version without the build number (4.0.0-alpha.0+1 -> 4.0.0-alpha.0).
#
# Usage: tool/package_linux.sh [bundle dir] [output dir]
#   bundle dir   Default build/linux/x64/release/bundle.
#   output dir   Default dist.
# Needs tar, dpkg-deb and rpmbuild (Debian/Ubuntu: dpkg-dev, rpm. Arch: dpkg, rpm-tools). Nothing is installed.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_DIR="$(realpath "${1:-$ROOT_DIR/build/linux/x64/release/bundle}")"
OUT_DIR="${2:-$ROOT_DIR/dist}"
mkdir -p "$OUT_DIR"
OUT_DIR="$(realpath "$OUT_DIR")"
PACKAGING_DIR="$ROOT_DIR/packaging/linux"
ICON_DIR="$ROOT_DIR/macos/Runner/Assets.xcassets/AppIcon.appiconset"

VERSION="$(sed -nE 's/^version:[[:space:]]*([^+[:space:]]+).*/\1/p' "$ROOT_DIR/pubspec.yaml")"
[[ -n "$VERSION" ]] || { echo "Could not read the version from pubspec.yaml." >&2; exit 1; }
[[ -x "$BUNDLE_DIR/toxen" ]] || { echo "No toxen executable in $BUNDLE_DIR. Run \`flutter build linux --release\` first." >&2; exit 1; }

# deb and rpm sort 1.0.0~alpha.0 before 1.0.0, which is what semver's 1.0.0-alpha.0 means
PKG_VERSION="${VERSION//-/\~}"
NAME="toxen4-$VERSION-linux-x64"
DESCRIPTION="A music player with audio-reactive visualizers, storyboards and audio effects."

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# Files shared by the packages, laid out as they land on disk
STAGE="$WORK_DIR/stage"
install -dm755 "$STAGE/opt/toxen4" "$STAGE/usr/bin" "$STAGE/usr/share/applications" \
  "$STAGE/usr/share/icons/hicolor/256x256/apps" "$STAGE/usr/share/icons/hicolor/512x512/apps" \
  "$STAGE/usr/share/doc/toxen4"
cp -a "$BUNDLE_DIR/." "$STAGE/opt/toxen4/"
ln -s /opt/toxen4/toxen "$STAGE/usr/bin/toxen4"
install -m644 "$PACKAGING_DIR/dev.ionnet.toxen.desktop" "$STAGE/usr/share/applications/dev.ionnet.toxen.desktop"
install -m644 "$ICON_DIR/app_icon_256.png" "$STAGE/usr/share/icons/hicolor/256x256/apps/toxen4.png"
install -m644 "$ICON_DIR/app_icon_512.png" "$STAGE/usr/share/icons/hicolor/512x512/apps/toxen4.png"
install -m644 "$ROOT_DIR/LICENSE" "$STAGE/usr/share/doc/toxen4/copyright"
find "$STAGE" -type d -exec chmod 755 {} +

#region Tarball
TAR_DIR="$WORK_DIR/$NAME"
mkdir -p "$TAR_DIR"
cp -a "$BUNDLE_DIR/." "$TAR_DIR/"
install -m644 "$PACKAGING_DIR/dev.ionnet.toxen.desktop" "$TAR_DIR/dev.ionnet.toxen.desktop"
install -m644 "$ICON_DIR/app_icon_512.png" "$TAR_DIR/toxen4.png"
install -m644 "$ROOT_DIR/LICENSE" "$TAR_DIR/LICENSE"
# Tells the app this folder is its own and may be replaced by a self-update;
# the deb and rpm never carry it
: > "$TAR_DIR/.toxen-tarball"
tar --owner=0 --group=0 --numeric-owner -C "$WORK_DIR" -czf "$OUT_DIR/$NAME.tar.gz" "$NAME"
#endregion

#region deb
DEB_ROOT="$WORK_DIR/deb"
mkdir -p "$DEB_ROOT" "$OUT_DIR/deb"
cp -a "$STAGE/." "$DEB_ROOT/"
install -dm755 "$DEB_ROOT/DEBIAN"
INSTALLED_SIZE="$(du -sk "$STAGE" | cut -f1)"
cat > "$DEB_ROOT/DEBIAN/control" <<CONTROL
Package: toxen4
Version: $PKG_VERSION
Section: sound
Priority: optional
Architecture: amd64
Depends: ffmpeg, libmpv2 | libmpv1, libsecret-1-0, libgtk-3-0
Installed-Size: $INSTALLED_SIZE
Maintainer: Lucasion <ion@ionnet.dev>
Homepage: https://github.com/LucasionGS/Toxen4
Description: $DESCRIPTION
 Toxen plays your music library with audio-reactive visualizers, storyboards,
 subtitles, audio effects and optional cloud sync.
CONTROL
dpkg-deb --root-owner-group --build "$DEB_ROOT" "$OUT_DIR/deb/$NAME.deb" > /dev/null
#endregion

#region rpm
RPM_TOP="$WORK_DIR/rpm"
mkdir -p "$RPM_TOP"/{BUILD,RPMS,SPECS,SOURCES,SRPMS} "$OUT_DIR/rpm"
cat > "$RPM_TOP/SPECS/toxen4.spec" <<SPEC
Name: toxen4
Version: $PKG_VERSION
Release: 1
Summary: $DESCRIPTION
License: MIT
URL: https://github.com/LucasionGS/Toxen4
BuildArch: x86_64
# The bundle carries its own libraries, so no automatic dependency or provides scanning
AutoReqProv: no
Requires: (ffmpeg or ffmpeg-free)
Requires: mpv-libs
Requires: libsecret
Requires: gtk3

%description
Toxen plays your music library with audio-reactive visualizers, storyboards,
subtitles, audio effects and optional cloud sync.

%install
cp -a "$STAGE/." %{buildroot}/

%files
/opt/toxen4
/usr/bin/toxen4
/usr/share/applications/dev.ionnet.toxen.desktop
/usr/share/icons/hicolor/256x256/apps/toxen4.png
/usr/share/icons/hicolor/512x512/apps/toxen4.png
%license /usr/share/doc/toxen4/copyright
SPEC
rpmbuild -bb --quiet --define "_topdir $RPM_TOP" --define "debug_package %{nil}" \
  --define "__os_install_post %{nil}" --define "_build_id_links none" "$RPM_TOP/SPECS/toxen4.spec"
cp "$RPM_TOP"/RPMS/x86_64/toxen4-*.rpm "$OUT_DIR/rpm/$NAME.rpm"
#endregion

echo "Wrote to $OUT_DIR:"
(cd "$OUT_DIR" && ls -1 "$NAME.tar.gz" "deb/$NAME.deb" "rpm/$NAME.rpm")
