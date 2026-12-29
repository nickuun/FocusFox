"""The second views of the lamps, shelves and windows: side-wall ones, and the missing fronts.

    python tools/side_views_import.py --cut     # first, when the picks below change
    python tools/window_import.py               # the five windows it owns
    python tools/side_views_import.py           # everything else

Drawn by the art forge from each piece's own first view (art/queues/2026-12-27-side-views.json).
--cut takes the picked pictures off their green screen: windows that window_import.py knows
go in beside their fronts as <Name>_Angle.png, the rest in static_src/side_views_2026_12_27/.
The plain run sizes those for the den. Kayleigh can replace any of the cut pictures with her
own and run it again without --cut.

Prints where each shelf's back edge is, at the near (left) end and the far one, in pixels
below the top of the picture. Its `edge_surface` in den_catalog.gd is that plus a bit, so
things stand in the middle of the top (halved first for a _2x picture).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from greenscreen_cut import cut  # noqa: E402
from window_import import glass_mask, shrink  # noqa: E402

BATCH = ROOT / "art/concepts/experiments-2026-12-27-side-views"
WINDOWS = ROOT / "assets/background/Windows"
SRC = ROOT / "assets/den_items/static_src/side_views_2026_12_27"
STATIC = ROOT / "assets/den_items/static"
FIXTURES = ROOT / "assets/den_items/fixtures"

# job -> (which of the two versions, where its cut picture goes)
PICKS = {
    "s1-porthole-side": (1, WINDOWS / "Round Porthole Window_Angle.png"),
    "s1-gothic-dormer-side": (1, WINDOWS / "Gothic Dormer Window_Angle.png"),
    "s1-triangle-dormer-side": (1, WINDOWS / "Triangle Dormer Window_Angle.png"),
    "s1-shoji-side": (1, WINDOWS / "Shoji Window_Angle.png"),
    "s1-victorian-sash-side": (1, WINDOWS / "Victorian Sash Window_Angle.png"),
    "s1-stained-glass-side": (2, WINDOWS / "Stained Glass Window_Angle.png"),
    "s1-sash-side": (1, SRC / "Sash Window_Angle.png"),
    "s1-arched-side": (1, SRC / "Arched Window_Angle.png"),
    "s1-round-side": (1, SRC / "Round Window_Angle.png"),
    "s2-plank-shelf-side": (1, SRC / "Plank Shelf_Angle.png"),
    "s2-scalloped-shelf-side": (1, SRC / "Scalloped Shelf_Angle.png"),
    "s2-walnut-shelf-side": (2, SRC / "Walnut Shelf_Angle.png"),
    "s2-room-shelf-side": (2, SRC / "Room Shelf_Angle.png"),
    "f1-corner-window-front": (2, SRC / "Corner Window_Front.png"),
    "f2-room-lamp-front": (1, SRC / "Room Lamp_Front.png"),
    "f3-lantern-lamp-front": (1, SRC / "Lantern Wall Lamp_Front.png"),
    "f3-tulip-lamp-front": (2, SRC / "Tulip Wall Lamp_Front.png"),
    "f3-moon-lamp-front": (1, SRC / "Moon Wall Lamp_Front.png"),
}

# source -> (output, "h" or "w", that many pixels). A side view is a touch taller than its
# front, as Kayleigh's are, and a shelf about two thirds as long.
SIZES = {
    "Sash Window_Angle": (STATIC / "windows/sash_window_edge.png", "h", 158),
    "Arched Window_Angle": (STATIC / "windows/arched_window_edge.png", "h", 143),
    "Round Window_Angle": (STATIC / "windows/round_window_edge.png", "h", 78),
    "Plank Shelf_Angle": (STATIC / "wall_2026_12_25/plank_shelf_edge.png", "w", 96),
    "Scalloped Shelf_Angle": (STATIC / "wall_2026_12_25/scalloped_shelf_edge.png", "w", 96),
    "Walnut Shelf_Angle": (STATIC / "wall_2026_12_25/walnut_shelf_edge.png", "w", 104),
    "Lantern Wall Lamp_Front": (STATIC / "wall_2026_12_25/lantern_wall_lamp_front.png", "h", 79),
    "Tulip Wall Lamp_Front": (STATIC / "wall_2026_12_25/tulip_wall_lamp_front.png", "h", 69),
    "Moon Wall Lamp_Front": (STATIC / "wall_2026_12_25/moon_wall_lamp_front.png", "h", 74),
    # The room's own, at two pixels to one.
    "Room Shelf_Angle": (FIXTURES / "shelf_side_2x.png", "w", 216),
    "Corner Window_Front": (FIXTURES / "window_front_2x.png", "h", 400),
    "Room Lamp_Front": (FIXTURES / "lamp_front_2x.png", "h", 150),
}


# Plain wood and white paint: no real green in them, so any that's there is off the screen.
NO_GREEN = ("porthole", "gothic-dormer", "triangle-dormer", "victorian", "sash", "arched", "round", "corner-window")


def ungreen(art: Image.Image) -> Image.Image:
    a = np.asarray(art).astype(int)
    solid = a[..., 3] == 255  # not the tinted glass
    a[..., 1] = np.where(solid, np.minimum(a[..., 1], (a[..., 0] + a[..., 2]) // 2 + 3), a[..., 1])
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def trim_dark(art: Image.Image, reach: int = 10) -> Image.Image:
    """Take the broken scraps of shadow off the outside of a white frame."""
    a = np.asarray(art).copy()
    dark = (a[..., 3] == 255) & (a[..., :3].max(-1) < 150)
    out = a[..., 3] == 0
    for _ in range(reach):
        near = np.zeros_like(out)
        near[1:] |= out[:-1]
        near[:-1] |= out[1:]
        near[:, 1:] |= out[:, :-1]
        near[:, :-1] |= out[:, 1:]
        out |= near & dark
    a[out] = 0
    return Image.fromarray(a, "RGBA")


def like_side_view(art: Image.Image) -> Image.Image:
    """The corner window's front came out a yellower wood than the window it belongs to."""
    a = np.asarray(art).astype(float)
    solid = a[..., 3] == 255
    a[solid, :3] = np.clip(a[solid, :3] * (1.16, 1.11, 1.45), 0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def cut_picks() -> None:
    SRC.mkdir(parents=True, exist_ok=True)
    for job, (version, to) in PICKS.items():
        frames = sorted((BATCH / f"{job}-s{version}" / "frames").glob("*.png"))
        if not frames:
            sys.exit(f"{job}: version {version} hasn't been drawn")
        art = cut(Image.open(frames[0]), glass="Window" in to.name and "Stained" not in to.name)
        if any(word in job for word in NO_GREEN):
            art = ungreen(art)
        if "victorian" in job:
            art = trim_dark(art)
        if "corner-window" in job:
            art = like_side_view(art)
        art.save(to)
        print("  cut", to.relative_to(ROOT))


def surface(art: Image.Image) -> tuple[float, float]:
    """A line through the shelf's back edge, at each end. Things stand a little below that."""
    a = np.asarray(art)[..., 3] > 0
    w = a.shape[1]
    xs = np.arange(round(w * 0.2), round(w * 0.8))
    slope, at = np.polyfit(xs, a[:, xs].argmax(0), 1)
    return round(float(at), 1), round(float(at + slope * w), 1)


def main() -> None:
    if "--cut" in sys.argv:
        cut_picks()
        return
    for name, (out, side, pixels) in SIZES.items():
        art = Image.open(SRC / f"{name}.png").convert("RGBA")
        alpha = np.asarray(art)[..., 3]
        glass = glass_mask(alpha) if "Window" in name else np.zeros(alpha.shape, bool)
        box = Image.fromarray(((alpha >= 128) | glass).astype(np.uint8) * 255).getbbox()
        scale = pixels / (box[3] - box[1] if side == "h" else box[2] - box[0])
        small, mask = shrink(art, glass, box, scale)
        if out.stem.endswith("_2x"):  # even sizes, so it lands on whole den pixels
            size = (small.width + small.width % 2, small.height + small.height % 2)
            small, mask = (i and i.crop((0, i.height - size[1], *size[:1], i.height)) for i in (small, mask))
        small.save(out)
        if mask:
            stem = out.stem.removesuffix("_2x")
            mask.save(out.with_name(stem + "_glass" + ("_2x" if out.stem != stem else "") + ".png"))
        print(f"  {out.name}: {small.width}x{small.height}{' with glass' if mask else ''}"
              + (f", back edge {surface(small)}" if "Shelf" in name else ""))


if __name__ == "__main__":
    main()
    if "--dry-run" not in sys.argv:
        import harmonise
        harmonise.run()  # onto the den's one look; see context/den-art-style.md
