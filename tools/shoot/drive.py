"""Drive the running Focus Fox build with smooth, human-looking mouse moves, and record it.

For filming trailer footage only. It injects real mouse and keyboard input, so it has
guards, because blind clicks have landed in VS Code before (see the memory notes):

- every click, drag and keystroke first checks that the window under the cursor (or in
  front, for keys) belongs to the game or the backdrop; otherwise it aborts
- if the real cursor isn't where we last put it, someone touched the mouse: abort
- on any abort the mouse button is released

Coordinates are the launcher's 960x540 design space unless a function says "screen".
"""
from __future__ import annotations

import ctypes
import ctypes.wintypes as W
import math
import random
import subprocess
import time
from pathlib import Path

ctypes.windll.shcore.SetProcessDpiAwareness(2)
user32 = ctypes.windll.user32
user32.WindowFromPoint.argtypes = [W.POINT]
user32.WindowFromPoint.restype = W.HWND
user32.GetAncestor.restype = W.HWND
user32.GetForegroundWindow.restype = W.HWND

DESIGN_W = 960
LEFTDOWN, LEFTUP = 0x0002, 0x0004
FFMPEG_REC = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-filter_complex",
              "ddagrab=output_idx=0:framerate=60:draw_mouse={mouse},hwdownload,format=bgra",
              "-c:v", "h264_nvenc", "-preset", "p5", "-rc", "constqp", "-qp", "15",
              "-pix_fmt", "yuv420p", "-fps_mode", "cfr", "-r", "60"]


class Abort(RuntimeError):
    """This take can't go on."""


class HandsOn(Abort):
    """Someone touched the mouse: stop the whole shoot."""


# The recorder draws the real Windows cursor as a white box, so takes are recorded with it
# hidden and this pixel-art arrow (hotspot top-left) follows the mouse in a click-through,
# always-on-top window instead. It also suits the game better than the system arrow.
CURSOR = [
    "X...........",
    "XX..........",
    "XWX.........",
    "XWWX........",
    "XWWWX.......",
    "XWWWWX......",
    "XWWWWWX.....",
    "XWWWWWWX....",
    "XWWWWWWWX...",
    "XWWWWWWWWX..",
    "XWWWWWWWWWX.",
    "XWWWWWWXXXXX",
    "XWWWXWWX....",
    "XWWX.XWWX...",
    "XWX..XWWX...",
    "XX....XWWX..",
    "X.....XWWX..",
    ".......XWWX.",
    ".......XXX..",
]
CURSOR_SCALE = 3


class FakeCursor:
    def __init__(self):
        import tkinter as tk
        self.root = tk.Tk()
        self.root.withdraw()
        w, h = len(CURSOR[0]) * CURSOR_SCALE, len(CURSOR) * CURSOR_SCALE
        self.win = tk.Toplevel(self.root)
        self.win.overrideredirect(True)
        self.win.attributes("-topmost", True)
        self.win.attributes("-transparentcolor", "#ff00ff")
        self.img = tk.PhotoImage(width=w, height=h)
        cols = {"X": "#1a1a1d", "W": "#ffffff", ".": "#ff00ff"}
        for y, row in enumerate(CURSOR):
            for x, c in enumerate(row):
                self.img.put(cols[c], to=(x * CURSOR_SCALE, y * CURSOR_SCALE,
                                         (x + 1) * CURSOR_SCALE, (y + 1) * CURSOR_SCALE))
        tk.Label(self.win, image=self.img, bg="#ff00ff", bd=0, highlightthickness=0).pack()
        self.win.geometry(f"{w}x{h}+-200+-200")
        self.root.update()
        hwnd = user32.GetParent(self.win.winfo_id()) or self.win.winfo_id()
        GWL_EXSTYLE = -20
        style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)
        # layered + transparent = clicks fall through; noactivate + toolwindow = no focus, no taskbar
        user32.SetWindowLongW(hwnd, GWL_EXSTYLE, style | 0x80000 | 0x20 | 0x08000000 | 0x80)
        self.hidden = False
        self._n = 0

    def at(self, x, y):
        # +1,+1 so the window never sits under the real hotspot pixel
        self.win.geometry(f"+{x + 1}+{y + 1}")
        self._n += 1
        if self._n % 30 == 0:
            self.win.attributes("-topmost", True)  # stay above the fox overlays
        self.root.update()

    def close(self):
        self.root.destroy()


