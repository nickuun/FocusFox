"""Build the fox's accessories: crop them, bake their colourways, track every clip.

Reads tools/fox_accessories.json. Writes, under assets/fox/accessories/:

    <id>/<colourway>.png   each accessory cropped to its own pixels, once per colourway
    accessories.json       what FoxV2 needs at runtime: each accessory's region, its
                           origin in the reference frame, and per clip, per frame, where
                           the head and neck are (or null where the accessory hides)

--- Tracking ------------------------------------------------------------------

An accessory is drawn once, on the reference frame (idle_02/001.png). For every frame of
every clip, the reference's head (or neck) region is searched for, by sliding it over the
frame and comparing simplified colours: outline, orange, brown, white. The best
position's offset from the reference is where the accessory goes on that frame. Where
even the best position disagrees on more than max_mismatch of its pixels, the head has
turned or the fox has curled up, and the accessory hides for that frame rather than
floating somewhere wrong.

The search is a cross-correlation done with FFTs, one per colour class, so the whole set
(some 650 frames) takes a few minutes rather than the better part of an hour.

Also writes build/fox_accessories/tracking_sheet.png (not shipped): every clip, every
other frame, wearing the beanie and the scarf, for checking the tracking by eye.

Usage: python tools/fox_accessory_import.py
"""

from __future__ import annotations

import colorsys
import json
import os
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "tools/fox_accessories.json"
CLIPS = ROOT / "assets/fox/animations/v2"


def classes(rgba: np.ndarray) -> np.ndarray:
    """0 empty, 1 outline/dark, 2 orange, 3 brown, 4 white/grey."""
    rgb = rgba[..., :3].astype(int)
    lum = rgb.mean(-1)
    sat = rgb.max(-1) - rgb.min(-1)
    opaque = rgba[..., 3] > 0
    c = np.zeros(rgba.shape[:2], np.int8)
    c[opaque & (lum < 90)] = 1
    c[opaque & (sat > 60) & (lum >= 90)] = 2
    c[opaque & (sat > 40) & (lum < 90) & (rgb[..., 0] > 120)] = 3
    c[opaque & (sat <= 60) & (lum >= 150)] = 4
    return c


def correlate(frame: np.ndarray, tmpl: np.ndarray) -> np.ndarray:
    """out[y, x] = sum(frame[y:y+h, x:x+w] * tmpl), for every valid placement."""
    H, W = frame.shape
    h, w = tmpl.shape
    shape = (H + h, W + w)
    f = np.fft.rfft2(frame, shape)
    t = np.fft.rfft2(tmpl[::-1, ::-1], shape)
    full = np.fft.irfft2(f * t, shape)
    return np.rint(full[h - 1:H, w - 1:W])


def track(frame_c: np.ndarray, tmpl_c: np.ndarray, pad: int) -> tuple[float, int, int]:
    """Best placement of the template in the frame: (mismatch, x, y) in frame pixels."""
    frame_c = np.pad(frame_c, pad)
    t_on = (tmpl_c > 0).astype(float)
    f_on = (frame_c > 0).astype(float)
    both = correlate(f_on, t_on)
    f_count = correlate(f_on, np.ones_like(t_on))
    union = t_on.sum() + f_count - both
    agree = np.zeros_like(both)
    for k in range(1, 5):
        agree += correlate((frame_c == k).astype(float), (tmpl_c == k).astype(float))
    err = (union - agree) / np.maximum(union, 1.0)
    y, x = np.unravel_index(np.argmin(err), err.shape)
    return float(err[y, x]), int(x) - pad, int(y) - pad


def recolour(rgba: np.ndarray, way: dict) -> np.ndarray:
    if "hue" not in way:
        return rgba.copy()
    out = rgba.copy()
    for y, x in zip(*np.nonzero(rgba[..., 3])):
        r, g, b = (rgba[y, x, :3] / 255.0).tolist()
        h, s, v = colorsys.rgb_to_hsv(r, g, b)
        if s < 0.25 or v < 0.2:
            continue  # outline and whites keep their colour
        s = min(1.0, s * float(way.get("sat", 1.0)))
        v = min(1.0, v * float(way.get("val", 1.0)))
        out[y, x, :3] = np.round(np.array(colorsys.hsv_to_rgb(float(way["hue"]) / 360.0, s, v)) * 255)
    return out


def steady(rows: list, min_run: int) -> list:
    """Hide short shown stretches, then fill short hidden gaps between shown frames.

    A hidden gap is filled with the nearer shown neighbour's position, which is close
    enough over a frame or three and better than the accessory blinking off and on.
    """
    def runs(flags):
        out, start = [], 0
        for i in range(1, len(flags) + 1):
            if i == len(flags) or flags[i] != flags[start]:
                out.append((start, i, flags[start]))
                start = i
        return out
    rows = list(rows)
    for start, end, on in runs([r is not None for r in rows]):
        if on and end - start < min_run:
            rows[start:end] = [None] * (end - start)
    for start, end, on in runs([r is not None for r in rows]):
        if not on and end - start < min_run and start > 0 and end < len(rows):
            for i in range(start, end):
                rows[i] = rows[start - 1] if i - start < end - i else rows[end]
    return rows


