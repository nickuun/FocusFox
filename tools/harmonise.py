"""Bring the den's art to one look, with the fox as the standard. See context/den-art-style.md.

    python tools/harmonise.py            # do whatever hasn't been done yet
    python tools/harmonise.py --check    # only list it; exit code 1 if there is any
    python tools/harmonise.py --redo     # do everything again from the originals

The importers run this when they finish. It works on the files the game loads, in place:

  - walls, floors and the _2x fixtures go onto the fox's pixel grid (2x2 blocks);
  - faint painted texture is flattened, and a find's colours cut to 20, plus up to 8 small
    accents, before its edge;
  - standing and hanging finds get a dark one-pixel edge, inside their outline, so no
    picture changes size. Rugs lie flat and swaying plant parts overlap, so they don't.

A find's views, or an animation's frames, share one palette so nothing flickers.

tools/harmonised.json remembers each finished file, and the git blob of its original, so
nothing is done twice and --redo can start from the untouched art.
"""
from __future__ import annotations

import hashlib
import io
import json
import re
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RECORD = ROOT / "tools/harmonised.json"
ITEM_COLOURS, ROOM_COLOURS, ACCENTS = 20, 128, 8  # fewer than 128 bands a wall's soft light
ITEM_TEXTURE, ROOM_TEXTURE = 6.0, 12.0  # how strong a texture gets flattened; see smooth()
ACCENT_DISTANCE = 11.0  # Lab; further than this from every palette colour is an accent
EDGE = np.array([13.0, 9.0, 10.5])  # the fox outline's warm near-black, mixed into the edge
WORKERS = 8


# --- What to do ---------------------------------------------------------------

def groups() -> list[dict]:
    """Every picture the den loads, as {files, kind, outline}; a group shares a palette."""
    text = (ROOT / "src/world/den_catalog.gd").read_text(encoding="utf-8")
    items = "assets/den_items/"
    out = []
    for entry in re.split(r'(?=\{"id": ")', text)[1:]:
        flat = '"flat": true' in entry
        files = re.findall(r'"(?:texture|edge_texture|icon)": "res://([^"]+)"', entry)
        masks = re.findall(r'"(?:glass|edge_glass)": "res://([^"]+_2x\.png)"', entry)
        for name in re.findall(r'"anim": "([^"]+)"', entry):
            files += sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / items / "animated" / name).glob("*.png"))
        for name in re.findall(r'"rig": "([^"]+)"', entry):
            files += sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / items / "plants_older" / name).glob("*.png"))
            flat = True
        for f in list(files):  # the drawer's picture of a window
            icon = f.removesuffix(".png") + "_icon.png"
            if icon not in files and (ROOT / icon).exists():
                files.append(icon)
        if files:
            window = '"glass"' in entry or any((ROOT / f.replace(".png", "_glass.png")).exists() for f in files)
            out.append({"files": files, "kind": "item", "outline": not flat, "window": window})
        out += [{"files": [m], "kind": "mask", "outline": False} for m in masks]
    wool = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / items / "wool").glob("*.png"))
    out.append({"files": wool, "kind": "item", "outline": True})
    rooms = (ROOT / "src/world/room_catalog.gd").read_text(encoding="utf-8")
    out += [{"files": [f], "kind": "room", "outline": False} for f in re.findall(r'res://([^"]+\.webp)', rooms)]
    seen, unique = set(), []
    for g in out:
        g["files"] = [f for f in dict.fromkeys(g["files"]) if f not in seen and (ROOT / f).exists()]
        seen.update(g["files"])
        if g["files"]:
            unique.append(g)
    return unique


# --- Colour -------------------------------------------------------------------

