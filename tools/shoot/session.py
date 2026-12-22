"""Start/stop the filming setup: backdrop + game (debug build, so --clock-speed works).

    python tools/shoot/session.py start [--clock-speed 1]
    python tools/shoot/session.py stop
PIDs go to build/shoot/pids.txt so drive scripts can whitelist them.
"""
import subprocess, sys, time, json, os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = r"C:\Users\Nicholas\Desktop\Dev\Godot_v4.6-stable_win64.exe\Godot_v4.6-stable_win64.exe"
PIDS = ROOT / "build/shoot/pids.json"


def start(speed):
    bd = subprocess.Popen([sys.executable, str(ROOT / "tools/shoot/backdrop.py"), str(ROOT / "build/shoot/backdrop.png")])
    time.sleep(1.5)
    game = subprocess.Popen([GODOT, "--path", str(ROOT), "--", f"--clock-speed={speed}", "--no-steam"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    PIDS.write_text(json.dumps({"backdrop": bd.pid, "game": game.pid}))
    print(PIDS.read_text())


def stop():
    if not PIDS.exists():
        return
    for name, pid in json.loads(PIDS.read_text()).items():
        subprocess.run(["taskkill", "/PID", str(pid), "/F"], capture_output=True)
        print("stopped", name, pid)
    PIDS.unlink()


if __name__ == "__main__":
    if sys.argv[1] == "start":
        start(sys.argv[sys.argv.index("--clock-speed") + 1] if "--clock-speed" in sys.argv else "1")
    else:
        stop()
