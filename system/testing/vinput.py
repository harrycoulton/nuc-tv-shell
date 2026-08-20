#!/usr/bin/env python3
"""Virtual mouse and keyboard over /dev/uinput, for verifying the shell.

WHY THIS EXISTS
---------------
`quickshell ipc call nav key <x>` bypasses the Wayland input path entirely. It
drives the state machine directly, so it passes even when the physical remote
does nothing at all — that exact false positive cost a round trip on
2026-08-15 and is why CLAUDE.md says only RII-KEY-DETECTED proves the remote
reaches the shell.

Events from here go through libinput -> Hyprland -> whichever surface actually
holds the grab, exactly like the Rii i8's. That makes them real evidence.
Written during T-053, where it proved three separate bugs that all looked like
one: an input region that was never cleared, a restore that refused itself, and
an exclusive keyboard grab quietly capturing the pointer.

The user has rw on /dev/uinput via ACL, so this needs NO sudo. Check with
`getfacl /dev/uinput` if it ever stops working.

USAGE
-----
    ./vinput.py move <x> <y>          move the pointer to absolute coords
    ./vinput.py click <x> <y>         move there, then left-click
    ./vinput.py key <name> [name...]  tap keys in order
    ./vinput.py keys                  list the key names it knows

Coordinates are screen pixels. Find targets with `grim` and crop the region:
    grim -c -o DP-1 shot.png     # -c includes the cursor, which is how you
                                 # confirm where it actually landed

TWO TRAPS THIS FILE ALREADY HANDLES
-----------------------------------
1. Pointer ACCELERATION. libinput does not move N pixels for a delta of N, and
   the factor grows with the delta, so open-loop positioning lands in a corner.
   `goto` closes the loop against `hyprctl cursorpos` and creeps the last few
   pixels one unit at a time.
2. Device ENUMERATION takes ~2s here. Events sent before Hyprland has picked
   the device up are silently dropped — a 1s settle raced it and looked exactly
   like "the key did not arrive".

AND ONE TRAP IT CANNOT
----------------------
The qslog DEDUPES identical lines. Counting RII-KEY-DETECTED is NOT a reliable
"did this key arrive" test for repeated presses of the same key — five Lefts
log once. Assert on the EFFECT (workspace changed, window moved), not the
count.
"""
import fcntl, struct, subprocess, sys, time

UI_SET_EVBIT, UI_SET_KEYBIT, UI_SET_RELBIT = 0x40045564, 0x40045565, 0x40045566
UI_DEV_SETUP, UI_DEV_CREATE, UI_DEV_DESTROY = 0x405C5503, 0x5501, 0x5502
EV_SYN, EV_KEY, EV_REL = 0, 1, 2
REL_X, REL_Y, BTN_LEFT, SYN_REPORT = 0, 1, 0x110, 0

KEYS = {'esc': 1, 'enter': 28, 'space': 57, 'home': 102, 'up': 103,
        'left': 105, 'right': 106, 'down': 108, 'tab': 15, 'backspace': 14}

SETTLE = 2.5   # see trap 2 in the docstring


class VDevice:
    """Base: opens uinput, waits for enumeration, cleans up on exit."""

    def __init__(self, name, evbits, keybits=(), relbits=()):
        self.fd = open('/dev/uinput', 'wb', buffering=0)
        for ev in evbits:
            fcntl.ioctl(self.fd, UI_SET_EVBIT, ev)
        for code in keybits:
            fcntl.ioctl(self.fd, UI_SET_KEYBIT, code)
        for code in relbits:
            fcntl.ioctl(self.fd, UI_SET_RELBIT, code)
        fcntl.ioctl(self.fd, UI_DEV_SETUP,
                    struct.pack('HHHH80sI', 0x03, 0x1234, 0x5678, 1,
                                name.encode(), 0))
        fcntl.ioctl(self.fd, UI_DEV_CREATE)
        time.sleep(SETTLE)

    def emit(self, typ, code, val):
        self.fd.write(struct.pack('llHHi', 0, 0, typ, code, val))

    def syn(self):
        self.emit(EV_SYN, SYN_REPORT, 0)

    def close(self):
        fcntl.ioctl(self.fd, UI_DEV_DESTROY)
        self.fd.close()


class VMouse(VDevice):
    def __init__(self):
        super().__init__('nuc-test-mouse', (EV_KEY, EV_REL, EV_SYN),
                         (BTN_LEFT,), (REL_X, REL_Y))

    def move_rel(self, dx, dy, step=40):
        while dx or dy:
            sx = max(-step, min(step, dx))
            sy = max(-step, min(step, dy))
            if sx: self.emit(EV_REL, REL_X, sx)
            if sy: self.emit(EV_REL, REL_Y, sy)
            self.syn()
            dx -= sx; dy -= sy
            time.sleep(0.002)

    def pos(self):
        out = subprocess.run(['hyprctl', 'cursorpos'],
                             capture_output=True, text=True).stdout
        x, y = out.strip().split(',')
        return int(x), int(y)

    def goto(self, tx, ty, tol=2, tries=60):
        for _ in range(tries):
            x, y = self.pos()
            dx, dy = tx - x, ty - y
            if abs(dx) <= tol and abs(dy) <= tol:
                return True

            def stepfor(d):
                if d == 0:
                    return 0
                a = abs(d)
                s = 1 if a <= 12 else max(1, a // 3)
                return s if d > 0 else -s

            sx, sy = stepfor(dx), stepfor(dy)
            self.move_rel(sx, sy, step=max(1, max(abs(sx), abs(sy))))
            time.sleep(0.012)
        return False

    def click(self):
        self.emit(EV_KEY, BTN_LEFT, 1); self.syn()
        time.sleep(0.06)
        self.emit(EV_KEY, BTN_LEFT, 0); self.syn()
        time.sleep(0.2)


class VKbd(VDevice):
    def __init__(self):
        super().__init__('nuc-test-keyboard', (EV_KEY, EV_SYN), KEYS.values())

    def tap(self, name):
        code = KEYS[name]
        self.emit(EV_KEY, code, 1); self.syn()
        time.sleep(0.05)
        self.emit(EV_KEY, code, 0); self.syn()
        time.sleep(0.25)


def main():
    if len(sys.argv) < 2 or sys.argv[1] == 'keys':
        print("keys:", " ".join(sorted(KEYS)))
        print(__doc__.split("USAGE")[1].split("TWO TRAPS")[0].rstrip())
        return 0

    cmd = sys.argv[1]
    if cmd in ('move', 'click'):
        m = VMouse()
        try:
            x, y = int(sys.argv[2]), int(sys.argv[3])
            ok = m.goto(x, y)
            if cmd == 'click' and ok:
                m.click()
            print(f"{cmd} -> {m.pos()} (target {x},{y}) reached={ok}")
            return 0 if ok else 1
        finally:
            m.close()
    elif cmd == 'key':
        k = VKbd()
        try:
            for name in sys.argv[2:]:
                if name not in KEYS:
                    print(f"unknown key {name!r}; try: {' '.join(sorted(KEYS))}")
                    return 2
                k.tap(name)
                print(f"tapped {name}")
            return 0
        finally:
            k.close()
    else:
        print(f"unknown command {cmd!r}")
        return 2


if __name__ == '__main__':
    sys.exit(main())
