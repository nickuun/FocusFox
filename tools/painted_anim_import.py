"""Turn a painted animation (a GIF, or a folder of frames) into an animated den find.

    python tools/painted_anim_import.py --manifest tools/den_painted_anims.json
    python tools/painted_anim_import.py --manifest tools/den_painted_anims.json --only golden_pothos

The fourth importer, beside den_import.py (pixel-art frame folders), plant_rig.py (parts
the engine sways) and den_static_import.py (stills). This one is for Kayleigh's painted
animations and for art forge clips: painterly art with no pixel grid, often on a flat
background rather than transparency, and not always drawn to loop.

What it does per find, in order:

  1. Reads the frames: every frame of a GIF, or a folder's PNGs in natural order.
  2. Keys out the background with den_static_import's key_out_matte: only background
     colour connected to the canvas edge (or in big enclosed pockets) goes, so a white
     highlight inside a leaf stays.
  3. Crops every frame to the SAME rectangle, the union of the drawn area, so the plant
     sways in place instead of the anchor jittering (den_import.py's reasoning).
  4. Box-resizes to "height" pixels. Painted art has no grid for a clean fraction to
     respect, so it sizes by measurement and averages areas (den_static_import's box).
  5. Snaps every frame to ONE palette built from all of them, so colours don't flicker
     between frames the way a per-frame palette would.
  6. "loop": "pingpong" plays it forward then back. A generated sway rarely ends where it
     started, and a forward-only loop then snaps once a cycle; a sway reversed is still a
     sway, and the seam disappears.
  7. Writes 001.png ... and frames.json into assets/den_items/animated/<id>/,
     which AnimatedProp loads. That folder is output: re-run rather than hand-edit.
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from den_static_import import key_out_matte, box_resize  # noqa: E402

OUT_DIR = ROOT / "assets/den_items/animated"


def natural_key(path: Path):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", path.name)]


def read_frames(src: Path) -> list[Image.Image]:
    if src.is_dir():
        return [Image.open(p).convert("RGBA") for p in sorted(src.glob("*.png"), key=natural_key)]
    im = Image.open(src)
    frames = []
    for i in range(getattr(im, "n_frames", 1)):
        im.seek(i)
        frames.append(im.convert("RGBA"))
    return frames


def shared_palette(frames: list[Image.Image], colours: int) -> Image.Image:
    """One palette for the whole clip, from a strip of every frame's opaque pixels."""
    pixels = np.concatenate([np.asarray(f)[np.asarray(f)[..., 3] > 0][:, :3] for f in frames])
    strip = Image.fromarray(pixels.reshape(1, -1, 3).astype(np.uint8), "RGB")
    return strip.quantize(colours, method=Image.Quantize.MEDIANCUT)


def snap(frame: Image.Image, palette: Image.Image) -> Image.Image:
    alpha = frame.getchannel("A")
    rgb = frame.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE).convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    return out


def process(spec: dict, dry_run: bool) -> None:
    find_id = spec["id"]
    frames = read_frames(ROOT / spec["src"])
    matte = spec.get("matte")
    if matte:
        frames = [key_out_matte(f, int(matte.get("threshold", 12)), int(matte.get("hole_min", 400)),
                                tuple(matte.get("colour", (255, 255, 255)))) for f in frames]
    boxes = [f.getbbox() for f in frames if f.getbbox()]
    union = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))
    frames = [f.crop(union) for f in frames]
    w, h = frames[0].size
    height = int(spec["height"])
    size = (max(1, round(w * height / h)), height)
    frames = [box_resize(f, size) for f in frames]
    if spec.get("colours"):
        palette = shared_palette(frames, int(spec["colours"]))
        frames = [snap(f, palette) for f in frames]
    if spec.get("loop") == "pingpong" and len(frames) > 2:
        frames = frames + frames[-2:0:-1]
    print(f"  {find_id}: {len(frames)} frames at {size[0]}x{size[1]} from {spec['src']}")
    if dry_run:
        return
    out = OUT_DIR / find_id
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    for i, f in enumerate(frames, 1):
        f.save(out / f"{i:03}.png")
    (out / "frames.json").write_text(json.dumps(dict(frames=len(frames), size=list(size), fps=spec.get("fps", 10.0),
                                                     source=spec["src"]), indent=2) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--only", default="")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    for spec in manifest["finds"]:
        if args.only and spec["id"] != args.only:
            continue
        if spec.get("skip"):
            print(f"  {spec['id']}: skipped ({spec['skip']})")
            continue
        process(spec, args.dry_run)


if __name__ == "__main__":
    main()
    if "--dry-run" not in sys.argv:
        import harmonise
        harmonise.run()  # onto the den's one look; see context/den-art-style.md
