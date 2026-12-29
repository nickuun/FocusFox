"""The room's own window, shelf and lamp as finds.

    python tools/room_fixtures.py

They used to be painted into every wallpaper. This turns the cut-outs in
assets/den_items/fixtures/ into what den_catalog.gd's FIXTURES use:

  *_2x.png       the room's art is drawn at two pixels per design pixel, and these keep that
                 (DenCatalog.art() shows a _2x picture at half size), so nothing goes soft
  window_side    given the top rail it never had: the painting ran off the top of the room.
                 It hangs with that part out of sight until it's pulled down
  *_glass_2x     where the sky shows through

Sizes and corners are even, so each piece starts exactly where it was painted. The spots are
the FIXTURES' default_x / default_y; if a crop changes here, change those too.
"""
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import harmonise

DIR = Path(__file__).resolve().parent.parent / "assets/den_items/fixtures"
WINDOW_AT = 65          # where the window's cut-out sat in the room, x
WINDOW_X = (64, 360)    # what to keep of it: up to the corner, without the shadow's tail
TOP = 62                # how much taller the finished window is


def big_blobs(mask, least):
    seen, keep = np.zeros_like(mask), np.zeros_like(mask)
    h, w = mask.shape
    for sy, sx in zip(*np.nonzero(mask)):
        if seen[sy, sx]:
            continue
        seen[sy, sx] = True
        todo, blob = deque([(sy, sx)]), []
        while todo:
            y, x = todo.popleft()
            blob.append((y, x))
            for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    todo.append((ny, nx))
        if len(blob) >= least:
            ys, xs = zip(*blob)
            keep[list(ys), list(xs)] = True
    return keep


def glass_mask(rgba):
    """The panes: the big pale-blue areas, crept out over the pale rim round them."""
    r, g, b, a = (rgba[..., i].astype(int) for i in range(4))
    keep = big_blobs((b > r + 40) & (b > g + 5) & (b > 170) & (r > 110) & (a > 250), 4000)
    rim = (b >= r - 15) & ((r + g + b) > 330) & (a > 250)
    for _ in range(16):
        grown = keep.copy()
        grown[1:] |= keep[:-1]
        grown[:-1] |= keep[1:]
        grown[:, 1:] |= keep[:, :-1]
        grown[:, :-1] |= keep[:, 1:]
        keep |= grown & rim
    return Image.fromarray((keep * 255).astype("uint8")).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.8))


def window():
    src = np.asarray(Image.open(DIR / "window.png").convert("RGBA"))
    h = src.shape[0]
    w = WINDOW_X[1] - WINDOW_X[0]
    out = np.zeros((h + TOP, w, 4), np.uint8)
    x0 = WINDOW_AT - WINDOW_X[0]
    n = min(w - x0, src.shape[1])
    out[TOP:, x0:x0 + n] = src[:, :n]
    # The sides carry on up, mirrored; then the bottom rail, upside down, closes the top.
    out[:TOP] = out[TOP + 1:TOP * 2 + 1][::-1]
    solid = out[..., 3] > 250
    left, right = np.nonzero(solid[TOP + 100])[0][[0, -1]]
    for x in range(w):
        if not left <= x <= right:
            out[:TOP, x] = 0
            continue
        top = round(TOP - 42 - 0.07 * (x - left))        # the room's perspective, that high up
        foot = np.nonzero(solid[:, x])[0].max()
        rail = 30
        out[:top, x] = 0
        out[top:top + rail, x] = out[foot - rail + 1:foot + 1, x][::-1]
        if out[TOP + 40, x, 2] > 150 and out[TOP + 40, x, 2] > int(out[TOP + 40, x, 0]) + 25:   # over the glass
            out[top + rail - 1:top + rail + 3, x, :3] = (70, 25, 15)
    out[TOP:TOP + 3, right + 1:] = 0
    glass = glass_mask(out)
    Image.fromarray(out).save(DIR / "window_side_icon_2x.png")
    pane = Image.new("RGBA", glass.size, (255, 255, 255, 0))
    pane.putalpha(glass)
    pane.save(DIR / "window_side_glass_2x.png")
    out[..., 3] = np.minimum(out[..., 3], 255 - np.asarray(glass))
    Image.fromarray(out).save(DIR / "window_side_2x.png")
    print("window", glass.size)


def pad(name, box, to):
    im = Image.open(DIR / name).convert("RGBA")
    out = Image.new("RGBA", box, (0, 0, 0, 0))
    out.paste(im, to)
    return out


def shelf():
    """Drawn here, at the room's own pixel size, in the window's wood. The shelf cut out of
    the old wallpaper was smeared, had its left end sliced off and carried half a shadow."""
    out = Image.new("RGBA", (157, 51), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    line, dark, shade, wood, light, top = [(62, 28, 22), (108, 62, 47), (132, 78, 58), (160, 102, 76), (178, 118, 88), (198, 140, 106)]
    for x in (20, 119):  # the brackets, a little narrower at the foot
        for y in range(17, 44):
            inset = round(3 * (y - 17) / 26)
            left, right = x + inset, x + 17 - inset
            d.line([(left, y), (right, y)], fill=dark if y < 21 else shade)
            if y > 21:
                d.line([(left + 1, y), (left + 2, y)], fill=wood)
            d.line([(right - 3, y), (right, y)], fill=dark)
            d.point([(left, y), (right, y)], fill=line)
        d.rectangle([x + 2, 40, x + 15, 43], fill=wood, outline=line)
    for y in range(1, 6):  # the top, seen a little from above
        d.line([(6 - y, y), (150 + y, y)], fill=top)
    d.rectangle([0, 6, 156, 17], fill=wood)
    d.line([(1, 6), (155, 6)], fill=light)
    d.rectangle([1, 15, 155, 16], fill=shade)
    for x, y, n in ((9, 9, 26), (30, 12, 18), (52, 10, 34), (80, 13, 22), (97, 9, 17), (110, 11, 30), (134, 13, 14)):
        d.line([(x, y), (x + n, y)], fill=shade)  # the grain
        d.line([(x + 4, y + 1), (x + n - 5, y + 1)], fill=light)
    d.line([(5, 1), (151, 1)], fill=line)
    for y in range(1, 6):
        d.point([(6 - y, y), (150 + y, y)], fill=line)
    d.line([(0, 6), (0, 17)], fill=line)
    d.line([(156, 6), (156, 17)], fill=line)
    d.line([(0, 17), (156, 17)], fill=line)
    out.resize((314, 102), Image.NEAREST).save(DIR / "shelf_2x.png")


if __name__ == "__main__":
    window()
    shelf()
    pad("lamp.png", (126, 180), (0, 0)).save(DIR / "lamp_side_2x.png")
    harmonise.run()
