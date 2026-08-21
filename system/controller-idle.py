#!/usr/bin/env python3
"""controller-idle.py — T-065: disconnect bluetooth controllers nobody is using.

A DualShock left connected drains its battery for nothing. This drops the link
once BOTH of the user's conditions hold:

  1. no gaming app has a window open, and
  2. the pad itself has seen no input for IDLE_SECONDS.

---- Why this is a daemon reading evdev, and not four lines of QML ----

The obvious tool is the compositor's idle timer (`ext-idle-notify-v1`, which
Quickshell exposes). It is the wrong tool, and quietly so: **libinput does not
handle joysticks**, so a gamepad is not a seat input device and the compositor
never sees it at all. `hyprctl devices` on this box lists the Rii keyboard and
the ACPI buttons and nothing else, connected controller or not. A seat-idle
timer would therefore report "idle" throughout an entire gaming session and
disconnect the pad out from under the player — the exact failure this is
supposed to avoid. The only honest source of "has this pad been touched" is the
pad's own /dev/input/eventN.

---- Why this needs no sudo, though it looks like it should ----

This user is NOT in the `input` group and cannot read /dev/input/event* in
general. But /usr/lib/udev/rules.d/70-uaccess.rules carries

    SUBSYSTEM=="input", ENV{ID_INPUT_JOYSTICK}=="?*", TAG+="uaccess"

so logind puts a POSIX ACL on a JOYSTICK's node for the active session user.
A connected controller is readable; the keyboard next to it is not. This is the
same mechanism Steam relies on to read a gamepad unprivileged. If that ever
stops being true the daemon says so and does nothing, rather than guessing.

---- What it deliberately does not do ----

No EVIOCGRAB. Grabbing an input device takes it away from everything else, which
would mean this battery-saver silently broke every game on the box. Reading a
device does not consume its events for other readers; each open fd gets its own
queue.

Usage: controller-idle.py [--idle-seconds N] [--once] [--verbose]
Started from hyprland/config/autostart.lua alongside nord-monitor.sh.
"""

import argparse
import json
import os
import re
import select
import struct
import subprocess
import sys
import time

# struct input_event on 64-bit Linux: two longs of timeval, then type, code,
# value. Same layout system/testing/vinput.py writes, read back the other way.
EVENT_FORMAT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FORMAT)

# linux/input-event-codes.h
EV_KEY = 0x01          # buttons — always a human
EV_ABS = 0x03          # axes — a human only if it MOVED, see Watcher.drain

# How far an axis must move before it counts as someone touching the pad.
# Measured on a real DualShock resting untouched: sticks dither by exactly 1
# unit on a 0-255 axis, indefinitely. 8 is comfortably above that noise floor
# and far below any deliberate stick movement, which crosses tens of units
# between consecutive reports.
STICK_DEADZONE = 8

# 2 minutes, the user's call on 2026-08-21 after watching it work. It was 22
# minutes originally, which was their first guess before anyone had seen the
# behaviour; once both pads actually dropped on a 120s test window they asked
# for that to be the real number. A pad wakes on its PS button, so the cost of
# being wrong in this direction is one button press.
#
# ⚠ GAMING_CHECK_AFTER below must stay comfortably under this, or the
# gaming-app check never runs before a pad is already eligible to drop.
DEFAULT_IDLE_SECONDS = 2 * 60

# How long we sleep between sweeps when nothing is happening. Well under the
# idle threshold, and select() returns early the instant a pad sends anything,
# so this is a floor on latency to a DISCONNECT decision, not to noticing input.
POLL_SECONDS = 30

# Only ask the compositor what is running once the pads have been quiet for a
# while. hyprctl costs a subprocess (~54ms on this box, see CLAUDE.md) and there
# is no reason to pay it every 30s during active use.
GAMING_CHECK_AFTER = 60

# Mirrors hyprland/config/windowrules.lua's gamingApps / emulatorApps /
# geforceNowApp. Kept as its own copy on purpose — that file is Lua consumed by
# the compositor and cannot be imported — but if you add a gaming app THERE, add
# it here too or its window will not hold the controller open.
GAMING_CLASS_RE = re.compile(
    r"^(steam|steamwebhelper|steam_app.*|gamescope"
    r"|pcsx2-qt.*|dolphin-emu.*"
    r"|[Gg]e[Ff]orce[Nn][Oo][Ww].*)$"
)
GAMING_TITLE_RE = re.compile(r"^GeForce NOW.*$")


# ---- Where this daemon's log actually goes ----
#
# autostart.lua starts it with `hl.exec_cmd`, which gives it NO stdout: fd 1 and
# fd 2 are both /dev/null. So every log line below — including the
# `watching <name> (<MAC>)` line T-065 names as its own verification step — went
# straight into the void, and the ticket's instructions could not be followed at
# all. Found 2026-08-21 by reading /proc/<pid>/fd rather than by looking for the
# log, because there was no log to look for.
#
# So write a file as well as stdout. XDG_RUNTIME_DIR to sit beside quickshell's
# own log and be cleared on logout, with /tmp as the fallback for a hand-run.
# Failing to open it must never take the daemon down — a controller that stops
# being disconnected is a worse outcome than a missing log.
_LOG_PATH = os.path.join(
    os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "controller-idle.log")
