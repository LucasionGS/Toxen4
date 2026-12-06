"""Starts one app, watches it from outside and samples its process tree.

Usage: apphost.py --out EVENTS.jsonl [--log APP.log] [--main-width 1000] -- COMMAND [ARGS...]

The app runs in its own session (setsid), so "the process tree" is every process
whose session id is the app's. DISPLAY and the rest of the environment are
inherited, so the caller sets the scratch home and the X display.

Events are written as JSON lines to stdout and to --out:
  spawn              epoch ms just before the process starts
  windowMapped       first top-level window viewable (any size)
  mainWindowMapped   first top-level window at least --main-width wide viewable
  firstFrame         the main window's pixels are no longer a single colour
  sample             CPU % of one core, RSS/PSS MB, processes, threads
  closed             WM_DELETE_WINDOW sent -> no process left in the session
  exited             the app ended without being asked

Commands on stdin, one per line:
  sample LABEL SECONDS   sample the process tree for SECONDS
  close                  send WM_DELETE_WINDOW and time the exit
  kill                   SIGKILL the session
The app can ask for a sample itself by printing "PERF_SAMPLE LABEL SECONDS".
"""
import argparse
import json
import os
import signal
import subprocess
import sys
import threading
import time

from Xlib import X, display, protocol

CLOCK_TICKS = os.sysconf("SC_CLK_TCK")
PAGE_KB = os.sysconf("SC_PAGE_SIZE") // 1024
POLL_SECONDS = 0.004
AUDIO_RATE = 48000
AUDIO_THRESHOLD = 64
AUDIO_GAP_SECONDS = 0.25
CLOSE_TIMEOUT_SECONDS = 20.0

_lock = threading.Lock()
_out = None
_recorders = []


def emit(event, **fields):
    record = {"event": event, "t": time.time() * 1000, **fields}
    line = json.dumps(record)
    with _lock:
        sys.stdout.write(line + "\n")
        sys.stdout.flush()
        _out.write(line + "\n")
        _out.flush()


#region Process tree

def session_pids(sid):
    pids = []
    for name in os.listdir("/proc"):
        if not name.isdigit():
            continue
        try:
            with open(f"/proc/{name}/stat") as file:
                stat = file.read()
        except OSError:
            continue
        # Example: 1234 (toxen) S 1 1234 1234 0 -1 ... ; comm may hold spaces, so split after the last ")"
        fields = stat[stat.rfind(")") + 2:].split()
        if int(fields[3]) == sid and fields[0] not in ("Z", "X"):
            pids.append(int(name))
    return pids


def cpu_ticks(pid):
    try:
        with open(f"/proc/{pid}/stat") as file:
            stat = file.read()
    except OSError:
        return None
    fields = stat[stat.rfind(")") + 2:].split()
    return int(fields[11]) + int(fields[12])  # utime + stime


def memory_kb(pid):
    rss = pss = 0
    try:
        with open(f"/proc/{pid}/smaps_rollup") as file:
            for line in file:
                if line.startswith("Rss:"):
                    rss = int(line.split()[1])
                elif line.startswith("Pss:"):
                    pss = int(line.split()[1])
    except OSError:
        pass
    return rss, pss


def thread_count(pid):
    try:
        with open(f"/proc/{pid}/status") as file:
            for line in file:
                if line.startswith("Threads:"):
                    return int(line.split()[1])
    except OSError:
        pass
    return 0


def open_devices(pids):
    """Sound and GPU device files the process tree has open, to check where audio and rendering go."""
    devices = set()
    for pid in pids:
        try:
            for fd in os.listdir(f"/proc/{pid}/fd"):
                try:
                    target = os.readlink(f"/proc/{pid}/fd/{fd}")
                except OSError:
                    continue
                if target.startswith(("/dev/snd/pcm", "/dev/dri/", "/dev/nvidia")):
                    devices.add(target)
        except OSError:
            continue
    return sorted(devices)


