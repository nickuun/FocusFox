"""Swap the game's save between your real one and the filming fixture.

    python tools/shoot/save.py snapshot   # current save's den + settings become the fixture
    python tools/shoot/save.py use        # install the fixture (backs up your real save first)
    python tools/shoot/save.py restore    # put your real save back
    python tools/shoot/save.py status

The fixture keeps the den layout, fox settings, UI flags and achievements. Focus history
isn't kept: `use` reseeds it fresh (tools/seed_history.gd, 500 min) so the journal's
trail and "today" are always current on shoot day.
"""
import filecmp
import shutil
import subprocess
import sys
from pathlib import Path
import os

ROOT = Path(__file__).resolve().parents[2]
SAVE = Path(os.path.expandvars(r"%APPDATA%\Godot\app_userdata\Focus Fox"))
REAL = ROOT / "build/shoot/save-backup"     # your real save, never overwritten once taken
FIXTURE = Path(__file__).parent / "fixture"
KEEP = ["focus_fox.cfg", "focus_fox_den.cfg", "focus_fox_achievements.cfg"]
GODOT_CONSOLE = r"C:\Users\Nicholas\Desktop\Dev\Godot_v4.6-stable_win64.exe\Godot_v4.6-stable_win64_console.exe"


def snapshot():
    FIXTURE.mkdir(exist_ok=True)
    for name in KEEP:
        if (SAVE / name).exists():
            shutil.copy2(SAVE / name, FIXTURE / name)
    print("fixture saved:", ", ".join(p.name for p in FIXTURE.iterdir()))


def backup_real():
    if REAL.exists() and any(REAL.iterdir()):
        return
    REAL.mkdir(parents=True, exist_ok=True)
    for p in SAVE.glob("*.cfg*"):
        shutil.copy2(p, REAL / p.name)
    print("real save backed up to", REAL)


def use():
    if not FIXTURE.exists():
        sys.exit("no fixture yet: decorate the den, then run `save.py snapshot`")
    backup_real()
    subprocess.run([GODOT_CONSOLE, "--headless", "-s", "tools/seed_history.gd", "--path", str(ROOT),
                    "--", "--focus-min", "500"], cwd=ROOT, capture_output=True, timeout=120)
    for name in KEEP:
        if (FIXTURE / name).exists():
            shutil.copy2(FIXTURE / name, SAVE / name)
    print("fixture installed")


def restore():
    if not REAL.exists():
        sys.exit("no real-save backup found; nothing to restore")
    for p in SAVE.glob("*.cfg*"):
        p.unlink()
    for p in REAL.iterdir():
        shutil.copy2(p, SAVE / p.name)
    print("real save restored")


def status():
    def same(a, b):
        return all((a / n).exists() and (b / n).exists() and filecmp.cmp(a / n, b / n, shallow=False) for n in KEEP)
    if REAL.exists() and same(SAVE, REAL):
        print("current save: your REAL save")
    elif FIXTURE.exists() and same(SAVE, FIXTURE):
        print("current save: the filming FIXTURE")
    else:
        print("current save: something else (staged / being decorated)")
    print("real backup:", "present" if REAL.exists() else "MISSING", "| fixture:", "present" if FIXTURE.exists() else "none yet")


if __name__ == "__main__":
    {"snapshot": snapshot, "use": use, "restore": restore, "status": status}[sys.argv[1]]()
