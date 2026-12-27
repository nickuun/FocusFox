"""The scripted trailer takes, run on your real desktop by shoot.py (see README.md here).

Every take starts from a freshly opened game with its own den, clock and time of day, so any
one of them can be shot again by itself and come out the same.

Design coordinates are the launcher's 960x540 space (see drive.py). Each take is one OBS
recording, renamed to <name>.mp4 in the footage folder.
"""
import ctypes
import ctypes.wintypes
import os
import re
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from drive import Abort, Driver, user32  # noqa: E402
import save  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(os.environ.get("SHOOT_OUT", Path.home() / "Videos/Focus Fox trailer footage/raw"))
GODOT = r"C:\Users\Nicholas\Desktop\Dev\Godot_v4.6-stable_win64.exe\Godot_v4.6-stable_win64.exe"


def _parking():
    """Where the cursor waits, out of shot: the second monitor if there is one, otherwise
    the very edge of the screen, where only its first column of pixels shows."""
    user32.MonitorFromPoint.restype = ctypes.c_void_p
    beside = (2900, 900)
    return beside if user32.MonitorFromPoint(ctypes.wintypes.POINT(*beside), 0) else (2559, 700)


OFF = _parking()

# Where the room's fox stands, so takes come out the same. More spots (x,y;x,y;...) and it
# walks to each in turn; drop the flag from Game.start and it wanders as it does for players.
ROOM_FOX = "481,412"


class Game:
    """The Focus Fox debug build, launched with filming flags (debug-only, see the scripts)."""

    def __init__(self):
        self.proc = None

    @property
    def pid(self):
        return self.proc.pid if self.proc else None

    def start(self, speed=1, hour=14.0):
        self.stop()
        self.proc = subprocess.Popen([GODOT, "--path", str(ROOT), "--", f"--clock-speed={speed}",
                                      f"--sky-hour={hour}", "--no-steam", f"--room-fox={ROOM_FOX}"],
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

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


def drag_moving(d, center, path, tries=8, **kw):
    """Pick up something that may be on the move (the fox, the yarn) and drag it along
    `path`, offsets from where it was caught. Waits for a moment when it's holding still."""
    for _ in range(tries):
        x, y = center(d)
        d.move_screen(x, y, dur=0.35)
        d.hold(0.15)
        nx, ny = center(d)
        if abs(nx - x) < 14 and abs(ny - y) < 14:
            points = [(nx, ny)]
            for dx, dy in path:
                points.append((min(max(nx + dx, 80), 2480), min(max(ny + dy, 80), 1450)))
            d.drag_screen(points, **kw)
            return True
        d.hold(0.4)
    print("  (it wouldn't hold still, so that throw was skipped)")
    return False


def fox_out(d):
    """The fox on the desktop, before the camera rolls."""
    d.focus_launcher()
    d.hold(0.5)
    d.click(655, 454)        # Start
    d.hold(4.0)


def fox_aside(d):
    """Move the fox to the right of the launcher. She lands in front of the Focus button and
    the colour list, and takes any click meant for them."""
    if not drag_moving(d, fox_center, [(450, -260), (900, -120)], dur=1.3):
        raise Abort("couldn't move the fox out of the way")
    d.hold(1.2)


def check_tucked(d):
    """A session tucks the launcher off screen. If it's still here, the click missed."""
    r = ctypes.wintypes.RECT()
    user32.GetWindowRect(d.launcher(), ctypes.byref(r))
    if r.left < 2560 and r.right > 0 and r.top < 1600 and r.bottom > 0:
        raise Abort("the session didn't start")


def cell(den, find, category):
    """Where a find sits in the open drawer, as (tab x, cell x). First page only."""
    tab = {"plant": 492, "art": 224}.get(category) or 91 + 134 * CATEGORY_ORDER.index(category)
    at = save.drawer(den, category).index(find)
    if at > 6:
        raise Abort(f"{find} is on page {at // 7 + 1} of the drawer; own fewer {category} finds")
    return tab, 143 + 100 * at


def tuck(d):
    """Close the launcher to the tray (off camera), then hand focus to a staged window."""
    ctypes.windll.user32.PostMessageW(d.launcher(), 0x0010, 0, 0)
    time.sleep(1.2)
    if d.hop_hwnd:
        d._activate(d.hop_hwnd)


# --- takes: each is (game speed it needs, function) --------------------------------------

def take_launch(d, game, name):
    """From the dressed desktop: the game opens, splash, the room, a boop."""
    d.warp_screen(*OFF)
    d.record(OUT / f"{name}.mp4")
    d.hold(2.0)
    game.start(1)
    d.allowed.add(game.pid)
    wait_for_launcher(d)
    d.hold(2.0)
    d.move(500, 250, dur=1.4)
    d.hold(1.0)
    d.click(440, 285)        # boop the room fox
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
    """An almost empty den gets furnished, one find at a time."""
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.5)
    d.click(932, 478)        # open the den drawer
    d.hold(1.2)
    # Let go above y 365: the drawer's tabs reach that high, and a find dropped on them goes
    # straight back in. She sets floor finds down on the floor by herself.
    for find, category, to in [
        ("fireplace_brick", "furniture", (640, 352)),
        ("cosy_armchair", "furniture", (810, 352)),
        ("peace_lily", "plant", (725, 354)),
        ("olive_tree", "plant", (225, 352)),
        ("minimalistic_painting_fox_01", "art", (640, 246)),
    ]:
        tab, x = cell("empty", find, category)
        d.click(tab, 394)
        d.hold(0.5)
        d.drag([(x, 474), ((x + to[0]) / 2, 330), to], dur=1.3)
        d.hold(0.8)
    d.click(932, 478)        # close the drawer
    d.park(*OFF)
    d.hold(3.0)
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
    drag_moving(d, fox_center, [(-300, -450), (-700, -600), (-1000, -500)], dur=2.4)
    d.hold(4.0)
    drag_moving(d, fox_center, [(200, -300), (600, -420)], dur=0.9, fling=True)
    d.park(*OFF)
    d.hold(8.0)
    d.stop()


