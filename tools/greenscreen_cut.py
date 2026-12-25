"""Cut a generated piece off its green screen, at full size, ready for an importer.

    python tools/greenscreen_cut.py IN.png OUT.png [--plant] [--glass]

The review board's own cut runs after the art is shrunk and eats green leaves along with
the green screen. This works on the full-size frame instead, on two facts: the screen is
one flat colour, far more saturated than any leaf, and only pixels beside it carry its
spill. So:

  1. Screen = pixels close to the border's own colour. Gaps between leaves count too.
     Without --plant, any darker shade of that same green (a soft shadow) goes as well.
  2. The one or two pixels along the cut, a mix of art and screen, are trimmed.
  3. Pixels near the cut that are still too green take the colour of the nearest clean
     one. --plant is more forgiving, since leaves are allowed to be green.

--glass: screen fully enclosed by the piece becomes window glass, a faint see-through
lilac like Kayleigh's panes, which is what window_import.py looks for.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

GLASS_TINT = (205, 205, 238, 42)
SPECK = 60  # source pixels; a detached crumb smaller than this is dropped


def label(mask: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """4-connected patches of a mask, as (labels, sizes); 0 is outside it. Joins whole runs
    of pixels rather than single ones, which is what keeps it quick on full-size art."""
    h, w = mask.shape
    padded = np.zeros((h, w + 2), np.int8)
    padded[:, 1:-1] = mask
    step = np.diff(padded, axis=1)
    rows, starts = np.nonzero(step == 1)
    ends = np.nonzero(step == -1)[1]
    parent = list(range(len(rows)))

    def root(i: int) -> int:
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    first = np.searchsorted(rows, np.arange(h + 1)).tolist()
    s, e = starts.tolist(), ends.tolist()
    for y in range(1, h):
        a, a_end, b, b_end = first[y - 1], first[y], first[y], first[y + 1]
        while a < a_end and b < b_end:
            if s[a] < e[b] and s[b] < e[a]:
                parent[root(a)] = root(b)
            if e[a] < e[b]:
                a += 1
            else:
                b += 1
    ids = np.unique([root(i) for i in range(len(rows))], return_inverse=True)[1] + 1 if len(rows) else []
    labels = np.zeros((h, w), np.int32)
    for y, x0, x1, i in zip(rows.tolist(), s, e, ids):
        labels[y, x0:x1] = i
    sizes = np.bincount(labels.ravel())
    return labels, sizes


def grow(mask: np.ndarray, pixels: int) -> np.ndarray:
    im = Image.fromarray(mask.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(pixels * 2 + 1))
    return np.asarray(im) > 0


def spread(rgb: np.ndarray, known: np.ndarray, wanted: np.ndarray, reach: int = 24) -> None:
    """Paint `wanted` pixels with the nearest known colour, creeping out a pixel at a time."""
    known = known.copy()
    for _ in range(reach):
        for axis, shift in ((0, 1), (0, -1), (1, 1), (1, -1)):
            take = np.roll(known, shift, axis) & wanted & ~known
            rgb[take] = np.roll(rgb, shift, axis)[take]
            known |= take
        if not (wanted & ~known).any():
            break


def cut(im: Image.Image, plant: bool = False, glass: bool = False, fill: tuple | None = None) -> Image.Image:
    rgb = np.asarray(im.convert("RGB")).astype(np.int32)
    border = np.concatenate([rgb[:4].reshape(-1, 3), rgb[-4:].reshape(-1, 3), rgb[:, :4].reshape(-1, 3), rgb[:, -4:].reshape(-1, 3)])
    screen_colour = np.median(border, axis=0)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    screen = np.sqrt(((rgb - screen_colour) ** 2).sum(-1)) < 62
    if not plant:
        screen |= (g > 55) & (g > r * 3) & (g > b * 1.9)
    labels, sizes = label(screen)
    screen &= sizes[labels] >= 12

    solid = ~grow(screen, 1 if plant else 2)
    labels, sizes = label(solid)
    solid &= sizes[labels] >= SPECK

    # Spill: too green, and close enough to the cut for the screen to be the reason.
    excess = g - np.maximum(r, b)
    spill = solid & grow(~solid, 7) & ((excess > 62) if plant else (excess > 14))
    out = rgb.copy()
    spread(out, solid & ~spill, spill)
    rgba = np.dstack([out, np.where(solid, 255, 0)]).astype(np.uint8)
    rgba[~solid] = 0

    if glass or fill:
        labels, _ = label(~solid)
        edge = set(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]).tolist())
        inside = ~solid & ~np.isin(labels, sorted(edge))
        rgba[inside] = GLASS_TINT if glass else (*fill, 255)
    return Image.fromarray(rgba, "RGBA")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("src", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--plant", action="store_true", help="keep greens that belong to the piece")
    p.add_argument("--glass", action="store_true", help="enclosed screen becomes window glass")
    a = p.parse_args()
    a.out.parent.mkdir(parents=True, exist_ok=True)
    cut(Image.open(a.src), a.plant, a.glass).save(a.out)


if __name__ == "__main__":
    main()
