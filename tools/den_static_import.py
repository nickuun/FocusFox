"""Bring the artist's still deliveries into the game as den finds.

The third importer, beside tools/den_import.py (folders of frames) and
tools/plant_rig.py (parts the engine sways). This one is for art that does not move:
the paintings and the punk posters, and whatever still sets come next.

Same arrangement as the others. The delivery lives outside the repo and is never
touched, tools/den_statics.json says which folder becomes which set, and everything
under assets/den_items/static/ is output the next run overwrites.

What it does per set:

  1. Picks the delivered PNGs, optionally filtered by source width so one folder can
     supply two sets at two scales -- see the tiers note below.
  2. Trims each to its drawn area. The delivery carries 10-30px of transparent margin,
     and left in it would size the find's hitbox and its hanging position against empty
     space rather than against the picture.
  3. Scales by one clean fraction, NEAREST only. Same restriction and same reasoning as
     den_import.py: this is pixel art rendered with a nearest texture filter, so only a
     whole-number reduction keeps edges on the grid.
     Painterly or JPEG deliveries can opt out of that with "resample": "box" (area
     average, alpha re-hardened), "colours": N (undithered palette snap, which strips
     JPEG speckle), "matte" (keys out a solid black JPEG background, see
     key_out_matte) and per-piece "scale"/"squash" in "pieces". The 2026-11-30 rugs
     and tapestries are the first to use them; "src_in_repo" reads a delivery that
     lives in the repo behind a .gdignore rather than under src_root.
  4. Writes <id>.png per piece, plus a catalog.gd fragment to paste into
     den_catalog.gd -- forty-five entries typed by hand is forty-five chances to
     misspell a path.

--- On the two tiers ---------------------------------------------------------

The paintings arrived in two sizes about three times apart: twelve at ~144px and
twenty-four at ~450px. They are NOT normalised to one size, deliberately. Half scale
puts the small ones at 72px, which is the room's existing painting.png to the pixel,
and a third puts the large ones near 150px -- a statement piece at roughly twice the
small ones. A room with both reads as a collection; a room where every picture is the
same size reads as wallpaper.

`min_source_width` and `max_source_width` split one delivered folder between two sets
by measuring rather than by filename, since the artist's names do not encode size.

--- Naming -------------------------------------------------------------------

A find's id comes from its filename, lowercased and reduced to word characters. That
makes the id stable across re-imports and readable in a save file, and it means a
renamed delivery file silently becomes a NEW find rather than updating the old one --
so renames on the artist's side need the same care as renames here. The display name is
the filename tidied up, which is usually right and occasionally needs a hand edit in
den_catalog.gd afterwards (the delivery has "Abtract" and "REALSIM" in it).

--- Usage --------------------------------------------------------------------

    python tools/den_static_import.py --manifest tools/den_statics.json --dry-run
    python tools/den_static_import.py --manifest tools/den_statics.json
    python tools/den_static_import.py --manifest tools/den_statics.json --only posters

Writes a contact sheet per set to build/den_statics/ so the result can be checked
without opening Godot.

Needs Pillow.
"""

from __future__ import annotations

import sys
import argparse
import json
import re
import shutil
from pathlib import Path

from PIL import Image

# Only reductions that land a whole number of source pixels on one destination pixel.
# See the header, and den_import.py's, for why an arbitrary scale is refused.
CLEAN_SCALES = {1.0: "1", 0.5: "1/2", 1.0 / 3.0: "1/3", 0.25: "1/4", 0.1: "1/10"}
SCALE_TOLERANCE = 1e-6

# The wall band a hung find has to live in, from Den.WALL_TOP to Den.WALL_BOTTOM. Only
# used to flag a piece that cannot comfortably hang; kept in sync by hand.
WALL_BAND = 245.0
# A piece taller than this share of the band is called out. At 0.8 a painting is nearly
# floor-to-ceiling on the wall, which is worth a second look rather than an error.
WALL_WARN_RATIO = 0.8


def clean_scale_name(scale: float) -> str:
    for value, label in CLEAN_SCALES.items():
        if abs(scale - value) < SCALE_TOLERANCE:
            return label
    allowed = ", ".join(sorted(CLEAN_SCALES.values()))
    raise SystemExit(
        f"scale {scale} is not a clean reduction (allowed: {allowed}).\n"
        f"An arbitrary scale drops pixel rows unevenly and chews the art."
    )


