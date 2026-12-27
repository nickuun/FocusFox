"""Set the stage on your real desktop: minimise everything, then open the scene.json windows.

    python tools/shoot/dress.py up      # minimise all, open + place the windows
    python tools/shoot/dress.py down    # close them, un-minimise your windows
"""
import ctypes
import ctypes.wintypes as W
import functools
import http.server
import json
import subprocess
import sys
import threading
import time
import urllib.parse
from pathlib import Path

ctypes.windll.shcore.SetProcessDpiAwareness(2)
user32 = ctypes.windll.user32
HERE = Path(__file__).parent
ROOT = HERE.parents[1]
PROFILE = ROOT / "build/shoot/chrome-profile"
VIDEO_FILE = Path.home() / "Videos/Focus Fox trailer footage/desktop-video.mp4"
ICONS_HIDDEN = ROOT / "build/shoot/icons-hidden"
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"


def scene():
    return json.loads((HERE / "scene.json").read_text(encoding="utf-8"))


def windows_by_title():
    out = {}

    @ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
    def cb(hwnd, _):
        if user32.IsWindowVisible(hwnd):
            buf = ctypes.create_unicode_buffer(256)
            user32.GetWindowTextW(hwnd, buf, 256)
            out.setdefault(buf.value, hwnd)
        return True

    user32.EnumWindows(cb, 0)
    return out


class Intruders:
    """Notices any window that opens during a take and isn't ours, e.g. another app starting."""

    def __init__(self, game_pid):
        self.game_pid = game_pid
        self.known = set(self._big())
        self.seen = None
        self._done = threading.Event()
        threading.Thread(target=self._watch, daemon=True).start()

    def _big(self):
        out = {}

        @ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
        def cb(hwnd, _):
            r, pid, cloaked = W.RECT(), W.DWORD(), W.DWORD()
            user32.GetWindowRect(hwnd, ctypes.byref(r))
            user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            ctypes.windll.dwmapi.DwmGetWindowAttribute(W.HWND(hwnd), 14, ctypes.byref(cloaked), 4)
            on_screen = r.left < 2560 and r.right > 0 and r.top < 1600 and r.bottom > 0
            if (user32.IsWindowVisible(hwnd) and not user32.IsIconic(hwnd) and not cloaked.value and on_screen
                    and r.right - r.left > 250 and r.bottom - r.top > 120 and pid.value != self.game_pid()):
                buf = ctypes.create_unicode_buffer(256)
                user32.GetWindowTextW(hwnd, buf, 256)
                if buf.value and buf.value != "FocusFoxOverlay":  # the fox herself, once flagged by mistake
                    out[hwnd] = buf.value
            return True

        user32.EnumWindows(cb, 0)
        return out

    def _watch(self):
        while not self._done.wait(0.5):
            new = [t for h, t in self._big().items() if h not in self.known]
            if new:
                self.seen = new[0]
                return

    def stop(self):
        self._done.set()
        return self.seen


def shell(method):
    subprocess.run(["powershell", "-NoProfile", "-Command", f"(New-Object -ComObject Shell.Application).{method}()"])


def _icons():
    """The desktop's icon list window, and the window that takes its show/hide command."""
    user32.FindWindowExW.restype = W.HWND
    user32.FindWindowExW.argtypes = [W.HWND, W.HWND, W.LPCWSTR, W.LPCWSTR]
    tops = [user32.FindWindowExW(None, None, "Progman", None)]
    w = None
    while w := user32.FindWindowExW(None, w, "WorkerW", None):
        tops.append(w)
    for top in tops:
        view = user32.FindWindowExW(top, None, "SHELLDLL_DefView", None) if top else None
        if view:
            return user32.FindWindowExW(view, None, "SysListView32", None), view
    return None, None


def icons_visible():
    items, _ = _icons()
    return bool(items and user32.IsWindowVisible(items))


def toggle_icons():
    """The same thing as right-click the desktop -> View -> Show desktop icons."""
    _, view = _icons()
    if view:
        user32.SendMessageW(W.HWND(view), 0x0111, 0x7402, 0)


def video_url(s):
    """The video window's page: VIDEO_FILE if it's there, otherwise scene.json's YouTube id."""
    start = s.get("video_start", 0)
    if VIDEO_FILE.exists():
        page = (HERE / "pages/video.html").resolve().as_uri()
        return f"{page}?file={urllib.parse.quote(VIDEO_FILE.resolve().as_uri(), safe='')}&start={start}"
    if s.get("youtube"):
        return f"http://127.0.0.1:{serve()}/video.html?v={s['youtube']}&start={start}"
    return None


def serve():
    """Serve pages/ to this computer only, for as long as the shoot runs. Returns the port."""
    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *_a):
            pass

    server = http.server.ThreadingHTTPServer(
        ("127.0.0.1", 0), functools.partial(Quiet, directory=str(HERE / "pages")))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server.server_address[1]


def up():
    s = scene()
    if icons_visible():
        toggle_icons()
        ICONS_HIDDEN.parent.mkdir(parents=True, exist_ok=True)
        ICONS_HIDDEN.write_text("dress.py down shows the desktop icons again\n")
    shell("MinimizeAll")
    time.sleep(0.8)
    wanted = []
    for w in s["windows"]:
        if w.get("youtube"):
            url = video_url(s)
            if not url:
                continue
        else:
            url = (HERE / w["page"]).resolve().as_uri()
        subprocess.Popen([CHROME, f"--user-data-dir={PROFILE}", f"--app={url}", "--no-first-run",
                          "--no-default-browser-check", "--disable-features=Translate,TranslateUI",
                          "--autoplay-policy=no-user-gesture-required"])
        wanted.append(w)
        time.sleep(1.2)
    time.sleep(2.0)
    found = windows_by_title()
    for w in wanted:
        hwnd = next((h for t, h in found.items() if t.startswith(w["title"])), None)
        if not hwnd:
            print("couldn't find window", w["title"])
            continue
        x, y, cw, ch = w["rect"]
        user32.ShowWindow(hwnd, 9)  # restore
        user32.SetWindowPos(hwnd, 0, x, y, cw, ch, 0x0040)
    time.sleep(7.0)  # the video starts with its title and buttons over it; let them fade
    print("stage set")


def chrome_pids():
    out = subprocess.run(["powershell", "-NoProfile", "-Command",
                          "Get-CimInstance Win32_Process -Filter \"Name='chrome.exe'\" | "
                          "Where-Object { $_.CommandLine -like '*build\\shoot\\chrome-profile*' -or "
                          "$_.CommandLine -like '*build/shoot/chrome-profile*' } | "
                          "ForEach-Object { $_.ProcessId }"], capture_output=True, text=True).stdout
    return [int(p) for p in out.split()]


def stage_hwnd(name="notes"):
    """A dressing window to hand focus to (so the launcher can be un-tucked by focus)."""
    w = next(w for w in scene()["windows"] if w["name"] == name)
    return next((h for t, h in windows_by_title().items() if t.startswith(w["title"])), None)


def down():
    for pid in chrome_pids():  # only the throwaway profile's Chrome, never yours
        subprocess.run(["taskkill", "/PID", str(pid), "/F"], capture_output=True)
    time.sleep(0.5)
    if ICONS_HIDDEN.exists():
        if not icons_visible():
            toggle_icons()
        ICONS_HIDDEN.unlink()
    shell("UndoMinimizeALL")
    print("stage cleared")


if __name__ == "__main__":
    {"up": up, "down": down}[sys.argv[1]]()