def to_lab(rgb: np.ndarray) -> np.ndarray:
    c = rgb.astype(np.float32) / 255
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    xyz = c @ np.array([[.4124, .2126, .0193], [.3576, .7152, .1192], [.1805, .0722, .9505]], np.float32)
    f = np.cbrt(np.maximum(xyz / np.array([.9505, 1, 1.089], np.float32), 1e-6))
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def smooth(rgb: np.ndarray, most: float) -> np.ndarray:
    """Flatten painted texture but keep edges: each pixel takes the calmest of the four 2x2
    patches it belongs to (Kuwahara). Only faint texture goes: where that would move a pixel
    further than `most` (Lab), it's drawing, like the gap between two books, and stays."""
    h, w = rgb.shape[:2]
    p = np.pad(rgb.astype(np.float32), ((1, 1), (1, 1), (0, 0)), "edge")
    best, out = np.full((h, w), np.inf, np.float32), np.zeros((h, w, 3), np.float32)
    for oy in (0, 1):
        for ox in (0, 1):
            patch = np.stack([p[oy + y:oy + y + h, ox + x:ox + x + w] for y in (0, 1) for x in (0, 1)])
            spread = patch.var(0).sum(2)
            calmer = spread < best
            best[calmer] = spread[calmer]
            out[calmer] = patch.mean(0)[calmer]
    out = out.clip(0, 255).astype(np.uint8)
    drawing = np.sqrt(((to_lab(rgb) - to_lab(out)) ** 2).sum(-1)) > most
    out[drawing] = rgb[drawing]
    return out


def cut(pixels: np.ndarray, n: int) -> np.ndarray:
    strip = Image.fromarray(pixels.reshape(1, -1, 3))
    q = strip.quantize(n, method=Image.Quantize.MEDIANCUT, kmeans=3, dither=Image.Dither.NONE)
    return np.unique(np.asarray(q.convert("RGB")).reshape(-1, 3), axis=0)


