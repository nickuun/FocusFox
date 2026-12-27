"""Swap the game's save between your real one and a filming den (see dens.py).

    python tools/shoot/save.py use main   # put a filming den in (your save is copied first)
    python tools/shoot/save.py restore    # put your real save back
    python tools/shoot/save.py status

shoot.py does this for you. Your save is copied fresh every time filming starts. If a shoot
dies half way, the marker file stays, so the next run knows the save in place is a filming
one and never copies it over your real one.
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path
import os

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).parent))
from dens import DENS, FOCUS_MIN  # noqa: E402

SAVE = Path(os.environ.get("SHOOT_SAVE") or os.path.expandvars(r"%APPDATA%\Godot\app_userdata\Focus Fox"))
REAL = ROOT / "build/shoot/save-real"
MARKER = ROOT / "build/shoot/filming-save-is-in"
GODOT_CONSOLE = r"C:\Users\Nicholas\Desktop\Dev\Godot_v4.6-stable_win64.exe\Godot_v4.6-stable_win64_console.exe"

SETTINGS = """[fox]

scale=2.0
opacity=1.0
liveliness=1.0
palette="default"
accessory=""
accessory_colourway="original"
art="drawn"

[behaviour]

sit_height={sit}

[pomodoro]

focus=25.0
short=5.0
long=15.0

[audio]

muted=false
volume=0.8
ambience=0.45

[den]

room_pan=0.0
sky="clock"

[ui]

welcome_seen=true
first_tuck_seen=true
first_return_seen=true
first_close_seen=true
"""


def catalog():
    """{find id: {"min", "category"}} in drawer order."""
    text = (ROOT / "src/world/den_catalog.gd").read_text(encoding="utf-8")
    out = {}
    for m in re.finditer(r'^\t\{"id": "([a-z_0-9]+)".*?"unlock_min": (\d+)(.*?)(?=^\t\{"id"|^\])', text, re.S | re.M):
        cat = re.search(r'"category": "(\w+)"', m[3])
        out[m[1]] = {"min": int(m[2]), "category": cat[1] if cat else "comfort"}
    return out


def drawer(den, category):
    """What the drawer's tab lists for this den, in order: the way to find a cell."""
    d = DENS[den]
    mine = set(d["items"]) | set(d.get("owned", []))
    minutes = d.get("focus_min", FOCUS_MIN)
    return [i for i, v in catalog().items() if v["category"] == category and (i in mine or v["min"] <= minutes)]


def den_cfg(den):
    d = DENS[den]
    known = catalog()
    mine = [*d["items"], *d.get("owned", [])]
    missing = [i for i in mine if i not in known]
    if missing:
        sys.exit(f"den '{den}' uses finds that aren't in the catalog: {missing}")
    minutes = d.get("focus_min", FOCUS_MIN)
    # The room's own window, shelves and lamp (min 0) are left for the game to put out.
    owned = [i for i, v in known.items() if i in mine or 0 < v["min"] <= minutes]
    lines = ["[meta]", "", "layout_version=3", "", "[room]", "", f'wall="{d["wall"]}"', f'floor="{d["floor"]}"',
             "", "[pos]", ""]
    lines += [f"{i}=Vector2({x}, {y})" for i, (x, y) in d["items"].items()]
    lines += ["", "[earned]", ""] + [f"{i}=true" for i in owned]
    lines += ["", "[placed]", ""] + [f"{i}={'true' if i in d['items'] else 'false'}" for i in owned]
    lines += ["", "[depth]", ""] + [f"{i}={y}" for i, (_x, y) in d["items"].items() if y > 380]
    return "\n".join(lines) + "\n"


# Still to earn, so the journal's page isn't finished. Everything else counts as earned
# already, or its pop-up would slide in over a take.
NOT_YET = {"legend_of_the_little_fox", "deep_work_denizen", "marathon_nap_supervisor",
           "monthly_den_guest", "certified_fox_friend"}


def achievements_cfg():
    text = (ROOT / "src/world/achievement_store.gd").read_text(encoding="utf-8")
    ids = re.findall(r'^\t"([a-z_0-9]+)":\s*\{ "label"', text, re.M)
    return "[earned]\n\n" + "".join(f"{i}=true\n" for i in ids if i not in NOT_YET)


def backup_real():
    if MARKER.exists():
        return
    if REAL.exists():
        shutil.rmtree(REAL)
    REAL.mkdir(parents=True)
    for p in SAVE.glob("*.cfg*"):
        shutil.copy2(p, REAL / p.name)
    MARKER.write_text("save.py restore puts the real save back and removes this\n")


def use(den="main", seed=True):
    backup_real()
    SAVE.mkdir(parents=True, exist_ok=True)
    if seed:
        r = subprocess.run([GODOT_CONSOLE, "--headless", "-s", "tools/seed_history.gd", "--path", str(ROOT),
                            "--", "--focus-min", str(DENS[den].get("focus_min", FOCUS_MIN))],
                           cwd=ROOT, capture_output=True, timeout=60)
        if r.returncode:
            sys.exit("couldn't write the filming history:\n" + r.stdout.decode(errors="replace")[-800:])
    (SAVE / "focus_fox_den.cfg").write_text(den_cfg(den), encoding="utf-8")
    (SAVE / "focus_fox_achievements.cfg").write_text(achievements_cfg(), encoding="utf-8")
    (SAVE / "focus_fox.cfg").write_text(SETTINGS.format(sit=114.0), encoding="utf-8")
    print("filming den in:", den)


def restore():
    if not MARKER.exists():
        print("nothing to restore: your own save is in place")
        return
    for p in SAVE.glob("*.cfg*"):
        p.unlink()
    for p in REAL.iterdir():
        shutil.copy2(p, SAVE / p.name)
    MARKER.unlink()
    print("your real save is back")


def status():
    print("a FILMING save is in; `save.py restore` puts yours back" if MARKER.exists() else "your own save is in place")


if __name__ == "__main__":
    cmd, *rest = sys.argv[1:] or ["status"]
    {"use": use, "restore": restore, "status": status}[cmd](*rest)