def take_colours(d, game, name):
    """Launcher back up with the fox out on the desktop, so colour changes show on the big fox."""
    fox_out(d)
    fox_aside(d)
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


def take_ambient(d, game, name, seconds=45):
    """No cursor in shot: the fox living on the desktop, for B-roll."""
    fox_out(d)
    tuck(d)
    d.warp_screen(*OFF)
    d.record(OUT / f"{name}.mp4")
    d.hold(seconds)
    d.stop()


def take_break(d, game, name):
    """A short break: the yarn drops, the fox goes after it, it gets flung about."""
    fox_out(d)
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(260, 454)        # Short break
    d.hold(4.0)              # the launcher tucks itself away
    check_tucked(d)
    d.park(*OFF)
    d.hold(14.0)             # let her find it on her own first
    for _ in range(3):
        side = -700 if ball_center(d)[0] > 1280 else 700
        drag_moving(d, ball_center, [(0, -260), (side, -520)], dur=0.8, fling=True)
        d.park(*OFF)
        d.hold(8.0)
    d.stop()


def take_focus(d, game, name, task="Finish this essay"):
    """Type a task, Start, Focus: the launcher tucks away and the fox sleeps through it.
    Runs at 30x, so the 25 minutes take 50 seconds and the finish is on camera."""
    d.focus_launcher()
    d.record(OUT / f"{name}.mp4")
    d.hold(1.0)
    d.click(655, 454)        # Start: fox hops out
    d.hold(2.5)
    fox_aside(d)
    d.click(480, 332)        # task box
    d.hold(0.4)
    d.type_text(task)
    d.hold(0.8)
    d.click(480, 454)        # Focus
    d.park(*OFF)
    d.hold(4.0)
    check_tucked(d)
    d.hold(58.0)             # session runs, completes, launcher comes back
    d.stop()