try:
    _LOG_FILE = open(_LOG_PATH, "a", buffering=1)
except OSError:
    _LOG_FILE = None


def log(msg):
    line = f"controller-idle: {msg}"
    print(line, flush=True)
    if _LOG_FILE is not None:
        try:
            _LOG_FILE.write(f"{time.strftime('%H:%M:%S')} {line}\n")
        except OSError:
            pass


def read_input_devices():
    """MAC -> (name, [event node paths]) for every JOYSTICK the kernel knows.

    Bluetooth input devices put their MAC in `U: Uniq=`, which is what makes it
    possible to tie an event node back to something `bluetoothctl disconnect`
    will accept. A pad usually exposes several nodes (the pad itself, a motion
    sensor, a touchpad); all of them count as activity, so all are returned.
    """
    try:
        with open("/proc/bus/input/devices", "r") as fh:
            blob = fh.read()
    except OSError as exc:
        log(f"cannot read /proc/bus/input/devices: {exc}")
        return {}

    found = {}
    for block in blob.split("\n\n"):
        if not block.strip():
            continue
        handlers = ""
        uniq = ""
        name = ""
        for line in block.splitlines():
            if line.startswith("N: Name="):
                name = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("U: Uniq="):
                uniq = line.split("=", 1)[1].strip()
            elif line.startswith("H: Handlers="):
                handlers = line.split("=", 1)[1].strip()

        # `js0` in the handler list is the kernel's own verdict that this is a
        # joystick — the same ID_INPUT_JOYSTICK conclusion the udev rule keys
        # off. Matching on the NAME instead would mean maintaining a list of
        # every pad the user might ever buy.
        if not any(h.startswith("js") for h in handlers.split()):
            continue
        if not uniq:
            continue

        mac = uniq.upper()
        nodes = [f"/dev/input/{h}" for h in handlers.split() if h.startswith("event")]
        if not nodes:
            continue
        entry = found.setdefault(mac, (name, []))
        entry[1].extend(nodes)
    return found


def connected_controllers():
    """MACs BlueZ currently reports as connected, upper-cased."""
    try:
        out = subprocess.run(
            ["bluetoothctl", "devices", "Connected"],
            capture_output=True, text=True, timeout=10,
        ).stdout
    except (OSError, subprocess.SubprocessError) as exc:
        log(f"bluetoothctl devices failed: {exc}")
        return set()
    macs = set()
    for line in out.splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[0] == "Device":
            macs.add(parts[1].upper())
    return macs


def gaming_app_open():
    """True if any window matching the gaming rules is mapped.

    Errs toward True: if the compositor cannot be asked, we must not disconnect,
    because "no windows" and "no answer" look identical from here and only one
    of them means the pad is free.
    """
    try:
        out = subprocess.run(
            ["hyprctl", "clients", "-j"],
            capture_output=True, text=True, timeout=10,
        )
        clients = json.loads(out.stdout)
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        log(f"hyprctl clients failed ({exc}) — assuming a game IS open")
        return True

    for c in clients:
        if GAMING_CLASS_RE.match(c.get("class", "") or ""):
            return True
        if GAMING_TITLE_RE.match(c.get("title", "") or ""):
            return True
    return False


