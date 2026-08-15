#!/usr/bin/env python3
"""Terminal ASCII blinking eye animation — scales to full terminal width.

Uses numpy for fast pixel operations. Install deps:
    pip install numpy Pillow
"""

import math
import os
import random
import shutil
import signal
import sys
import time

try:
    import numpy as np
    from PIL import Image, ImageDraw
except ImportError:
    print("Required: pip install numpy Pillow")
    sys.exit(1)


RAMP = " .`,:;~-=+ic*o%#8@"
RAMP_ARR = np.array([ord(c) for c in RAMP], dtype=np.uint8)
CELL_ASPECT = 1.9
FPS = 24
SS = 3  # supersampling factor


def _bezier_pts(n, x0, y0, x1, y1, x2, y2, x3, y3):
    """Compute n+1 points along a cubic bezier."""
    t = np.linspace(0, 1, n + 1)
    u = 1 - t
    x = u**3 * x0 + 3 * u**2 * t * x1 + 3 * u * t**2 * x2 + t**3 * x3
    y = u**3 * y0 + 3 * u**2 * t * y1 + 3 * u * t**2 * y2 + t**3 * y3
    return list(zip(x.tolist(), y.tolist()))


class Eye:
    def __init__(self):
        self.t0 = time.monotonic()
        self.blink_start = -1e9
        self.blink_dur = 0.230
        self.next_blink = 1.2
        self.gaze_x = 0.0
        self.gaze_y = 0.0
        self.gaze_to_x = 0.0
        self.gaze_to_y = 0.0
        self.next_saccade = 2.0
        # Pre-compute dither noise (regenerated on resize)
        self._noise_cols = 0
        self._noise_rows = 0
        self._noise = None

    def _ensure_noise(self, cols, rows):
        if cols != self._noise_cols or rows != self._noise_rows:
            ii, jj = np.meshgrid(np.arange(cols), np.arange(rows))
            s = np.sin(ii * 127.1 + jj * 311.7) * 43758.5453
            self._noise = (s - np.floor(s) - 0.5) * 0.08
            self._noise_cols = cols
            self._noise_rows = rows

    def tick(self):
        now = time.monotonic() - self.t0

        if now > self.next_blink:
            self.blink_start = now
            self.blink_dur = 0.190 + random.random() * 0.090
            dbl = random.random() < 0.2
            self.next_blink = now + (0.4 if dbl else 2.4 + random.random() * 3.8)

        if now > self.next_saccade:
            self.gaze_to_x = (random.random() - 0.5) * 0.34
            self.gaze_to_y = (random.random() - 0.5) * 0.16
            self.next_saccade = now + 1.3 + random.random() * 2.8

        self.gaze_x += (self.gaze_to_x - self.gaze_x) * 0.3
        self.gaze_y += (self.gaze_to_y - self.gaze_y) * 0.3

        lid = 0.0
        e = now - self.blink_start
        if 0 <= e < self.blink_dur:
            p = e / self.blink_dur
            lid = p / 0.4 if p < 0.4 else 1 - (p - 0.4) / 0.6
            lid = lid * lid * (3 - 2 * lid)

        return lid, now

    def paint(self, cw, ch, lid, now):
        """Render the eye into a grayscale numpy array (ch, cw) using PIL for drawing."""
        cx, cy = cw / 2, ch * 0.52
        hw = cw * 0.44
        open_top = ch * 0.29
        open_bot = ch * 0.21
        lid_top = -open_top + (open_bot * 0.98 + open_top) * lid
        flat = 1 - 0.55 * lid
        n = 60

        # Eye shape curves
        upper = _bezier_pts(n, cx - hw, cy + ch * 0.02,
                            cx - hw * 0.55, cy + lid_top * 1.5 * flat,
                            cx + hw * 0.45, cy + lid_top * 1.45 * flat,
                            cx + hw, cy - ch * 0.02)
        lower = _bezier_pts(n, cx - hw, cy + ch * 0.02,
                            cx - hw * 0.5, cy + open_bot * 1.45 * flat,
                            cx + hw * 0.45, cy + open_bot * 1.5 * flat,
                            cx + hw, cy - ch * 0.02)

        eye_poly = upper + lower[::-1]

        # 1) Draw eye mask
        mask_img = Image.new("L", (cw, ch), 0)
        ImageDraw.Draw(mask_img).polygon(eye_poly, fill=255)
        mask = np.asarray(mask_img, dtype=np.float32) / 255.0

        # 2) Sclera gradient
        row_frac = np.linspace(0, 1, ch).reshape(ch, 1)
        sclera = np.where(row_frac < 0.3,
                          200 + 55 * (row_frac / 0.3),
                          255 - 13 * ((row_frac - 0.3) / 0.7))

        # 3) Iris
        ix = cx + self.gaze_x * hw * 0.42
        iy = cy + ch * 0.03 + self.gaze_y * ch * 0.1
        R = min(open_top, open_bot * 1.55) * 1.42

        yy, xx = np.mgrid[0:ch, 0:cw]
        dist = np.sqrt((xx - ix) ** 2 + (yy - iy) ** 2)
        frac = dist / max(R, 1)

        # Iris color bands
        iris_val = np.where(frac < 0.2, 110,
                   np.where(frac < 0.5, 110 + (144 - 110) * ((frac - 0.2) / 0.3),
                   np.where(frac < 0.88, 144 - (144 - 90) * ((frac - 0.5) / 0.38),
                            90 - 70 * ((frac - 0.88) / 0.12))))

        # Limbal ring
        ring_inner = R * 0.88
        ring_outer = R * 1.04
        ring_mask = (dist >= ring_inner) & (dist <= ring_outer)
        iris_val = np.where(ring_mask & (dist <= R), np.minimum(iris_val, 20), iris_val)

        iris_mask = (dist <= R).astype(np.float32)

        # Pupil
        P = R * (0.33 + 0.03 * math.sin(now / 1.5))
        pupil_mask = dist <= P
        iris_val = np.where(pupil_mask, 0, iris_val)

        # Highlights
        dist_h1 = np.sqrt((xx - (ix - R * 0.36)) ** 2 + (yy - (iy - R * 0.38)) ** 2)
        iris_val = np.where(dist_h1 <= R * 0.15, 255, iris_val)
        dist_h2 = np.sqrt((xx - (ix + R * 0.42)) ** 2 + (yy - (iy + R * 0.34)) ** 2)
        iris_val = np.where(dist_h2 <= R * 0.09, 220, iris_val)

        # 4) Composite sclera + iris
        comp = sclera * (1 - iris_mask) + iris_val * iris_mask

        # 5) Lid shadow
        shadow_top = cy + lid_top - ch * 0.02
        shadow_bot = cy + lid_top + ch * 0.12
        shadow_frac = np.clip((yy - shadow_top) / max(1, shadow_bot - shadow_top), 0, 1)
        shadow_in_range = (yy >= shadow_top) & (yy < shadow_bot)
        darken = np.where(shadow_in_range, 140 * (1 - shadow_frac), 0)
        comp = np.clip(comp - darken, 0, 255)

        # 6) Apply eye mask
        result = comp * mask

        # 7) Draw lid lines on top
        lid_img = Image.new("L", (cw, ch), 0)
        ld = ImageDraw.Draw(lid_img)
        ld.line(upper, fill=255, width=max(1, int(ch * 0.045)))
        lower_line = _bezier_pts(n, cx - hw * 0.99, cy + ch * 0.035,
                                 cx - hw * 0.5, cy + open_bot * 1.56 * flat,
                                 cx + hw * 0.45, cy + open_bot * 1.60 * flat,
                                 cx + hw * 0.99, cy - ch * 0.005)
        ld.line(lower_line, fill=255, width=max(1, int(ch * 0.015)))
        lid_arr = np.asarray(lid_img, dtype=np.float32)
        result = np.maximum(result, lid_arr)

        return result.astype(np.float32)

    def build(self, lid, now, cols, rows):
        cw = cols * SS
        ch = round(rows * SS * CELL_ASPECT)
        pixels = self.paint(cw, ch, lid, now)

        # Downsample: average each cell block
        cell_h = ch / rows
        # Build row boundaries
        row_starts = (np.arange(rows) * cell_h).astype(int)
        row_ends = np.minimum(((np.arange(rows) + 1) * cell_h).astype(int), ch)

        # Fast downsampling using reshape for column dimension (exact multiple)
        # Columns: reshape (ch, cols*SS) -> (ch, cols, SS) and mean over axis 2
        col_avg = pixels.reshape(ch, cols, SS).mean(axis=2)  # (ch, cols)

        # Rows: accumulate into row bins
        grid = np.zeros((rows, cols), dtype=np.float32)
        for j in range(rows):
            grid[j] = col_avg[row_starts[j]:row_ends[j]].mean(axis=0)

        # Normalize to 0-1
        grid /= 255.0

        # Apply dither noise where brightness > 0.30
        self._ensure_noise(cols, rows)
        bright_mask = grid > 0.30
        grid = np.where(bright_mask, np.clip(grid + self._noise, 0, 1), grid)

        # Map to ASCII ramp
        dark = grid <= 0.20
        normalized = np.clip((grid - 0.20) / 0.80, 0, 1)
        idx = np.round(normalized ** 0.75 * (len(RAMP) - 1)).astype(int)
        idx = np.clip(idx, 0, len(RAMP) - 1)
        chars = RAMP_ARR[idx]
        chars[dark] = 32  # space

        # Convert to string lines
        lines = []
        for j in range(rows):
            line = chars[j].tobytes().decode("ascii").rstrip()
            lines.append(line)
        return "\n".join(lines)


