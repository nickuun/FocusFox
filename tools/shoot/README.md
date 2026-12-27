# Trailer footage shoot

Scripted, repeatable footage of Focus Fox on the real desktop, recorded by OBS. Every scene
starts from a freshly opened game with its own den and time of day, so any one can be shot
again by itself and come out the same.

## Shooting
Double-click **`Shoot trailer.bat`** and pick scenes by number, or:

    python tools/shoot/shoot.py all             # everything, about 13 minutes
    python tools/shoot/shoot.py break focus     # just these
    python tools/shoot/shoot.py --list          # the scenes

OBS has to be open. Then hands off the mouse and keyboard: moving the mouse stops the shoot.

- Clips land in `~/Videos/Focus Fox trailer footage/raw/`. A reshoot moves the old clip to
  `raw/previous/`, it never deletes it. A scene that broke half way is in `raw/failed/`.
- A scene that goes wrong is skipped, and the command to shoot it again is printed at the end.
- Your windows are minimised and desktop icons hidden while it runs, then put back. So is
  your own save. If a shoot is killed part way: `python tools/shoot/save.py restore` and
  `python tools/shoot/dress.py down`.

## Changing things
- `dens.py`: the rooms we film, with their furniture, wallpaper and floor.
- `takes.py`: what happens in each scene, in launcher design coordinates (960x540).
- `scene.json` + `pages/`: the windows on the desktop (Chrome, throwaway profile). The notes
  page types itself. The video window plays
  `~/Videos/Focus Fox trailer footage/desktop-video.mp4` if it exists, otherwise the `youtube`
  id. Only use a video you have the rights to show.

## Under the hood
- `drive.py`: smooth mouse driver; only clicks the game's own windows.
- `save.py`: your save <-> a filming den. `dress.py`: the stage. `obs_rec.py`: OBS over its
  websocket, using the "Focus Fox Trailer" profile and scenes (2560x1600, 60fps; audio track
  1 = everything, track 2 = the game only). Needs `pip install obsws-python pillow`.
- `make_backdrop.py` / `backdrop.py` / `session.py`: the older, fully fake desktop.

The game flags these use, `--clock-speed`, `--sky-hour`, `--room-fox` and `--no-steam`, and the F9 key that
runs a fast day, are for debug builds only.
