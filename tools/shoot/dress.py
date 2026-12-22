"""Set the stage on your real desktop: minimise everything, then open the scene.json windows.

    python tools/shoot/dress.py up      # minimise all, open + place the windows
    python tools/shoot/dress.py down    # close them, un-minimise your windows
"""
import ctypes
import ctypes.wintypes as W
import json
import subprocess
import sys
import time
from pathlib import Path

ctypes.windll.shcore.SetProcessDpiAwareness(2)
user32 = ctypes.windll.user32
HERE = Path(__file__).parent
ROOT = HERE.parents[1]
PROFILE = ROOT / "build/shoot/chrome-profile"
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


def shell(method):
    subprocess.run(["powershell", "-NoProfile", "-Command", f"(New-Object -ComObject Shell.Application).{method}()"])


def up():
    s = scene()
    shell("MinimizeAll")
    time.sleep(0.8)
    wanted = []
    for w in s["windows"]:
        if w.get("youtube"):
            if not s.get("youtube"):
                continue
            vid = s["youtube"]
            url = (f"https://www.youtube-nocookie.com/embed/{vid}?autoplay=1&mute=1&loop=1"
                   f"&playlist={vid}&controls=0&modestbranding=1&rel=0")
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
    shell("UndoMinimizeALL")
    print("stage cleared")


if __name__ == "__main__":
    {"up": up, "down": down}[sys.argv[1]]()