def hold(rows: list) -> list:
    """All or nothing for a loop: fill every gap from the nearest matched frame."""
    shown = [i for i, r in enumerate(rows) if r is not None]
    if len(shown) * 4 < len(rows):
        return [None] * len(rows)
    n = len(rows)
    # Loops wrap, so distance is measured round the loop.
    return [rows[min(shown, key=lambda j: min(abs(i - j), n - abs(i - j)))] for i in range(n)]


def clip_frames(clip: str) -> list[Path]:
    folder = CLIPS / clip
    return sorted(p for p in folder.glob("*.png") if p.stem.isdigit())


def main() -> None:
    spec = json.loads(MANIFEST.read_text(encoding="utf-8"))
    src = ROOT / spec["source_dir"]
    out = ROOT / spec["out_dir"]
    kx, ky = spec["key_offset"]
    ref = classes(np.asarray(Image.open(ROOT / spec["reference"]).convert("RGBA")))

    runtime = {"accessories": {}, "colourways": [], "tracks": {}}
    for way in spec["colourways"]:
        runtime["colourways"].append({"id": way["id"], "label": way["label"]})

    for acc in spec["accessories"]:
        art = np.asarray(Image.open(src / f"{acc['id']}.png").convert("RGBA"))
        ys, xs = np.nonzero(art[..., 3])
        x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        crop = art[y0:y1, x0:x1]
        (out / acc["id"]).mkdir(parents=True, exist_ok=True)
        for way in spec["colourways"]:
            Image.fromarray(recolour(crop, way), "RGBA").save(out / acc["id"] / f"{way['id']}.png")
        runtime["accessories"][acc["id"]] = {
            "label": acc["label"], "region": acc["region"],
            "origin": [int(x0 - kx), int(y0 - ky)], "size": [int(x1 - x0), int(y1 - y0)],
        }
        print(f"  {acc['id']:14s} {x1 - x0:3d}x{y1 - y0:<3d} at {x0 - kx:4d},{y0 - ky:<4d} {acc['region']}")

    clips = sorted(d.name for d in CLIPS.iterdir() if d.is_dir() and clip_frames(d.name))
    shown = {name: 0 for name in spec["regions"]}
    total = 0
    for clip in clips:
        runtime["tracks"][clip] = {}
        frames = [classes(np.asarray(Image.open(p).convert("RGBA"))) for p in clip_frames(clip)]
        total += len(frames)
        for name, region in spec["regions"].items():
            bx0, by0, bx1, by1 = region["box"]
            tmpl = ref[by0:by1, bx0:bx1]
            limit = float(spec.get("clip_max_mismatch", {}).get(clip, region["max_mismatch"]))
            rows = []
            for fc in frames:
                err, x, y = track(fc, tmpl, pad=max(tmpl.shape))
                rows.append([x - bx0, y - by0] if err <= limit else None)
            if clip in spec.get("hold_clips", []):
                rows = hold(rows)
            else:
                rows = steady(rows, int(spec.get("min_run", 1)))
            shown[name] += sum(1 for r in rows if r)
            runtime["tracks"][clip][name] = rows
        heads = "".join("#" if r else "." for r in runtime["tracks"][clip]["head"])
        print(f"  {clip:16s} head {heads}")
    for name, n in shown.items():
        print(f"  {name}: shown on {n} of {total} frames")

    (out / "accessories.json").write_text(json.dumps(runtime, separators=(",", ":")) + "\n", encoding="utf-8")
    write_sheet(out, runtime, clips, spec)
    print(f"Wrote {out / 'accessories.json'}; tracking sheet in build/fox_accessories/")


def write_sheet(out: Path, runtime: dict, clips: list[str], spec: dict) -> None:
    """Every clip, every other frame, wearing the beanie and the scarf, for checking."""
    hat = runtime["accessories"]["beanie"]
    scarf = runtime["accessories"]["scarf"]
    hat_img = Image.open(out / "beanie/original.png")
    scarf_img = Image.open(out / "scarf/original.png")
    cell = 150
    cols = 14
    sheet = Image.new("RGBA", (cell * cols, cell * len(clips)), (58, 68, 88, 255))
    for row, clip in enumerate(clips):
        for col, path in enumerate(clip_frames(clip)[::2][:cols]):
            i = col * 2
            frame = Image.open(path).convert("RGBA")
            for acc, img in ((scarf, scarf_img), (hat, hat_img)):
                at = runtime["tracks"][clip][acc["region"]][i]
                if at:
                    layer = Image.new("RGBA", frame.size)
                    layer.paste(img, (acc["origin"][0] + at[0], acc["origin"][1] + at[1]), img)
                    frame.alpha_composite(layer)
            frame.thumbnail((cell, cell))
            sheet.alpha_composite(frame, (col * cell, row * cell))
    (ROOT / "build/fox_accessories").mkdir(parents=True, exist_ok=True)
    sheet.save(ROOT / "build/fox_accessories/tracking_sheet.png")


if __name__ == "__main__":
    main()
