#!/usr/bin/env bash
# Phase 5 Linux exit check: builds tool/mpris_check as the Linux app, runs it
# silently (snd-aloop, Xvfb, scratch home) inside a private D-Bus session, and
# drives it with playerctl in that same session. Nothing reaches the desktop's
# session bus or speakers. Overwrites the app bundle in build/linux.
#
# Usage: tool/mpris_check/run.sh [--no-build]
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(lsmod)" != *$'\n'snd_aloop* ]]; then
  echo "snd-aloop isn't loaded, so the check would be audible. Load it with: sudo modprobe snd-aloop" >&2
  exit 1
fi
for tool in playerctl dbus-run-session xvfb-run ffmpeg; do
  if ! command -v "$tool" > /dev/null; then
    echo "$tool is needed for this check." >&2
    exit 1
  fi
done

if [[ "${1:-}" != "--no-build" ]]; then
  flutter build linux -t tool/mpris_check/mpris_check.dart 2>&1 | tail -n 3
fi

mkdir -p build/mpris_check
# The private bus has no service directories, so nothing on it can start the
# desktop's own D-Bus services (xdg-desktop-portal and its backends)
cat > build/mpris_check/bus.conf << 'EOF_CONF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>session</type>
  <listen>unix:tmpdir=/tmp</listen>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF_CONF
exec dbus-run-session --config-file=build/mpris_check/bus.conf -- \
  bash tool/mpris_check/in_session.sh
