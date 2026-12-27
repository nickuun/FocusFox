"""Shoot trailer footage on the real desktop, the same way every time.

    python tools/shoot/shoot.py                 # a numbered menu
    python tools/shoot/shoot.py all             # everything, in order
    python tools/shoot/shoot.py desktop break   # just these scenes
    python tools/shoot/shoot.py --list          # what the scenes are
    python tools/shoot/shoot.py --test          # 3 seconds of OBS, nothing touched

Hands off the mouse and keyboard while it runs: moving the mouse stops the shoot. A scene
that goes wrong is skipped and listed at the end, and a reshoot moves the old clip to
raw/previous rather than deleting it. Afterwards the game is closed, your windows and
desktop icons come back, and so does your own save.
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
from drive import Abort, Driver, HandsOn  # noqa: E402
from obs_rec import ObsRecorder  # noqa: E402
from takes import OUT, TAKES, Game, take_launch, wait_for_launcher  # noqa: E402

PER_SCENE = 18  # opening the game, the splash and swapping the den, off camera


def estimate(names):
    return sum(TAKES[n].seconds + PER_SCENE for n in names) / 60 + 0.3


def listing():
    for i, (n, t) in enumerate(TAKES.items(), 1):
        print(f"  {i:2}  {n:10} {t.what}  (~{t.seconds}s){'' if (OUT / f'{t.file}.mp4').exists() else '  [not shot]'}")


def ask():
    listing()
    print("\nType numbers or names with spaces between (e.g. 5 8), or 'all'. Enter to quit.")
    return input("> ").split()


def pick(words):
    names = list(TAKES)
    if "all" in words:
        return names
    out = []
    for w in words:
        n = names[int(w) - 1] if w.isdigit() and 0 < int(w) <= len(names) else w
        if n not in TAKES:
            sys.exit(f"no scene called '{w}'; see --list")
        out.append(n)
    return out


def test():
    r = ObsRecorder()
    r.start(OUT / "_test.mp4")
    time.sleep(3)
    r.stop()
    print("OBS recorded:", OUT / "_test.mp4")


def shoot(names):
    failed, stopped = {}, None
    game, d = Game(), None
    try:
        dress.up()
        d = Driver({os.getpid()}, fake_cursor=False)
        d.recorder = ObsRecorder()
        d.hop_hwnd = dress.stage_hwnd("notes")
        for i, n in enumerate(names, 1):
            t = TAKES[n]
            print(f"[{i}/{len(names)}] {n}: {t.what}", flush=True)
            try:
                game.stop()
                save.use(t.den)
                if t.fn is not take_launch:  # that one opens the game on camera
                    game.start(t.speed, t.hour)
                    d.allowed = {os.getpid(), game.pid}
                    wait_for_launcher(d)
                    d.hold(1.5)  # the end of the splash
                watch = dress.Intruders(lambda: game.pid)
                try:
                    t.fn(d, game, t.file)
                finally:
                    intruder = watch.stop()
                if intruder:
                    failed[n] = f"another window opened over it: {intruder}"
                    print("  SPOILT:", failed[n], flush=True)
            except HandsOn as e:
                stopped = str(e)
                failed.update({m: "not reached" for m in names[i:]})
                failed[n] = "stopped"
                break
            except Exception as e:  # noqa: BLE001  one bad scene shouldn't cost the rest
                failed[n] = str(e) or type(e).__name__
                print("  SKIPPED:", failed[n], flush=True)
            finally:
                if d.recorder.target:  # a take that died while the camera was rolling
                    keep, d.recorder.target = d.recorder.target, OUT / "failed" / f"{t.file}.mp4"
                    try:
                        d.recorder.stop()
                    except Exception as e:  # noqa: BLE001
                        print("  OBS wouldn't stop cleanly:", e, "- check", keep)
    finally:
        game.stop()
        dress.down()
        save.restore()
    if stopped:
        print("\nSTOPPED:", stopped)
    print(f"\n{len(names) - len(failed)} of {len(names)} scenes shot, in {OUT}")
    if failed:
        for n, why in failed.items():
            print(f"  {n}: {why}")
        print("Shoot those again with:  python tools/shoot/shoot.py", " ".join(failed))
    return not failed


def main(args):
    if "--list" in args:
        return listing()
    if "--test" in args:
        return test()
    names = pick([a for a in args if not a.startswith("--")] or ask())
    if not names:
        return
    problems, notes = preflight.checks()
    for p in problems:
        print("  [fix]  ", p)
    for n in notes:
        print("  [check]", n)
    if problems:
        sys.exit("Fix the above first.")
    print(f"\n{len(names)} scene(s), about {max(1, round(estimate(names)))} minutes. Hands off the mouse and keyboard.")
    for s in range(5, 0, -1):
        print(f"  starting in {s}...", flush=True)
        time.sleep(1)
    sys.exit(0 if shoot(names) else 1)


if __name__ == "__main__":
    main(sys.argv[1:])
