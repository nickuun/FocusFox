"""Shoot trailer footage on the real desktop, the same way every time.

    python tools/shoot/shoot.py                 # every take, in order
    python tools/shoot/shoot.py desktop break   # just these
    python tools/shoot/shoot.py --dry-run       # preflight + dress + 5s OBS test, no game, no input
    python tools/shoot/shoot.py --force ...     # shoot despite preflight problems

Hands off the mouse while it runs: the driver aborts if the cursor moves under it.
Order of events: preflight -> filming save in -> desktop dressed -> takes -> everything
put back (game closed, stage cleared, your windows restored, your real save restored).
"""
import os
import sys
import time
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
import dress  # noqa: E402
import preflight  # noqa: E402
import save  # noqa: E402
from drive import Abort, Driver  # noqa: E402
from obs_rec import ObsRecorder  # noqa: E402
from takes import OUT, TAKES, Game, wait_for_launcher  # noqa: E402


def main(args):
    force, dry = "--force" in args, "--dry-run" in args
    names = [a for a in args if not a.startswith("--")] or list(TAKES)
    unknown = [n for n in names if n not in TAKES]
    if unknown:
        sys.exit(f"unknown take(s): {unknown}; choose from {list(TAKES)}")

    problems, notes = preflight.checks()
    for p in problems:
        print("  [fix]  ", p)
    for n in notes:
        print("  [check]", n)
    if dry:
        problems = [p for p in problems if "filming save" not in p and "desktop icons" not in p]
    if problems and not force:
        sys.exit("preflight failed; fix the above or pass --force")

    game, d = Game(), None
    if not dry:
        save.use()
    dress.up()
    try:
        d = Driver({os.getpid()}, fake_cursor=False)
        d.recorder = ObsRecorder()
        d.hop_hwnd = dress.stage_hwnd("notes")
        if dry:
            d.record(OUT / "_dry_run.mp4")
            time.sleep(5)
            d.stop()
            print("dry run recorded:", OUT / "_dry_run.mp4")
            return
        for n in names:
            file, speed, fn = TAKES[n]
            if fn.__name__ != "take_launch" and (game.proc is None or game.speed != speed):
                game.start(speed)
                d.allowed.add(game.pid)
                wait_for_launcher(d)
                time.sleep(6)  # splash
            print(f"take {n} -> {file}.mp4")
            fn(d, game, file)
            d.allowed.add(game.pid)
    except Abort as e:
        print("ABORTED:", e)
    finally:
        try:
            if d and d.recorder and d.recorder.target:
                d.recorder.stop()
        except Exception:  # noqa: BLE001
            pass
        game.stop()
        dress.down()
        if not dry:
            save.restore()
    print("footage in", OUT)


if __name__ == "__main__":
    main(sys.argv[1:])
