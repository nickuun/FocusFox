"""The scripted trailer takes, run on your real desktop by shoot.py (see README.md here).

Design coordinates are the launcher's 960x540 space (see drive.py). Each take is one OBS
recording, renamed to <name>.mp4 in the footage folder.
"""
import ctypes
import os
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from drive import Abort, Driver  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(os.environ.get("SHOOT_OUT", Path.home() / "Videos/Focus Fox trailer footage/raw"))
GODOT = r"C:\Users\Nicholas\Desktop\Dev\Godot_v4.6-stable_win64.exe\Godot_v4.6-stable_win64.exe"
OFF = (2900, 900)  # cursor parking spot: on the second monitor, out of the recording


class Game:
    """The Focus Fox debug build, launched with filming flags (debug-only, see the scripts)."""

    def __init__(self):
        self.proc = None
        self.speed = None

    @property
    def pid(self):
        return self.proc.pid if self.proc else None

    def start(self, speed=1):
        self.stop()
        self.proc = subprocess.Popen([GODOT, "--path", str(ROOT), "--", f"--clock-speed={speed}", "--no-steam"],
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.speed = speed

    def stop(self):
        if self.proc and self.proc.poll() is None:
            subprocess.run(["taskkill", "/PID", str(self.proc.pid), "/F"], capture_output=True)
            time.sleep(1.0)
        self.proc = None


def wait_for_launcher(d, timeout=20):
    end = time.time() + timeout
    while time.time() < end:
        try:
            d.launcher()
            break
        except Abort:
            time.sleep(0.05)
    else:
        raise Abort("the game never opened its window")
    for _ in range(int(8 / 0.1)):  # strip "(DEBUG)" as soon as the game sets its title
        d.fix_title()
        time.sleep(0.1)


def fox_center(d):
    r = d.overlays().get("FocusFoxOverlay")
    if not r:
        raise Abort("no fox on the desktop")
    return ((r[0] + r[2]) // 2, (r[1] + r[3]) // 2 + 30)


def ball_center(d):
    r = d.overlays().get("FocusFoxBall")
    if not r:
        raise Abort("no yarn on the desktop")
    return ((r[0] + r[2]) // 2, (r[1] + r[3]) // 2)


def tuck(d):
    """Close the launcher to the tray (off camera), then hand focus to a staged window."""
    ctypes.windll.user32.PostMessageW(d.launcher(), 0x0010, 0, 0)
    time.sleep(1.2)
    if d.hop_hwnd:
        d._activate(d.hop_hwnd)


# --- takes: each is (game speed it needs, function) --------------------------------------

def take_launch(d, game, name):
    """From the dressed desktop: the game opens, splash, the room, a boop."""
    game.stop()
    d.warp_screen(*OFF)
    d.record(OUT / f"{name}.mp4")
    d.hold(2.0)
    game.start(1)
    d.allowed.add(game.pid)
    wait_for_launcher(d)
    d.hold(2.0)
    d.move(500, 250, dur=1.4)
    d.hold(1.0)
    d.click(470, 220)        # boop the room fox
    d.hold(2.5)
    d.park(*OFF)
    d.hold(1.5)
    d.stop()


def take_settings(d, game, name):
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(46, 39)          # settings
    d.hold(1.5)
    d.click(185, 255)        # Fox tab
    d.hold(1.5)
    for item_y in (454, 427, 481, 400):  # Grey, Red, Light brown, Classic
        d.click(560, 368)
        d.hold(0.9)
        d.click(520, item_y, dur=0.5)
        d.hold(1.8)
    d.click(783, 208)        # size +
    d.hold(1.5)
    d.click(713, 208)        # size -
    d.hold(1.2)
    d.click(185, 159)        # Timer tab
    d.hold(2.0)
    d.click(824, 93)         # close
    d.hold(1.5)
    d.park(*OFF)
    d.hold(1.0)
    d.stop()


def take_den(d, game, name):
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(932, 478)        # open the den drawer
    d.hold(1.5)
    d.click(492, 394)        # Plants
    d.hold(1.0)
    d.drag([(242, 474), (420, 380), (875, 335)], dur=1.6)  # fern onto the floor
    d.hold(1.5)
    d.click(224, 394)        # Paintings
    d.hold(1.0)
    d.drag([(542, 474), (640, 300), (700, 160)], dur=1.6)  # a painting onto the wall
    d.hold(1.5)
    d.click(932, 478)        # close the drawer
    d.hold(2.0)
    d.park(*OFF)
    d.hold(1.0)
    d.stop()


def take_journal(d, game, name):
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(923, 45)         # open
    d.hold(2.5)
    for y in (160, 218, 275, 332):  # logbook, history, den, achievements
        d.click(86, y)
        d.hold(2.6)
    d.click(86, 103)         # back to today
    d.hold(2.0)
    d.click(923, 45)         # close
    d.hold(1.5)
    d.park(*OFF)
    d.stop()


def take_desktop(d, game, name):
    """Fox out on the desktop: picked up, carried over the windows, thrown, booped."""
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(655, 454)        # Start: the fox hops out onto the desktop
    d.hold(3.0)
    hwnd, ox, oy, s = d.client()
    d.click_screen(ox + 960 * s - 26, oy - 22)  # the window's X: launcher tucks away
    d.hold(1.0)
    if d.hop_hwnd:
        d._activate(d.hop_hwnd)
    d.hold(3.0)
    fx, fy = fox_center(d)
    d.move_screen(fx, fy, dur=1.0)
    d.hold(0.6)
    d.click_screen(fx, fy)   # boop
    d.hold(2.0)
    fx, fy = fox_center(d)
    d.drag_screen([(fx, fy), (fx - 300, fy - 450), (fx - 700, fy - 600), (fx - 1000, fy - 500)], dur=2.4)
    d.hold(4.0)
    fx, fy = fox_center(d)
    d.drag_screen([(fx, fy), (fx + 200, fy - 300), (fx + 600, fy - 420)], dur=0.9, fling=True)
    d.park(*OFF)
    d.hold(8.0)
    d.stop()


def take_colours(d, game, name):
    """Launcher back up with the fox out on the desktop, so colour changes show on the big fox."""
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.5)
    d.click(46, 39)          # settings
    d.hold(1.2)
    d.click(185, 255)        # Fox tab
    d.hold(1.2)
    for item_y in (562, 535, 454, 400):  # Rainbow, Black, Grey, Classic
        d.click(560, 368)
        d.hold(0.8)
        d.click(520, item_y, dur=0.5)
        d.move(600, 500, dur=0.6)
        d.hold(3.0 if item_y == 562 else 2.2)
    d.click(824, 93)         # close
    d.hold(1.5)
    d.park(*OFF)
    d.stop()


def take_ambient(d, game, name, seconds=60):
    """No cursor in shot: the fox living on the desktop, for B-roll."""
    tuck(d)
    d.warp_screen(*OFF)
    d.record(OUT / f"{name}.mp4")
    d.hold(seconds)
    d.stop()


def take_break(d, game, name):
    """A short break: the yarn drops, the fox goes after it, it gets flung about."""
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(260, 454)        # Short break
    d.hold(4.0)              # the launcher tucks itself away
    d.park(*OFF)
    d.hold(14.0)             # let her find it on her own first
    for _ in range(3):
        bx, by = ball_center(d)
        d.drag_screen([(bx, by), (bx, by - 260), (bx + (-700 if bx > 1280 else 700), by - 520)], dur=0.8, fling=True)
        d.park(*OFF)
        d.hold(9.0)
    d.stop()


def take_focus(d, game, name, task="Essay draft"):
    """Type a task, Start, Focus: the launcher tucks away and the fox sleeps through it.
    Runs at 30x, so the 25 minutes take 50 seconds and the finish is on camera."""
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(480, 332)        # task box
    d.hold(0.4)
    d.type_text(task)
    d.hold(0.8)
    d.click(655, 454)        # Start: fox hops out
    d.hold(2.5)
    d.click(480, 454)        # Focus
    d.park(*OFF)
    d.hold(75.0)             # session runs, completes, launcher comes back
    d.stop()


# name -> (file name, clock speed the game must be running at, function)
TAKES = {
    "launch":   ("01_launch", 1, take_launch),
    "settings": ("02_settings", 1, take_settings),
    "den":      ("03_den_decorate", 1, take_den),
    "journal":  ("04_journal", 1, take_journal),
    "desktop":  ("05_desktop_fox", 1, take_desktop),
    "colours":  ("06_colours_on_desktop", 1, take_colours),
    "ambient":  ("07_ambient_desktop", 1, take_ambient),
    "break":    ("08_break_yarn", 1, take_break),
    "focus":    ("09_focus_session", 30, take_focus),
}
