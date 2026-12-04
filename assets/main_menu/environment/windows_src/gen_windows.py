"""Three window finds for the den's back wall, at game size (1 px = 1 art pixel).

Each window is two images on one canvas:
  frame.png  the wooden frame, mullions, sill, with the glass left see-through
             (plus a faint cast shadow and sheen over the glass, semi-transparent)
  glass.png  the glass alone, opaque: the game masks the live sky with it

Wood ramp sampled off the corner window painted into every wallpaper, so the new
windows read as the same joinery. Light from the upper left, like the rest of the den.
Outline is the ramp's darkest step (selective outline), never black.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(sys.argv[1])


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.uint8)


WOOD = [hexc(c) for c in ("#3e2219", "#5a3a2d", "#713b23", "#894d37", "#9f6a48", "#b98760", "#d0a47c")]
SKY = hexc("#b3d6ec")


def shift(m, dy, dx):
    """m moved by (dy, dx); what comes in from the edge is False."""
    out = np.zeros_like(m)
    h, w = m.shape
    out[max(0, dy):h + min(0, dy), max(0, dx):w + min(0, dx)] = m[max(0, -dy):h + min(0, -dy), max(0, -dx):w + min(0, -dx)]
    return out


def grid(h, w):
    return np.mgrid[0:h, 0:w].astype(float)


def paint(outer, opening, bars, sill=None, grain_axis=0, seed=1):
    """Frame = outer minus opening, plus bars across the opening. Returns (frame RGBA, glass mask)."""
    h, w = outer.shape
    frame = (outer & ~opening) | (bars & opening)
    if sill is not None:
        frame |= sill
    glass = opening & ~bars
    rgb = np.zeros((h, w, 3), np.uint8)
    idx = np.full((h, w), 4)

    rng = np.random.default_rng(seed)
    # Grain: broken streaks running along the wood, one step darker. Each line of pixels
    # gets a few long dashes rather than speckle, which reads as grain at this size.
    lines, along = (w, h) if grain_axis == 0 else (h, w)
    g = np.zeros((lines, along), bool)
    for i in range(lines):
        if rng.random() < 0.3:
            pos = 0
            while pos < along:
                run = int(rng.integers(4, 14))
                if rng.random() < 0.45:
                    g[i, pos:pos + run] = True
                pos += run + int(rng.integers(2, 8))
    grain = g.T if grain_axis == 0 else g
    idx = np.where(grain, 3, idx)

    out_tl = frame & (~shift(frame, 1, 0) | ~shift(frame, 0, 1))      # nothing above or left
    out_br = frame & (~shift(frame, -1, 0) | ~shift(frame, 0, -1))    # nothing below or right
    # Faces round the glass: the glass above/left of a frame pixel means that pixel is a
    # bottom/right edge of the opening, facing up-left into the light. And vice versa.
    lit_by_glass = frame & (shift(glass, 1, 0) | shift(glass, 0, 1))
    shaded_by_glass = frame & (shift(glass, -1, 0) | shift(glass, 0, -1))
    idx = np.where(out_tl | lit_by_glass, 6, idx)
    idx = np.where(out_tl & shift(out_tl, 1, 0) & shift(out_tl, 0, 1), 5, idx)
    idx = np.where(out_br | shaded_by_glass, 2, idx)
    # A rebate one pixel back from the glass on the top/left sides: the opening's depth.
    rebate = frame & ~lit_by_glass & ~shaded_by_glass & (shift(glass, 2, 0) | shift(glass, 0, 2)) & ~(shift(glass, -2, 0) | shift(glass, 0, -2))
    idx = np.where(rebate, 3, idx)
    if sill is not None:
        top_face = sill & ~shift(sill, 1, 0) | (sill & ~shift(frame & ~sill, 1, 0) & shift(sill, 1, 0) & ~shift(sill, 2, 0))
        idx = np.where(sill & ~shift(sill, 1, 0), 6, idx)
        idx = np.where(sill & shift(sill, 1, 0) & ~shift(sill, 2, 0), 5, idx)
        idx = np.where(sill & ~shift(sill, -1, 0), 1, idx)
    # Selective outline round the outside only.
    outside = ~frame & ~glass
    rim = frame & (shift(outside, 1, 0) | shift(outside, -1, 0) | shift(outside, 0, 1) | shift(outside, 0, -1))
    idx = np.where(rim, 0, idx)
    idx = np.where(rim & (shift(frame, 1, 0) & shift(frame, 0, 1)) & ~(shift(frame, -1, 0) & shift(frame, 0, -1)), 1, idx)

    for i, c in enumerate(WOOD):
        rgb[idx == i] = c
    a = np.where(frame, 255, 0).astype(np.uint8)

    # The frame casts a little shadow onto the glass along its top and left inner edges.
    shadow = glass & (shift(frame, 1, 0) | shift(frame, 0, 1) | shift(frame, 2, 0) | shift(frame, 0, 2))
    rgb[shadow] = WOOD[0]
    a[shadow] = 70
    # A faint diagonal sheen on the glass, upper left.
    yy, xx = grid(h, w)
    band = ((xx + yy) % 46 < 3) & ((xx + yy) < min(h, w) * 0.9)
    sheen = glass & band & ~shadow
    rgb[sheen] = (255, 255, 255)
    a[sheen] = 38

    # Layers for the Aseprite source: everything opaque, softness from layer opacity.
    def layer(mask, colour):
        return Image.fromarray(np.dstack([np.broadcast_to(np.array(colour, np.uint8), (h, w, 3)),
                                          np.where(mask, 255, 0).astype(np.uint8)]), "RGBA")
    layers = {
        "frame": Image.fromarray(np.dstack([rgb, np.where(frame, 255, 0).astype(np.uint8)]), "RGBA"),
        "shade": layer(shadow, WOOD[0]),
        "sheen": layer(sheen, (255, 255, 255)),
    }
    frame_img = Image.fromarray(np.dstack([rgb, a]), "RGBA")
    glass_img = Image.fromarray(np.dstack([np.full((h, w, 3), 255, np.uint8), np.where(glass, 255, 0).astype(np.uint8)]), "RGBA")
    layers["glass"] = glass_img
    return frame_img, glass_img, layers


def arched():
    w, h = 96, 136
    yy, xx = grid(h, w)
    cx, r_out, r_in = (w - 1) / 2, 44.0, 36.5
    top = 4 + r_out
    body_bottom = h - 12
    def arch(r, left, right, top_y, bottom):
        circ = ((xx - cx) ** 2 + (yy - top_y) ** 2 <= r * r) & (yy <= top_y)
        rect = (xx >= left) & (xx <= right) & (yy >= top_y) & (yy <= bottom)
        return circ | rect
    outer = arch(r_out, cx - r_out, cx + r_out, top, body_bottom)
    opening = arch(r_in, cx - r_in, cx + r_in, top, body_bottom - 7)
    bars = (np.abs(xx - cx) <= 1.5) | (np.abs(yy - (top + 18)) <= 1.5)
    # Spokes in the fanlight.
    for ang in (-50, 50):
        t = np.deg2rad(ang)
        d = np.abs((xx - cx) * np.cos(t) - (yy - top) * np.sin(t))
        bars |= (d <= 1.2) & (yy <= top)
    bars &= opening
    sill = (yy >= body_bottom - 1) & (yy <= body_bottom + 7) & (xx >= 1) & (xx <= w - 2)
    return paint(outer, opening, bars, sill, grain_axis=1, seed=3)


def round_window():
    w = h = 74
    yy, xx = grid(h, w)
    c = (w - 1) / 2
    d2 = (xx - c) ** 2 + (yy - c) ** 2
    outer = d2 <= 36.0 ** 2
    opening = d2 <= 28.5 ** 2
    bars = ((np.abs(xx - c) <= 1.5) | (np.abs(yy - c) <= 1.5)) & opening
    return paint(outer, opening, bars, None, grain_axis=0, seed=5)


def sash():
    w, h = 78, 150
    yy, xx = grid(h, w)
    body_bottom = h - 12
    outer = (xx >= 4) & (xx <= w - 5) & (yy >= 2) & (yy <= body_bottom)
    opening = (xx >= 11) & (xx <= w - 12) & (yy >= 9) & (yy <= body_bottom - 7)
    mid_y = (9 + body_bottom - 7) / 2
    # The meeting rail is chunkier than the glazing bars, as on a real sash.
    bars = (np.abs(yy - mid_y) <= 2.5) | (np.abs(xx - (w - 1) / 2) <= 1.0)
    bars |= (np.abs(yy - (9 + mid_y) / 2) <= 1.0) | (np.abs(yy - (mid_y + body_bottom - 7) / 2) <= 1.0)
    bars &= opening
    sill = (yy >= body_bottom - 1) & (yy <= body_bottom + 7) & (xx >= 0) & (xx <= w - 1)
    return paint(outer, opening, bars, sill, grain_axis=1, seed=7)


def preview(frame, glass, sky):
    w, h = frame.size
    bg = Image.new("RGBA", (w + 16, h + 16), (233, 214, 188, 255))
    s = Image.new("RGBA", (w, h), tuple(sky) + (255,))
    s.putalpha(glass.getchannel("A"))
    bg.alpha_composite(s, (8, 8))
    bg.alpha_composite(frame, (8, 8))
    return bg


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    tiles = []
    for name, fn in (("arched_window", arched), ("round_window", round_window), ("sash_window", sash)):
        frame, glass, layers = fn()
        d = OUT / name
        d.mkdir(exist_ok=True)
        frame.save(d / "frame.png")
        glass.save(d / "glass.png")
        for lname, im in layers.items():
            im.save(d / f"layer_{lname}.png")
        tiles.append(preview(frame, glass, SKY))
        tiles.append(preview(frame, glass, hexc("#0e1438")))
    W = sum(t.width for t in tiles)
    H = max(t.height for t in tiles)
    sheet = Image.new("RGBA", (W, H), (233, 214, 188, 255))
    x = 0
    for t in tiles:
        sheet.alpha_composite(t, (x, 0))
        x += t.width
    sheet.resize((W * 3, H * 3), Image.NEAREST).save(OUT / "sheet.png")
    print("ok")