def take_sleep(d, game, name, seconds=45):
    """B-roll at normal speed: asleep on the taskbar while the typing carries on above her.
    Long enough for an ear flick or a tail shuffle to come round."""
    fox_out(d)
    fox_aside(d)
    d.click(480, 454)        # Focus
    d.hold(4.0)              # the launcher tucks itself away
    check_tucked(d)
    if d.hop_hwnd:
        d._activate(d.hop_hwnd)
    d.warp_screen(*OFF)
    d.hold(3.0)              # curl up off camera
    d.record(OUT / f"{name}.mp4")
    d.hold(seconds)
    d.stop()


def take_day_to_night(d, game, name):
    """The den from mid-afternoon to night in about eight seconds, lamps coming on."""
    d.focus_launcher()
    d.warp_screen(*OFF)
    d.record(OUT / f"{name}.mp4")
    d.hold(2.0)
    d.key(0x78)              # F9: an hour a second from the pinned time
    d.hold(8.0)
    d.stop()


def take_room(d, game, name):
    """One finished den, nothing moving but the room itself. Cut these together."""
    d.focus_launcher()
    d.warp_screen(*OFF)
    d.record(OUT / f"{name}.mp4")
    d.hold(6.0)
    d.stop()


CATEGORY_ORDER = re.findall(r'\{"id": "(\w+)",\s*"label"', (ROOT / "src/world/den_catalog.gd").read_text(encoding="utf-8"))


class Take:
    def __init__(self, file, fn, what, den="main", speed=1, hour=14.0, seconds=30):
        self.file, self.fn, self.what = file, fn, what
        self.den, self.speed, self.hour, self.seconds = den, speed, hour, seconds


# In shooting order. den: see dens.py. speed: how fast the timer runs. hour: time of day.
# seconds: roughly how long the clip is, for the estimate.
TAKES = {
    "launch":    Take("01_launch", take_launch, "the game opens over the desktop", seconds=18),
    "settings":  Take("02_settings", take_settings, "fox colours, size and timer settings", seconds=33),
    "den":       Take("03_den_decorate", take_den, "an empty den gets furnished", den="empty", seconds=35),
    "journal":   Take("04_journal", take_journal, "flipping through the journal", seconds=24),
    "desktop":   Take("05_desktop_fox", take_desktop, "fox hops out, booped, carried, thrown", seconds=34),
    "colours":   Take("06_colours_on_desktop", take_colours, "colour changes on the big fox", seconds=30),
    "ambient":   Take("07_ambient_desktop", take_ambient, "the fox living on the desktop, no cursor", seconds=45),
    "break":     Take("08_break_yarn", take_break, "she chases the yarn, it gets flung", seconds=55),
    "focus":     Take("09_focus_session", take_focus, "a whole focus session, sped up", speed=30, seconds=72),
    "sleep":     Take("10_asleep_while_you_work", take_sleep, "asleep under the typing, no cursor", seconds=45),
    "daynight":  Take("11_den_day_to_night", take_day_to_night, "the den goes from day to night", hour=15.0, seconds=10),
    "main":      Take("12_room_cosy", take_room, "finished den: cosy", seconds=6),
    "empty":     Take("13_room_empty", take_room, "the den on day one", den="empty", seconds=6),
    "autumn":    Take("14_room_autumn", take_room, "finished den: autumn", den="autumn", seconds=6),
    "garden":    Take("15_room_garden", take_room, "finished den: garden", den="garden", seconds=6),
    "gothic":    Take("16_room_gothic", take_room, "finished den: gothic, at night", den="gothic", hour=21.0, seconds=6),
    "seventies": Take("17_room_seventies", take_room, "finished den: seventies", den="seventies", hour=17.6, seconds=6),
}