def nearest(colours: np.ndarray, palette: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    index, away = [], []
    lab = to_lab(palette)
    for part in np.array_split(to_lab(colours), max(1, len(colours) // 50000)):
        d = ((part[:, None] - lab[None]) ** 2).sum(-1)
        index.append(d.argmin(1))
        away.append(np.sqrt(d.min(1)))
    return np.concatenate(index), np.concatenate(away)


def snap(pixels: np.ndarray, n: int) -> np.ndarray:
    """To an n-colour palette, plus up to ACCENTS more for small bright things a palette
    built on area alone would lose: a green book on a brown shelf."""
    sample = pixels[:: max(1, len(pixels) // 400000)]
    palette = cut(sample, n)
    colours, which, count = np.unique(sample, axis=0, return_inverse=True, return_counts=True)
    _, away = nearest(colours, palette)
    lost = (away > ACCENT_DISTANCE)[which.ravel()]
    if lost.sum() >= 4:
        palette = np.unique(np.vstack([palette, cut(sample[lost], ACCENTS)]), axis=0)
    colours, which = np.unique(pixels, axis=0, return_inverse=True)
    return palette[nearest(colours, palette)[0]][which.ravel()]


# --- Pictures -----------------------------------------------------------------

def halve(im: Image.Image) -> Image.Image:
    return im.resize((im.width // 2, im.height // 2), Image.BOX)


def outline(a: np.ndarray, solid: np.ndarray, window: bool) -> None:
    drawn = np.pad(a[..., 3] > 8, 1)
    if window:  # clear panes are glass, not gaps: only what's outside the frame is empty
        outside = Image.fromarray(drawn.astype(np.uint8)).copy()  # a copy, or the fill is lost
        ImageDraw.floodfill(outside, (0, 0), 2)
        drawn = np.asarray(outside) != 2
    inside = drawn[1:-1, 1:-1] & drawn[:-2, 1:-1] & drawn[2:, 1:-1] & drawn[1:-1, :-2] & drawn[1:-1, 2:]
    near = np.pad(inside, 1)
    beside = np.zeros_like(inside)
    for y in (0, 1, 2):
        for x in (0, 1, 2):
            beside |= near[y:y + inside.shape[0], x:x + inside.shape[1]]
    edge = solid & ~inside
    # A stem or chain with no inside would be all outline, so it keeps most of its colour,
    # and so, by degrees, does a wispy thing like an olive tree, which is mostly edge.
    wispy = np.clip((edge.sum() / max(1, solid.sum()) - 0.25) / 0.3, 0, 1)
    for where, keep in ((edge & beside, 0.28 + 0.34 * wispy), (edge & ~beside, 0.62 + 0.23 * wispy)):
        a[where, :3] = (a[where, :3] * keep + EDGE).clip(0, 255)


def do_group(job: tuple[dict, dict[str, bytes]]) -> list[tuple[str, bytes]]:
    group, originals = job
    done, arrays = [], []
    for f, data in originals.items():
        im = Image.open(io.BytesIO(data)).convert("RGBA")
        fine = group["kind"] in ("room", "mask") or f.endswith("_2x.png")
        if fine and (im.width % 2 or im.height % 2):
            raise SystemExit(f"{f}: {im.width}x{im.height}, but a two-to-one picture needs even sides")
        a = np.asarray(halve(im) if fine else im).copy()
        if group["kind"] != "item":
            a[..., 3] = np.where(a[..., 3] > 127, 255, 0) if group["kind"] == "room" else a[..., 3]
        arrays.append((f, a, fine))
    if group["kind"] != "mask":
        solids = []
        for _, a, _ in arrays:
            solid = a[..., 3] > 200
            if solid.any():
                rgb = a[..., :3].copy()
                rgb[~solid] = np.median(rgb[solid], axis=0)
                a[solid, :3] = smooth(rgb, ROOM_TEXTURE if group["kind"] == "room" else ITEM_TEXTURE)[solid]
            solids.append(solid)
        pixels = np.concatenate([a[s, :3] for (_, a, _), s in zip(arrays, solids)])
        if len(pixels):
            pixels = snap(pixels, ROOM_COLOURS if group["kind"] == "room" else ITEM_COLOURS)
            at = 0
            for (_, a, _), s in zip(arrays, solids):
                a[s, :3] = pixels[at:at + s.sum()]
                at += s.sum()
                if group["outline"]:
                    outline(a, s, group.get("window", False))
    for f, a, fine in arrays:
        im = Image.fromarray(a)
        if fine:
            im = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        out = io.BytesIO()
        if f.endswith(".webp"):
            im = im.convert("RGB") if a[..., 3].min() == 255 else im
            im.save(out, "WEBP", lossless=True, quality=60, method=4)
        else:
            im.save(out, "PNG", optimize=True)
        done.append((f, out.getvalue()))
    return done


# --- Keeping track ------------------------------------------------------------

def sha(data: bytes) -> str:
    return hashlib.sha1(data).hexdigest()


def blob(data: bytes) -> str:
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def original(f: str, record: dict) -> bytes | None:
    """The untouched art: the file itself, or for a finished one, what git had before. None
    if git never had it, because its importer harmonised it before it was committed."""
    data = (ROOT / f).read_bytes()
    if f not in record or sha(data) != record[f]["done"]:
        return data
    got = subprocess.run(["git", "cat-file", "blob", record[f]["from"]], cwd=ROOT, capture_output=True)
    return None if got.returncode else got.stdout


def run(redo: bool = False, check: bool = False) -> int:
    """Returns how many files were (or with check, still are) waiting."""
    record = json.loads(RECORD.read_text(encoding="utf-8")) if RECORD.exists() else {}
    todo, waiting = [], []
    for g in groups():
        new = [f for f in g["files"] if f not in record or sha((ROOT / f).read_bytes()) != record[f]["done"]]
        waiting += new
        if new or redo:
            todo.append(g)
    if check:
        print("\n".join(waiting) or "All the den's art is harmonised.")
        return len(waiting)
    jobs = []
    for g in todo:
        art = {f: original(f, record) for f in g["files"]}
        lost = [f for f, data in art.items() if data is None]
        if lost:
            print(f"  left alone, run its importer again to change it: {', '.join(lost)}")
        else:
            jobs.append((g, art))
    jobs.sort(key=lambda j: j[0]["kind"] != "room")  # the slow ones first
    written = 0
    if jobs:
        with ProcessPoolExecutor(WORKERS) as pool:
            for (_, before), results in zip(jobs, pool.map(do_group, jobs)):
                for f, data in results:
                    (ROOT / f).write_bytes(data)
                    record[f] = {"from": blob(before[f]), "done": sha(data)}
                    written += 1
        RECORD.write_text(json.dumps(record, indent=0, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(f"Harmonised {written} pictures.")
    return written


if __name__ == "__main__":
    if "--check" in sys.argv:
        sys.exit(1 if run(check=True) else 0)
    run(redo="--redo" in sys.argv)
