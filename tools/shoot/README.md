# Trailer footage shoot

Scripted, repeatable footage of Focus Fox on the real desktop, recorded by OBS.
Hands off the mouse while it runs: it aborts the moment the cursor moves under it.

## Once
- OBS: Tools -> WebSocket Server Settings -> Enable (already done on this machine).
  The "Focus Fox Trailer" profile + scene collection (2560x1600, 60fps, NVENC CQP 16,
  track 1 = everything, track 2 = the game only, Windows Graphics Capture) was created
  by script on 2026-11-29; the scripts switch OBS to it. Your "Untitled" ones are untouched.
- `pip install obsws-python pillow`
- Decorate the den by hand (launch the game normally while the filming save is in), then
  `python tools/shoot/save.py snapshot`. That layout is what every shoot starts from.

## Each shoot
1. Quit Discord, Slack, Teams, Steam etc., hide desktop icons, turn on Do Not Disturb.
2. `python tools/shoot/preflight.py` until it says ready.
3. `python tools/shoot/shoot.py` (all takes) or `python tools/shoot/shoot.py desktop break`.
Footage lands in `~/Videos/Focus Fox trailer footage/raw/`. Your real save and windows are
put back afterwards.

## Files
- `takes.py`: the takes, in launcher design coordinates (960x540). Edit here to change a shot.
- `scene.json` + `pages/`: what's on the desktop (Chrome app windows from a throwaway
  profile). Set `youtube` to a video id you have the rights to show.
- `drive.py`: smooth mouse driver with guards (only clicks the game's own windows).
- `save.py`: real save <-> filming fixture. `dress.py`: stage up/down. `obs_rec.py`: OBS.
- `make_backdrop.py` / `backdrop.py` / `session.py`: the older fully fake desktop, kept
  for when you want footage with nothing of yours on screen at all.

The game flags these use, `--clock-speed=N` and `--no-steam`, only work in debug builds.
