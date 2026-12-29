"""Turn Kayleigh's two-view windows into den window finds.

    python tools/window_import.py

Each window is drawn twice, by agreement (2026-12-22): a FRONT view for the back wall and
an ANGLE view for the side walls, drawn for the left wall (near edge on the left). The
right wall uses the angle view mirrored, so one drawing covers both corners. The den
swaps between them as the window is dragged (den.gd, _apply_window_view).

Deliveries: assets/background/Windows/<Name>_Front.png and <Name>_Angle.png, painted on a
1728x2304 transparent canvas, behind a .gdignore. Output, regenerated every run, in
assets/den_items/static/windows_2026_12_22/:

    <id>.png              front view, base-anchored like every find
    <id>_edge.png         angle view
    <id>_glass.png        front glass mask, opaque where glass (DenWindow's sky shows there)
    <id>_edge_glass.png   angle glass mask
    <id>_icon.png         the drawer's picture: front view with daylight in the glass

Glass: her panes are painted semi-transparent (a lilac tint and a white sheen) over
nothing. That partial alpha is what finds them: a pane is a big connected patch of alpha
between GLASS_LO and GLASS_HI, and anything else partial (antialiased edges) is too thin
to count. The panes keep their partial alpha in the output, so the live sky is seen
through her tint rather than replacing it. A window with no such panes (stained glass) gets
no masks and no sky; STAINED ones get <id>_panes.png and <id>_edge_panes.png instead, the
drawing with only its coloured panes left, which den_stained_glass.gd lights from outside.

Scale: one factor for every window, so a big bay window stays bigger than a modern one,
as she drew them. 0.08 puts the arched window near 172px, against the old 136px
arched_window and a 245px wall band.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from den_static_import import _components  # noqa: E402

SRC = ROOT / "assets/background/Windows"
OUT = ROOT / "assets/den_items/static/windows_2026_12_22"
SCALE = 0.08
GLASS_LO, GLASS_HI = 6, 215
PANE_MIN = 4000  # source pixels; a pane is thousands, an antialiased edge run is not
SKY_TOP, SKY_BOTTOM = (148, 196, 232), (206, 230, 244)

WINDOWS = {
    "classic_arched_window": "Classic Arched Window",
    "modern_window": "Modern Window",
    "planter_window": "Pretty Plant Window",
    "stained_glass_window": "Stained Glass Window",
    "bay_window_seat": "Window Seat Window",
    # Art forge windows, kept 2026-12-25. Their _Angle.png (and the stained glass one) come
    # from tools/side_views_import.py --cut.
    "porthole_window": "Round Porthole Window",
    "gothic_dormer_window": "Gothic Dormer Window",
    "triangle_dormer_window": "Triangle Dormer Window",
    "shoji_window": "Shoji Window",
    "victorian_sash_window": "Victorian Sash Window",
}

# Painted with solid coloured panes: no sky through them, so they're lit instead.
STAINED = {"stained_glass_window"}

# Height in the den for windows that aren't on Kayleigh's 1728x2304 canvas, where SCALE
# would be wrong. (id, view) -> pixels.
HEIGHTS = {
    ("porthole_window", "Front"): 108,
    ("gothic_dormer_window", "Front"): 138,
    ("triangle_dormer_window", "Front"): 92,
    ("shoji_window", "Front"): 136,
    ("victorian_sash_window", "Front"): 160,
    ("stained_glass_window", "Angle"): 175,
    ("porthole_window", "Angle"): 113,
    ("gothic_dormer_window", "Angle"): 145,
    ("triangle_dormer_window", "Angle"): 97,
    ("shoji_window", "Angle"): 143,
    ("victorian_sash_window", "Angle"): 168,
}


def glass_mask(alpha: np.ndarray) -> np.ndarray:
    """Tinted panes, plus the fully clear parts of panes between her sheen stripes.

    A clear patch enclosed by the window (not touching the canvas edge) can only be glass:
    there's nothing else in a window for the wall to show through.
    """
    partial = (alpha >= GLASS_LO) & (alpha <= GLASS_HI)
    labels, count = _components(partial)
    sizes = np.bincount(labels.ravel(), minlength=count + 1)
    glass = np.isin(labels, [i for i in range(1, count + 1) if sizes[i] >= PANE_MIN])
    if not glass.any():
        return glass
    clear = alpha < GLASS_LO
    labels, count = _components(clear)
    sizes = np.bincount(labels.ravel(), minlength=count + 1)
    edge = set(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]).tolist())
    holes = [i for i in range(1, count + 1) if i not in edge and sizes[i] >= 200]
    return glass | np.isin(labels, holes)


def shrink(art: Image.Image, glass: np.ndarray, box: tuple, scale: float = SCALE) -> tuple[Image.Image, Image.Image | None]:
    """Crop to the drawing, scale, harden every edge but the glass."""
    art = art.crop(box)
    size = (max(1, round(art.width * scale)), max(1, round(art.height * scale)))
    small = art.resize(size, Image.BOX)  # Pillow premultiplies RGBA, so no dark fringe
    a = np.asarray(small).copy()
    if glass.any():
        g = Image.fromarray((glass[box[1]:box[3], box[0]:box[2]] * 255).astype(np.uint8)).resize(size, Image.BOX)
        pane = np.asarray(g) >= 128
    else:
        pane = np.zeros(a.shape[:2], bool)
    solid = ~pane
    a[..., 3] = np.where(solid, np.where(a[..., 3] >= 128, 255, 0), a[..., 3])
    out = Image.fromarray(a, "RGBA")
    mask = None
    if pane.any():
        m = np.zeros(a.shape, np.uint8)
        m[pane] = (255, 255, 255, 255)
        mask = Image.fromarray(m, "RGBA")
    return out, mask


def stained_panes(small: Image.Image) -> Image.Image:
    """Only the coloured panes of an opaque stained glass drawing, and the leading between.

    Teal and green are only ever glass, so they mark out where the panes are; amber is
    close to the wood, so it only counts with them on three sides, and only when yellower than wood.
    """
    a = np.asarray(small).copy()
    r, g, b = (a[..., i].astype(int) for i in range(3))
    opaque = a[..., 3] > 0
    cool = opaque & (g > r + 4)
    amber = opaque & (r >= g) & (r > 150) & ((g - b) * 100 >= (r - b) * 52)
    lead = opaque & (np.maximum(np.maximum(r, g), b) < 90) & (r - b < 22)
    left = np.maximum.accumulate(cool, 1)
    right = np.maximum.accumulate(cool[:, ::-1], 1)[:, ::-1]
    up = np.maximum.accumulate(cool, 0)
    down = np.maximum.accumulate(cool[::-1], 0)[::-1]
    keep = cool | ((amber | lead) & (left.astype(int) + right + up + down >= 3))
    # Corner panes and the blended pixels round each one: amber-coloured, touching a pane.
    yellowish = opaque & (r > 90) & ((g - b) * 100 >= (r - b) * 45)
    for _ in range(4):
        near = np.zeros_like(keep)
        for d in (1, 2):  # 2 steps over a line of leading
            near[d:] |= keep[:-d]
            near[:-d] |= keep[d:]
            near[:, d:] |= keep[:, :-d]
            near[:, :-d] |= keep[:, d:]
        keep |= near & yellowish
    a[~keep] = 0
    return Image.fromarray(a, "RGBA")


def icon(front: Image.Image, mask: Image.Image | None) -> Image.Image:
    if mask is None:
        return front
    w, h = front.size
    ramp = np.linspace(0, 1, h)[:, None, None]
    sky = (np.array(SKY_TOP) * (1 - ramp) + np.array(SKY_BOTTOM) * ramp).repeat(w, 1)
    sky = np.dstack([sky, np.asarray(mask)[..., 3:]]).astype(np.uint8)
    out = Image.fromarray(sky, "RGBA")
    out.alpha_composite(front)
    return out


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.png"):
        old.unlink()
    for wid, name in WINDOWS.items():
        for view, suffix in (("Front", ""), ("Angle", "_edge")):
            if not (SRC / f"{name}_{view}.png").exists():
                print(f"  {wid}{suffix}: no {view} drawing yet")
                continue
            art = Image.open(SRC / f"{name}_{view}.png").convert("RGBA")
            alpha = np.asarray(art)[..., 3]
            glass = glass_mask(alpha)
            box = Image.fromarray(((alpha >= 128) | glass).astype(np.uint8) * 255).getbbox()
            height = HEIGHTS.get((wid, view))
            scale = height / (box[3] - box[1]) if height else SCALE
            small, mask = shrink(art, glass, box, scale)
            small.save(OUT / f"{wid}{suffix}.png")
            if mask is not None:
                mask.save(OUT / f"{wid}{suffix}_glass.png")
            if wid in STAINED:
                stained_panes(small).save(OUT / f"{wid}{suffix}_panes.png")
            if view == "Front":
                icon(small, mask).save(OUT / f"{wid}_icon.png")
            print(f"  {wid}{suffix}: {small.size[0]}x{small.size[1]}, "
                  f"{'glass ' + str(int(np.asarray(mask)[..., 3].astype(bool).sum())) + 'px' if mask else 'no glass'}")


if __name__ == "__main__":
    main()
    if "--dry-run" not in sys.argv:
        import harmonise
        harmonise.run()  # onto the den's one look; see context/den-art-style.md