class Driver:
    def __init__(self, allowed_pids: set[int], fake_cursor: bool = True):
        self.allowed = set(allowed_pids)
        self._last = None
        self._rec = None
        self.cursor = FakeCursor() if fake_cursor else None
        self.recorder = None   # e.g. obs_rec.ObsRecorder(); None = ffmpeg (ddagrab)
        self.hop_hwnd = None   # a window to hand focus to before un-tucking the launcher
        if self.cursor:
            x, y = self._cursor()
            self.cursor.at(x, y)

    # --- windows ---------------------------------------------------------------
    def _pid_of(self, hwnd) -> int:
        pid = W.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        return pid.value

    def launcher(self):
        """The launcher: a visible window of an allowed process titled Focus Fox*, >300px wide."""
        found = []

        @ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
        def cb(hwnd, _):
            if user32.IsWindowVisible(hwnd) and self._pid_of(hwnd) in self.allowed:
                buf = ctypes.create_unicode_buffer(256)
                user32.GetWindowTextW(hwnd, buf, 256)
                r = W.RECT()
                user32.GetClientRect(hwnd, ctypes.byref(r))
                if buf.value.startswith("Focus Fox") and r.right > 300:
                    found.append(hwnd)
            return True

        user32.EnumWindows(cb, 0)
        if not found:
            raise Abort("launcher window not found")
        return found[0]

    def overlays(self):
        """{title: (left, top, right, bottom)} for the game's small visible windows (fox, ball)."""
        out = {}

        @ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
        def cb(hwnd, _):
            if user32.IsWindowVisible(hwnd) and self._pid_of(hwnd) in self.allowed:
                buf = ctypes.create_unicode_buffer(256)
                user32.GetWindowTextW(hwnd, buf, 256)
                r = W.RECT()
                user32.GetWindowRect(hwnd, ctypes.byref(r))
                if buf.value.startswith("FocusFox"):
                    out[buf.value] = (r.left, r.top, r.right, r.bottom)
            return True

        user32.EnumWindows(cb, 0)
        return out

    def client(self):
        hwnd = self.launcher()
        r = W.RECT()
        user32.GetClientRect(hwnd, ctypes.byref(r))
        p = W.POINT(0, 0)
        user32.ClientToScreen(hwnd, ctypes.byref(p))
        return hwnd, p.x, p.y, r.right / DESIGN_W

    def screen(self, x, y):
        _, ox, oy, s = self.client()
        return ox + x * s, oy + y * s

    def retitle(self, title="Focus Fox"):
        """Debug builds title the window 'Focus Fox (DEBUG)'; footage shouldn't."""
        user32.SetWindowTextW(self.launcher(), title)

    def fix_title(self):
        """Quietly strip a "(DEBUG)" suffix if the launcher has (re)gained one."""
        try:
            hwnd = self.launcher()
        except Abort:
            return
        buf = ctypes.create_unicode_buffer(256)
        user32.GetWindowTextW(hwnd, buf, 256)
        if "(DEBUG)" in buf.value:
            user32.SetWindowTextW(hwnd, buf.value.replace(" (DEBUG)", ""))

    def _activate(self, hwnd):
        VK_MENU = 0x12
        user32.keybd_event(VK_MENU, 0, 0, 0)
        user32.SetForegroundWindow(hwnd)
        user32.keybd_event(VK_MENU, 0, 2, 0)

    def backdrop(self):
        found = []

        @ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
        def cb(hwnd, _):
            buf = ctypes.create_unicode_buffer(256)
            user32.GetWindowTextW(hwnd, buf, 256)
            if user32.IsWindowVisible(hwnd) and buf.value == "Focus Fox backdrop" and self._pid_of(hwnd) in self.allowed:
                found.append(hwnd)
            return True

        user32.EnumWindows(cb, 0)
        return found[0] if found else None

    def focus_launcher(self):
        """Bring the launcher up, unparking it if tucked. A tucked launcher that still holds
        focus never sees focus_entered, so hop focus to the backdrop first."""
        hwnd = self.launcher()
        bd = self.hop_hwnd or self.backdrop()
        if bd:
            self._activate(bd)
            time.sleep(0.3)
        VK_MENU = 0x12
        user32.keybd_event(VK_MENU, 0, 0, 0)
        user32.SetForegroundWindow(hwnd)
        user32.keybd_event(VK_MENU, 0, 2, 0)
        for _ in range(20):
            if user32.GetForegroundWindow() == hwnd:
                return
            time.sleep(0.05)
        raise Abort("could not bring the launcher to the front")

    # --- guards ----------------------------------------------------------------
    def _cursor(self):
        p = W.POINT()
        user32.GetCursorPos(ctypes.byref(p))
        return p.x, p.y

    def _check_hands_off(self):
        if self._last is None:
            return
        x, y = self._cursor()
        dx, dy = abs(x - self._last[0]), abs(y - self._last[1])
        if 4 < max(dx, dy) <= 60:
            print(f"(cursor drift {dx},{dy} at {(x, y)} - tolerated)")
        if dx > 60 or dy > 60:
            expected, self._last = self._last, None
            raise HandsOn(f"the mouse moved by hand (expected {expected}, at {(x, y)})")

    def _check_target(self):
        x, y = self._cursor()
        hwnd = user32.WindowFromPoint(W.POINT(x, y))
        root = user32.GetAncestor(hwnd, 2)
        pid = self._pid_of(root or hwnd)
        if pid not in self.allowed:
            buf = ctypes.create_unicode_buffer(256)
            user32.GetWindowTextW(root or hwnd, buf, 256)
            raise Abort(f"refusing to click: under the cursor is '{buf.value}' (pid {pid})")

    # --- mouse -----------------------------------------------------------------
    def _set(self, x, y):
        self._check_hands_off()
        xi, yi = int(round(x)), int(round(y))
        user32.SetCursorPos(xi, yi)
        self._last = self._cursor()  # read back: Windows clamps points between monitors
        if self.cursor:
            self.cursor.at(*self._last)

    def warp_screen(self, x, y):
        user32.SetCursorPos(int(x), int(y))
        self._last = self._cursor()
        if self.cursor:
            self.cursor.at(*self._last)

    def move_screen(self, x, y, dur=None, arc=0.08):
        """Eased move along a gentle arc, like a hand rather than a robot."""
        self._last = self._cursor() if self._last is None else self._last
        sx, sy = self._last
        if not (0 <= sx < 2560 and 0 <= sy < 1600):  # parked on another screen: hop over
            self.warp_screen(min(max(sx, 0), 2559), min(max(sy, 0), 1599))
            sx, sy = self._last
        dist = math.hypot(x - sx, y - sy)
        if dur is None:
            dur = min(1.1, 0.25 + dist / 2600)
        bend = random.uniform(-arc, arc) * dist
        nx, ny = (-(y - sy) / dist, (x - sx) / dist) if dist else (0, 0)
        steps = max(2, int(dur * 120))
        t0 = time.perf_counter()
        for i in range(1, steps + 1):
            t = i / steps
            e = t * t * (3 - 2 * t)  # smoothstep
            b = math.sin(math.pi * t) * bend
            self._set(sx + (x - sx) * e + nx * b, sy + (y - sy) * e + ny * b)
            target = t0 + dur * t
            while time.perf_counter() < target:
                time.sleep(0.0015)

    def hold(self, seconds):
        """Wait while keeping the fake cursor's window alive (and checking hands-off)."""
        end = time.perf_counter() + seconds
        n = 0
        while time.perf_counter() < end:
            self._check_hands_off()
            n += 1
            if n % 5 == 0:
                self.fix_title()
            if self.cursor:
                self.cursor.at(*self._last) if self._last else self.cursor.root.update()
            time.sleep(0.03)

    def move(self, x, y, dur=None, arc=0.08):
        self.move_screen(*self.screen(x, y), dur=dur, arc=arc)

    def click(self, x=None, y=None, dur=None, hold=0.07):
        if x is not None:
            self.move(x, y, dur)
        time.sleep(0.08)
        self._check_hands_off()
        self._check_target()
        user32.mouse_event(LEFTDOWN, 0, 0, 0, 0)
        time.sleep(hold)
        user32.mouse_event(LEFTUP, 0, 0, 0, 0)

    def click_screen(self, x, y, dur=None):
        self.move_screen(x, y, dur)
        time.sleep(0.08)
        self._check_hands_off()
        self._check_target()
        user32.mouse_event(LEFTDOWN, 0, 0, 0, 0)
        time.sleep(0.07)
        user32.mouse_event(LEFTUP, 0, 0, 0, 0)

    def drag_screen(self, path, dur=1.0, release_pause=0.0, fling=False):
        """Press at path[0], glide through the rest, release. fling=True speeds up at the
        end and lets go mid-motion, so throwables leave with velocity."""
        self.move_screen(*path[0])
        time.sleep(0.12)
        self._check_hands_off()
        self._check_target()
        user32.mouse_event(LEFTDOWN, 0, 0, 0, 0)
        try:
            time.sleep(0.12)
            seg = dur / max(1, len(path) - 1)
            for i, (px, py) in enumerate(path[1:]):
                last = i == len(path) - 2
                self.move_screen(px, py, dur=seg * (0.45 if (fling and last) else 1.0), arc=0.02)
            time.sleep(release_pause)
        finally:
            user32.mouse_event(LEFTUP, 0, 0, 0, 0)

    def drag(self, path, **kw):
        self.drag_screen([self.screen(*p) for p in path], **kw)

    def park(self, x=None, y=None):
        """Move the cursor somewhere out of the way of the shot (screen coords)."""
        self.move_screen(x if x is not None else 2500, y if y is not None else 80, dur=0.6)

    # --- keyboard --------------------------------------------------------------
    def type_text(self, text, cps=11.0):
        fg = user32.GetForegroundWindow()
        if self._pid_of(fg) not in self.allowed:
            raise Abort("refusing to type: the game isn't the foreground window")

        class KI(ctypes.Structure):
            _fields_ = [("wVk", W.WORD), ("wScan", W.WORD), ("dwFlags", W.DWORD), ("time", W.DWORD),
                        ("dwExtraInfo", ctypes.POINTER(ctypes.c_ulong))]

        class INP(ctypes.Structure):
            class _U(ctypes.Union):
                _fields_ = [("ki", KI), ("pad", ctypes.c_byte * 32)]
            _anonymous_ = ("u",)
            _fields_ = [("type", W.DWORD), ("u", _U)]

        for ch in text:
            for flags in (0x0004, 0x0004 | 0x0002):  # KEYEVENTF_UNICODE, then KEYUP
                inp = INP(type=1)
                inp.ki = KI(0, ord(ch), flags, 0, None)
                user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INP))
            time.sleep(random.uniform(0.6, 1.4) / cps)

    def key(self, vk):
        """Press one key, only if the game is in front."""
        if self._pid_of(user32.GetForegroundWindow()) not in self.allowed:
            raise Abort("refusing to press a key: the game isn't the foreground window")
        user32.keybd_event(vk, 0, 0, 0)
        time.sleep(0.05)
        user32.keybd_event(vk, 0, 2, 0)

    # --- capture ---------------------------------------------------------------
    def still(self, out: str | Path):
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-filter_complex",
                        "ddagrab=output_idx=0:framerate=10:draw_mouse=0,hwdownload,format=bgra", "-frames:v", "1",
                        str(out)], check=True)

    def record(self, out: str | Path, mouse=False, crop=(0, 88, 2560, 1440)):
        if self.recorder:
            self.recorder.start(out)
            return
        Path(out).parent.mkdir(parents=True, exist_ok=True)
        cmd = [a.replace("{mouse}", "1" if mouse else "0") for a in FFMPEG_REC]
        if crop:  # 16:9 above the taskbar: 2560x1440 from y=88 on this 2560x1600 screen
            x, y, w, h = crop
            i = cmd.index("-filter_complex") + 1
            cmd[i] = cmd[i].replace("draw_mouse", f"offset_x={x}:offset_y={y}:video_size={w}x{h}:draw_mouse")
        cmd += [str(out)]
        self._rec = subprocess.Popen(cmd, stdin=subprocess.PIPE)
        import atexit
        atexit.register(self.stop)  # an Abort mid-take still finalises the file
        time.sleep(0.8)  # let the encoder spin up before anything happens

    def stop(self):
        if self.recorder:
            self.recorder.stop()
            return
        if self._rec and self._rec.poll() is None:
            time.sleep(0.5)
            self._rec.communicate(b"q", timeout=30)
            self._rec = None


def wait(seconds):
    time.sleep(seconds)