def disconnect(mac, name):
    try:
        res = subprocess.run(
            ["bluetoothctl", "disconnect", mac],
            capture_output=True, text=True, timeout=20,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        log(f"disconnect {mac} failed: {exc}")
        return False
    ok = "successful" in (res.stdout + res.stderr).lower()
    log(f"{'disconnected' if ok else 'FAILED to disconnect'} {name} ({mac})")
    return ok


class Watcher:
    """Open fds for one controller's event nodes, plus its last-activity stamp."""

    def __init__(self, mac, name):
        self.mac = mac
        self.name = name
        self.fds = {}
        self.last_active = time.monotonic()
        self.unreadable = False
        # Last seen value per EV_ABS axis code, for the deadzone in drain().
        self.axis = {}

    def open_nodes(self, nodes):
        for path in nodes:
            if path in self.fds:
                continue
            try:
                self.fds[path] = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
            except OSError as exc:
                # Not fatal on its own — a pad exposes several nodes and only
                # some carry the uaccess ACL. Only a pad with NO readable node
                # is a problem, and that is decided in `readable`.
                if not self.unreadable:
                    log(f"{self.name}: cannot open {path} ({exc.strerror})")

    @property
    def readable(self):
        return bool(self.fds)

    def drain(self, ready_fds):
        """Consume pending events; decide whether any of them was a HUMAN.

        ---- Why this is not "any event at all" ----

        It was, and that was wrong on real hardware in a way no virtual pad
        could ever have shown. A DualShock sitting untouched on a table emits
        ~144 events/second: its analogue sticks rest at centre and dither by
        ONE unit on a 0-255 axis. Measured on this box, 6 seconds untouched:

            ABS_X   125<->126   ABS_Y  128<->129 (286)   ABS_RY 125<->126 (195)

        So `last_active` was reset on every sweep and that pad could NEVER idle
        out. It stayed connected indefinitely while the other one — which does
        not jitter — disconnected correctly at 22 minutes. One pad worked, one
        did not, from identical code.

        The virtual gamepad this daemon was originally verified against only
        emits what the test tells it to, so it was silent when idle and every
        acceptance criterion passed. Physical potentiometers are never silent.

        ---- The rule ----

        EV_KEY (a button) is always a human. EV_ABS counts only if the axis
        moved further than STICK_DEADZONE from where it last was. EV_SYN and
        EV_MSC are framing and never count on their own.
        """
        touched = False
        for path, fd in list(self.fds.items()):
            if fd not in ready_fds:
                continue
            try:
                while True:
                    data = os.read(fd, EVENT_SIZE * 64)
                    if not data:
                        break
                    for off in range(0, len(data) - EVENT_SIZE + 1, EVENT_SIZE):
                        _, _, etype, code, value = struct.unpack(
                            EVENT_FORMAT, data[off:off + EVENT_SIZE])
                        if etype == EV_KEY:
                            touched = True
                        elif etype == EV_ABS:
                            prev = self.axis.get(code)
                            # Always store, so a slow drift re-baselines instead
                            # of accumulating into a false trigger.
                            self.axis[code] = value
                            if prev is not None and abs(value - prev) >= STICK_DEADZONE:
                                touched = True
                    if len(data) < EVENT_SIZE * 64:
                        break
            except BlockingIOError:
                pass
            except OSError:
                # The pad went away mid-read. Close this node and let the next
                # sweep rebuild from /proc — do not treat it as activity.
                self.close_node(path)
        if touched:
            self.last_active = time.monotonic()
        return touched

    def close_node(self, path):
        fd = self.fds.pop(path, None)
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass

    def close(self):
        for path in list(self.fds):
            self.close_node(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--idle-seconds", type=int, default=DEFAULT_IDLE_SECONDS,
                    help=f"idle threshold before disconnecting (default {DEFAULT_IDLE_SECONDS})")
    ap.add_argument("--poll-seconds", type=int, default=POLL_SECONDS)
    ap.add_argument("--once", action="store_true",
                    help="run a single sweep and exit — for testing")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    log(f"started — idle threshold {args.idle_seconds}s, sweep {args.poll_seconds}s")

    watchers = {}
    while True:
        connected = connected_controllers()
        devices = read_input_devices()

        # Drop watchers for pads that have gone. Closing their fds here is what
        # stops this leaking a descriptor per connect/disconnect cycle.
        for mac in list(watchers):
            if mac not in connected or mac not in devices:
                watchers[mac].close()
                del watchers[mac]
                if args.verbose:
                    log(f"stopped watching {mac}")

        for mac in connected:
            if mac not in devices:
                continue  # connected but not a joystick — headphones, etc.
            name, nodes = devices[mac]
            w = watchers.get(mac)
            if w is None:
                w = watchers[mac] = Watcher(mac, name or mac)
                log(f"watching {w.name} ({mac})")
            w.open_nodes(nodes)
            if not w.readable and not w.unreadable:
                w.unreadable = True
                log(f"{w.name}: no readable event node — leaving this pad alone. "
                    f"Expected an ACL from 70-uaccess.rules; check `getfacl {nodes[0]}`.")

        # Wait for input on any pad, or for the sweep to time out.
        fd_map = {fd: w for w in watchers.values() for fd in w.fds.values()}
        if fd_map:
            try:
                ready, _, _ = select.select(list(fd_map), [], [], args.poll_seconds)
            except (OSError, ValueError):
                ready = []
            ready_set = set(ready)
            for w in watchers.values():
                if w.drain(ready_set) and args.verbose:
                    log(f"{w.name}: input")
        else:
            time.sleep(args.poll_seconds)

        # Decide. A pad we cannot read is never disconnected — "no input seen"
        # and "cannot see input" are different things and only one is a reason
        # to cut someone off mid-game.
        now = time.monotonic()
        candidates = [w for w in watchers.values()
                      if w.readable and (now - w.last_active) >= args.idle_seconds]

        if candidates or any(
            w.readable and (now - w.last_active) >= GAMING_CHECK_AFTER
            for w in watchers.values()
        ):
            if gaming_app_open():
                # A game is up: the pad is in use even if it is sitting still
                # through a cutscene. Reset every clock so that QUITTING the
                # game starts a fresh full timeout rather than disconnecting
                # the moment the window closes.
                for w in watchers.values():
                    w.last_active = now
                if args.verbose and candidates:
                    log("gaming app open — holding")
            else:
                for w in candidates:
                    if disconnect(w.mac, w.name):
                        w.close()
                        watchers.pop(w.mac, None)

        if args.once:
            return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