def slug(stem: str) -> str:
    """A stable, readable id from a delivered filename.

    Lowercased, non-word runs collapsed to underscores. "Punk Poster - Death Ray"
    becomes "punk_poster_death_ray", which is what ends up in the player's save file.
    """
    out = re.sub(r"[^a-z0-9]+", "_", stem.lower()).strip("_")
    return re.sub(r"_+", "_", out)


def display_name(stem: str, article: str) -> str:
    """The name the drawer and the journal show.

    Every find in the catalog reads as a phrase rather than a title -- "a mug", "a
    little painting", "a wood-burning stove" -- because the journal writes it into a
    sentence: "Your fox brought home %s!". So the delivered filename is lowercased and
    given an article, and a title-cased "Abstract Brush Strokes Painting" becomes "an
    abstract brush strokes painting".

    Typos in the delivery ("Abtract", "REALSIM", "Pianting") survive this on purpose --
    silently correcting them would hide a filename that ought to be fixed at the source.
    """
    text = re.sub(r"\s*[-_]+\s*", " ", stem).strip()
    text = re.sub(r"\s+", " ", text).lower()
    if not text:
        return article + " find"
    # "a" or "an" by what the name actually starts with, so the journal reads properly.
    lead = "an" if text[0] in "aeiou" else "a"
    return f"{lead} {text}" if article == "auto" else f"{article} {text}"


def _components(mask) -> tuple:
    """4-connected labelling of a boolean mask, without scipy. Returns (labels, count)."""
    import numpy as np
    labels = np.zeros(mask.shape, dtype=np.int32)
    count = 0
    height, width = mask.shape
    for y, x in zip(*np.nonzero(mask)):
        if labels[y, x]:
            continue
        count += 1
        labels[y, x] = count
        stack = [(y, x)]
        while stack:
            cy, cx = stack.pop()
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < height and 0 <= nx < width and mask[ny, nx] and not labels[ny, nx]:
                    labels[ny, nx] = count
                    stack.append((ny, nx))
    return labels, count


def key_out_matte(image: Image.Image, threshold: int, hole_min: int, colour=(0, 0, 0)) -> Image.Image:
    """Make a flat matte transparent, for art delivered as JPEG on a solid colour.

    colour is the matte's RGB: black by default, white ([255, 255, 255]) for the
    2026-12-09 rugs. A pixel is matte when every channel is within threshold of it.

    JPEG has no alpha, so the 2026-11-30 rugs and tapestries arrived on solid black. A
    plain "black -> clear" would punch holes in the moth tapestry, which is mostly
    near-black green, so only two kinds of dark region are cleared:
      - near-black regions touching the canvas edge (the matte proper), and
      - enclosed near-black pockets of at least hole_min pixels -- the matte showing
        through between a hanging cord and its rod, or between dreamcatcher feathers.
    A dark speck inside the art (an eye, a stitch) is smaller than hole_min and stays.
    """
    import numpy as np
    rgb = np.asarray(image.convert("RGB")).astype(np.int32)
    dark = np.abs(rgb - np.array(colour, dtype=np.int32)).max(axis=-1) <= threshold
    labels, count = _components(dark)
    sizes = np.bincount(labels.ravel(), minlength=count + 1)
    edge = set(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]).tolist())
    clear = [i for i in range(1, count + 1) if i in edge or sizes[i] >= hole_min]
    matte = np.isin(labels, clear)
    alpha = np.where(matte, 0, 255).astype(np.uint8)
    return Image.fromarray(np.dstack([rgb.astype(np.uint8), alpha]), "RGBA")