def sample(sid, label, seconds):
    before = {pid: cpu_ticks(pid) for pid in session_pids(sid)}
    start = time.monotonic()
    time.sleep(seconds)
    elapsed = time.monotonic() - start
    pids = session_pids(sid)
    ticks = 0
    for pid in pids:
        now = cpu_ticks(pid)
        if now is None:
            continue
        ticks += now - (before.get(pid) or 0)
    rss = pss = threads = 0
    for pid in pids:
        r, p = memory_kb(pid)
        rss += r
        pss += p
        threads += thread_count(pid)
    emit(
        "sample",
        label=label,
        seconds=round(elapsed, 3),
        cpuPercent=round(ticks / CLOCK_TICKS / elapsed * 100, 2),
        rssMB=round(rss / 1024, 1),
        pssMB=round(pss / 1024, 1),
        processes=len(pids),
        threads=threads,
        devices=open_devices(pids),
    )

#endregion

#region Audio

def watch_audio(device):
    """Reads the capture side of the loopback cable the silent ALSA device plays into and emits `audioOnset` when
    sound starts after at least AUDIO_GAP_SECONDS of silence."""
    recorder = subprocess.Popen(
        ["arecord", "-q", "-D", device, "-f", "S16_LE", "-r", str(AUDIO_RATE), "-c", "2", "-t", "raw",
         # Small periods, or the default 125 ms period delays and quantizes the onsets
         "--period-time=5000", "--buffer-time=40000"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    )
    _recorders.append(recorder)
    block = AUDIO_RATE * 4 // 100  # 10 ms of stereo S16
    silent_since = time.monotonic()
    playing = False
    try:
        while True:
            data = recorder.stdout.read(block)
            if not data:
                break
            loud = data.count(0) < len(data) - 8 and max(abs(v) for v in memoryview(data).cast("h")) > AUDIO_THRESHOLD
            now = time.monotonic()
            if loud:
                if not playing and now - silent_since >= AUDIO_GAP_SECONDS:
                    emit("audioOnset")
                playing = True
            else:
                if playing:
                    silent_since = now
                playing = False
    finally:
        recorder.kill()

#endregion

#region X11

def top_windows(d):
    """Viewable top-level windows as (window, x, y, width, height)."""
    windows = []
    for child in d.screen().root.query_tree().children:
        try:
            attributes = child.get_attributes()
            geometry = child.get_geometry()
        except Exception:
            continue
        if attributes.map_state == X.IsViewable and not attributes.override_redirect:
            windows.append((child, geometry.x, geometry.y, geometry.width, geometry.height))
    return windows


def is_single_colour(d, window, x, y, width, height):
    """Reads the window's pixels and checks for one colour. Reads the window itself first (rootless Xwayland has no
    root contents), else its area of the root window clipped to the screen (any depth, Xvfb)."""
    try:
        data = window.get_image(0, 0, width, height, X.ZPixmap, 0xFFFFFFFF).data
        return data == data[:4] * (len(data) // 4)
    except Exception:
        pass
    screen = d.screen()
    left, top = max(x, 0), max(y, 0)
    right, bottom = min(x + width, screen.width_in_pixels), min(y + height, screen.height_in_pixels)
    data = screen.root.get_image(left, top, right - left, bottom - top, X.ZPixmap, 0xFFFFFFFF).data
    return data == data[:4] * (len(data) // 4)


def watch_window(main_width, deadline):
    d = display.Display()
    mapped = main_mapped = False
    while time.monotonic() < deadline:
        try:
            windows = top_windows(d)
        except Exception:
            windows = []
        if windows and not mapped:
            mapped = True
            emit("windowMapped", width=windows[0][3], height=windows[0][4])
        main = next((w for w in windows if w[3] >= main_width), None)
        if main and not main_mapped:
            main_mapped = True
            emit("mainWindowMapped", width=main[3], height=main[4])
        if main:
            try:
                if not is_single_colour(d, *main):
                    emit("firstFrame")
                    return
            except Exception:
                pass
        time.sleep(POLL_SECONDS)
    emit("watchTimeout", mapped=mapped, mainMapped=main_mapped)


def send_delete_window():
    d = display.Display()
    delete = d.intern_atom("WM_DELETE_WINDOW")
    protocols = d.intern_atom("WM_PROTOCOLS")
    sent = 0

    def walk(window):
        nonlocal sent
        try:
            wm_protocols = window.get_wm_protocols() or []
        except Exception:
            wm_protocols = []
        if delete in wm_protocols:
            window.send_event(protocol.event.ClientMessage(
                window=window,
                client_type=protocols,
                data=(32, [delete, X.CurrentTime, 0, 0, 0]),
            ))
            sent += 1
        try:
            for child in window.query_tree().children:
                walk(child)
        except Exception:
            pass

    walk(d.screen().root)
    d.flush()
    d.close()
    return sent

#endregion


def main():
    global _out
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    parser.add_argument("--log", default=os.devnull)
    parser.add_argument("--main-width", type=int, default=1000)
    parser.add_argument("--watch-seconds", type=float, default=90)
    parser.add_argument("--audio-device", help="Capture side of the silent loopback, e.g. hw:Loopback,1,7.")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("Pass the app command after --.")
    _out = open(args.out, "a")
    log = open(args.log, "ab")

    if args.audio_device:
        threading.Thread(target=watch_audio, args=(args.audio_device,), daemon=True).start()
        time.sleep(0.3)  # The capture side is open and settled before the app starts
    emit("spawn")
    app = subprocess.Popen(command, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=log)
    sid = app.pid
    closing = threading.Event()
    close_done = threading.Event()
    watcher = threading.Thread(target=watch_window, args=(args.main_width, time.monotonic() + args.watch_seconds), daemon=True)
    watcher.start()

    def read_app_output():
        for raw in app.stdout:
            log.write(raw)
            log.flush()
            line = raw.decode(errors="replace").strip()
            if line.startswith("PERF_SAMPLE "):
                _, label, seconds = line.split()
                threading.Thread(target=sample, args=(sid, label, float(seconds)), daemon=True).start()
            elif line.startswith("PERF_EVENT "):
                emit("app", data=json.loads(line[len("PERF_EVENT "):]))

    threading.Thread(target=read_app_output, daemon=True).start()

    def read_commands():
        for line in sys.stdin:
            parts = line.split()
            if not parts:
                continue
            if parts[0] == "sample" and len(parts) == 3:
                threading.Thread(target=sample, args=(sid, parts[1], float(parts[2])), daemon=True).start()
            elif parts[0] == "close":
                closing.set()
                start = time.monotonic()
                sent = send_delete_window()
                remaining = session_pids(sid)
                while remaining and time.monotonic() - start < CLOSE_TIMEOUT_SECONDS:
                    app.poll()
                    time.sleep(POLL_SECONDS / 2)
                    remaining = session_pids(sid)
                elapsed = (time.monotonic() - start) * 1000
                # Decided on the same listing that ended the wait: a second listing can catch a process mid-exit
                if remaining:
                    os.killpg(sid, signal.SIGKILL)
                    emit("closeTimeout", windows=sent, ms=round(elapsed, 1))
                else:
                    # A process seen again shortly after means the listing missed it: report it with the close
                    time.sleep(0.3)
                    emit("closed", windows=sent, ms=round(elapsed, 1), leftover=len(session_pids(sid)))
                close_done.set()
            elif parts[0] == "kill":
                closing.set()
                try:
                    os.killpg(sid, signal.SIGKILL)
                except ProcessLookupError:
                    pass

    threading.Thread(target=read_commands, daemon=True).start()

    code = app.wait()
    if closing.is_set():
        close_done.wait(CLOSE_TIMEOUT_SECONDS + 5)
    else:
        emit("exited", code=code)
    for pid in session_pids(sid):
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    # The next run's recorder needs the capture device
    for recorder in _recorders:
        recorder.kill()
        recorder.wait()
    sys.stdout.flush()


if __name__ == "__main__":
    main()
