#!/usr/bin/env bash
# Phase 8 Linux check for single instance and toxen:// links (DSK-04, DL-02,
# DL-03, DL-05): starts the real app with a toxen://open link, launches it a
# second time with a premium link and a file, and checks that the second
# process exits at once while the first one handles its arguments.
#
# Runs silently (snd-aloop, Xvfb, scratch home) inside a private D-Bus
# session, so the GApplication uniqueness never reaches the desktop's session
# bus or a Toxen that is already open. Builds the debug app unless --no-build.
#
# Usage: tool/single_instance_check/run.sh [--no-build]
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(lsmod)" != *$'\n'snd_aloop* ]]; then
  echo "snd-aloop isn't loaded, so the check would be audible. Load it with: sudo modprobe snd-aloop" >&2
  exit 1
fi
for tool in dbus-run-session xvfb-run; do
  if ! command -v "$tool" > /dev/null; then
    echo "$tool is needed for this check." >&2
    exit 1
  fi
done

if [[ "${1:-}" != "--no-build" ]]; then
  flutter build linux --debug 2>&1 | tail -n 3
fi

mkdir -p build/single_instance_check
# The private bus has no service directories, so nothing on it can start the
# desktop's own D-Bus services
cat > build/single_instance_check/bus.conf << 'EOF_CONF'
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
exec dbus-run-session --config-file=build/single_instance_check/bus.conf -- \
  xvfb-run -a -s "-screen 0 1280x800x24" \
  bash tool/single_instance_check/in_session.sh