def box_resize(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Area-average resize with the alpha hardened back to 0/255.

    For painterly deliveries (the tapestries) a NEAREST third keeps one pixel in nine
    and turns fine linework to noise; averaging keeps it legible. The den's texture
    filter is nearest, so the result must not carry soft alpha edges.
    """
    out = image.resize(size, Image.BOX)
    out.putalpha(out.getchannel("A").point(lambda v: 255 if v >= 128 else 0))
    return out


def reduce_colours(image: Image.Image, colours: int) -> Image.Image:
    """Snap to an n-colour palette, undithered: removes JPEG/averaging speckle so the
    piece reads as flat pixel art beside the rest of the room."""
    alpha = image.getchannel("A")
    flat = image.convert("RGB").quantize(colours, method=Image.Quantize.MEDIANCUT,
                                         dither=Image.Dither.NONE).convert("RGBA")
    flat.putalpha(alpha)
    return flat


def collect(src: Path, spec: dict) -> list[Path]:
    """The delivered files for this set, filtered by drawn width where asked.

    Width rather than filename, because the artist's names do not encode size and one
    folder legitimately holds both tiers.
    """
    low = float(spec.get("min_source_width", 0))
    high = float(spec.get("max_source_width", 1e9))
    # An explicit shortlist, by filename stem. For trialling a handful out of a big
    # delivery before committing to the lot — a set on trial should not quietly grow to
    # eighteen finds the next time someone re-runs the importer.
    only = spec.get("only")
    picked = []
    patterns = spec.get("extensions", ["png"])
    for path in sorted(p for ext in patterns for p in src.glob(f"*.{ext}")):
        if only is not None and path.stem not in only:
            continue
        with Image.open(path) as image:
            box = image.convert("RGBA").getbbox()
        if box is None:
            print(f"    ! {path.name} is entirely transparent, skipped")
            continue
        width = box[2] - box[0]
        if low <= width < high:
            picked.append(path)
    return picked


def contact_sheet(images: list[Image.Image], path: Path, cols: int = 6, cell: int = 180) -> None:
    if not images:
        return
    rows = (len(images) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cell, rows * cell), (38, 34, 36, 255))
    for i, image in enumerate(images):
        thumb = image.copy()
        thumb.thumbnail((cell - 12, cell - 12), Image.NEAREST)
        x = (i % cols) * cell + (cell - thumb.width) // 2
        y = (i // cols) * cell + (cell - thumb.height) // 2
        sheet.alpha_composite(thumb, (x, y))
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def process_set(spec: dict, root: Path, src_root: Path, dry_run: bool) -> list[dict]:
    set_id = spec["id"]
    scale = float(spec.get("scale", 1.0))
    resample = str(spec.get("resample", "nearest"))
    # The clean-fraction rule protects pixel art under NEAREST. Box resampling averages
    # areas, so any scale is as safe as any other; painterly sets size by measurement.
    label = f"{scale:g} box" if resample == "box" else clean_scale_name(scale)
    if resample not in ("nearest", "box"):
        raise SystemExit(f"[{set_id}] resample must be 'nearest' or 'box', not '{resample}'")
    matte = spec.get("matte")          # {"threshold": int, "hole_min": int} for JPEG-on-black
    colours = spec.get("colours")      # palette size after resampling, or None to keep all
    pieces = spec.get("pieces", {})    # per-file overrides by stem: {"squash": 0.5, "scale": 0.8,
                                       # "mount": "wall", "category": "plant"}
    # src_in_repo: the delivery is committed beside the game (behind a .gdignore) rather
    # than sitting in src_root on one machine -- the artist pushes it herself.
    base = root if spec.get("src_in_repo") else src_root
    src = (base / spec["src"]).resolve()
    if not src.is_dir():
        raise SystemExit(f"[{set_id}] source folder not found:\n  {src}")

    files = collect(src, spec)
    if not files:
        raise SystemExit(f"[{set_id}] no PNGs matched in {src}")

    out_dir = root / spec["out"]
    print(f"  {set_id}  (scale {label}, {len(files)} pieces)")

    if not dry_run:
        if out_dir.exists():
            shutil.rmtree(out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)

    entries: list[dict] = []
    thumbs: list[Image.Image] = []
    seen: dict[str, str] = {}

    for path in files:
        image = Image.open(path).convert("RGBA")
        if matte:
            image = key_out_matte(image, int(matte.get("threshold", 24)), int(matte.get("hole_min", 60)),
                                  tuple(matte.get("colour", [0, 0, 0])))
        image = image.crop(image.getbbox())
        src_w, src_h = image.size
        override = pieces.get(path.stem, {})
        # A per-piece scale/squash is only honoured under box resampling: under nearest it
        # would be exactly the uneven row-dropping CLEAN_SCALES exists to refuse.
        piece_scale = scale * float(override.get("scale", 1.0))
        squash = float(override.get("squash", 1.0))
        if resample == "nearest" and (piece_scale != scale or squash != 1.0):
            raise SystemExit(f"[{set_id}] {path.name}: per-piece scale/squash needs resample 'box'")
        if piece_scale != 1.0 or squash != 1.0:
            # floor(), not round(): rounding up adds a transparent column that then
            # counts toward the find's width and its hitbox.
            size = (max(1, int(src_w * piece_scale)), max(1, int(src_h * piece_scale * squash)))
            image = box_resize(image, size) if resample == "box" else image.resize(size, Image.NEAREST)
        if colours:
            image = reduce_colours(image, int(colours))
        image = image.crop(image.getbbox())

        find_id = slug(path.stem)
        if find_id in seen:
            raise SystemExit(
                f"[{set_id}] two files reduce to the same id '{find_id}':\n"
                f"  {seen[find_id]}\n  {path.name}\nRename one in the delivery."
            )
        seen[find_id] = path.name

        note = ""
        if image.height > WALL_BAND * WALL_WARN_RATIO:
            note = f"  ! {image.height}px tall against a {WALL_BAND:.0f}px wall band"
        print(f"    {path.stem[:40]:40s} {src_w:3d}x{src_h:<3d} -> {image.width:3d}x{image.height:<3d}{note}")

        if not dry_run:
            image.save(out_dir / f"{find_id}.png")
        thumbs.append(image)
        entries.append({
            "id": find_id,
            "name": display_name(path.stem, str(spec.get("article", "auto"))),
            "texture": f"res://{spec['out']}/{find_id}.png".replace("\\", "/"),
            "mount": str(override.get("mount", spec.get("mount", "floor"))),
            "category": str(override.get("category", spec.get("category", "comfort"))),
            "size": [image.width, image.height],
            "flat": bool(spec.get("flat", False)),
        })

    if not dry_run:
        contact_sheet(thumbs, root / "build" / "den_statics" / f"{set_id}.png")

    return entries


def write_catalog_fragment(all_entries: list[dict], path: Path) -> None:
    """The catalog lines to paste into den_catalog.gd.

    Generated rather than hand-written: forty-five entries is forty-five chances to
    misspell a path, and a misspelt path is a find that silently never appears.

    unlock_min and default_x are deliberately left at placeholder values -- progression
    is tuned separately once the full item list exists, and a default_x per piece is a
    composition decision to make with the room on screen.
    """
    lines = ["\t# Generated by tools/den_static_import.py -- see its header.",
             "\t# unlock_min and default_x are placeholders; progression is tuned separately.\n"]
    for i, entry in enumerate(all_entries):
        unlock = 1000 + i * 10
        x = 200.0 + float((i % 7) * 110)
        y = 150.0 + float((i % 3) * 40)
        if entry["mount"] == "wall":
            tail = '"mount": "wall", "default_y": %.1f, "category": "%s"},' % (y, entry["category"])
        else:
            # Floor is the catalog's default mount, and a floor find lands under gravity.
            tail = '"category": "%s"%s},' % (entry["category"], ', "flat": true' if entry.get("flat") else "")
        lines.append(
            '\t{"id": "%s", "name": "%s", "unlock_min": %d, "default_x": %.1f,\n'
            '\t\t"texture": "%s",\n'
            '\t\t%s'
            % (entry["id"], entry["name"], unlock, x, entry["texture"], tail)
        )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--only", action="append", help="build just this set id; repeatable")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    root = args.manifest.resolve().parent.parent
    src_root = Path(manifest["src_root"])
    if not src_root.is_dir():
        raise SystemExit(f"src_root not found:\n  {src_root}")

    sets = manifest["sets"]
    if args.only:
        wanted = set(args.only)
        sets = [s for s in sets if s["id"] in wanted]
        missing = wanted - {s["id"] for s in sets}
        if missing:
            raise SystemExit(f"no such set: {', '.join(sorted(missing))}")

    print(f"{'Measuring' if args.dry_run else 'Building'} {len(sets)} set(s) from {src_root}\n")
    everything: list[dict] = []
    for spec in sets:
        everything.extend(process_set(spec, root, src_root, args.dry_run))
        print()

    print(f"{len(everything)} pieces {'measured' if args.dry_run else 'written'}.")
    if not args.dry_run:
        fragment = root / "build" / "den_statics" / "catalog_fragment.gd"
        write_catalog_fragment(everything, fragment)
        print(f"Contact sheets in build/den_statics/.")
        print(f"Catalog lines to paste: {fragment}")


if __name__ == "__main__":
    main()
    if "--dry-run" not in sys.argv:
        import harmonise
        harmonise.run()  # onto the den's one look; see context/den-art-style.md
