"""Record takes with OBS (via its built-in websocket) instead of ffmpeg.

OBS draws the real cursor correctly, captures the fox's overlay windows, and records two
audio tracks: 1 = everything you'd hear, 2 = Focus Fox's own sound only.

Expects OBS running with Tools -> WebSocket Server Settings -> Enable ticked. The password
is read from OBS's own local config. ensure_setup() switches OBS to the "Focus Fox Trailer"
profile + scene collection (created on first run, see README.md here).
"""
from __future__ import annotations

import json
import os
import shutil
import time
from pathlib import Path

import obsws_python as obs

PROFILE = SCENES = "Focus Fox Trailer"


def client():
    cfg = json.loads(Path(os.path.expandvars(
        r"%APPDATA%\obs-studio\plugin_config\obs-websocket\config.json")).read_text())
    if not cfg.get("server_enabled"):
        raise RuntimeError("OBS websocket is off: Tools -> WebSocket Server Settings -> Enable")
    return obs.ReqClient(host="localhost", port=cfg["server_port"],
                         password=cfg["server_password"], timeout=10)


def ensure_setup(c=None):
    c = c or client()
    if c.get_profile_list().current_profile_name != PROFILE:
        c.set_current_profile(PROFILE)
        time.sleep(1.5)
    if c.get_scene_collection_list().current_scene_collection_name != SCENES:
        c.set_current_scene_collection(SCENES)
        time.sleep(1.5)
    return c


class ObsRecorder:
    def __init__(self):
        self.c = ensure_setup()
        self.target: Path | None = None

    def start(self, out: str | Path):
        self.target = Path(out)
        self.target.parent.mkdir(parents=True, exist_ok=True)
        if self.c.get_record_status().output_active:
            raise RuntimeError("OBS is already recording")
        self.c.start_record()
        for _ in range(40):
            if self.c.get_record_status().output_active:
                break
            time.sleep(0.1)
        else:
            raise RuntimeError("OBS didn't start recording (check for an error dialog in OBS)")
        time.sleep(0.5)

    def stop(self):
        if self.target is None:
            return
        time.sleep(0.4)
        path = Path(self.c.stop_record().output_path)
        for _ in range(100):  # wait for the file to be finalised
            if not self.c.get_record_status().output_active:
                break
            time.sleep(0.1)
        time.sleep(1.0)
        if self.target.exists():  # a reshoot never destroys the take before it
            old = self.target.parent / "previous"
            old.mkdir(exist_ok=True)
            stamp = time.strftime("%Y-%m-%d_%H%M%S", time.localtime(self.target.stat().st_mtime))
            shutil.move(str(self.target), str(old / f"{self.target.stem}_{stamp}{self.target.suffix}"))
        shutil.move(str(path), str(self.target))
        self.target = None