def main():
    eye = Eye()
    color = "\033[38;2;255;176;0m"
    reset = "\033[0m"

    resized = [True]  # clear on first frame too

    def on_resize(sig, frame):
        resized[0] = True
    signal.signal(signal.SIGWINCH, on_resize)

    # Hide cursor, clear screen
    sys.stdout.write("\033[?25l\033[2J\033[H")
    sys.stdout.flush()

    prev_cols, prev_rows = 0, 0

    try:
        while True:
            t_start = time.monotonic()

            term = shutil.get_terminal_size()
            cols = term.columns
            rows = term.lines

            if rows < 5 or cols < 20:
                time.sleep(0.1)
                continue

            # Detect resize (signal or polling)
            if resized[0] or cols != prev_cols or rows != prev_rows:
                sys.stdout.write("\033[2J")  # full clear
                resized[0] = False
                prev_cols, prev_rows = cols, rows

            lid, now = eye.tick()
            frame = eye.build(lid, now, cols, rows)

            # Pad each line to full width to overwrite stale chars
            lines = frame.split("\n")
            padded = "\n".join(l.ljust(cols) for l in lines)

            out = f"\033[H{color}{padded}{reset}"
            sys.stdout.write(out)
            sys.stdout.flush()

            elapsed = time.monotonic() - t_start
            time.sleep(max(0, 1.0 / FPS - elapsed))

    except KeyboardInterrupt:
        pass
    finally:
        sys.stdout.write("\033[?25h\033[0m\033[2J\033[H")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
