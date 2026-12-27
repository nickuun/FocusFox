"""Guides and queue for the missing side-wall views (and two missing front views).

    python art/queues/make_2026-12-27-side-views.py

Each job gets ONE picture: the item's own front view already warped into the perspective of
Kayleigh's angled windows (top edge down 0.12, sill up 0.17, a little narrower). Giving the
generator a finished angled window as a second picture made it copy that window instead
(batch 2026-12-22e).
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
GUIDES = ROOT / "art/queues/guides_2026-12-27"
GREEN = (0, 255, 0)
WIN = "assets/background/Windows/"
STILL = "assets/den_items/static/"
CUT = "assets/den_items/static_src/wall_2026_12_25/"
FIX = "assets/den_items/fixtures/"


def solve(dst, src):
    rows = []
    for (x, y), (u, v) in zip(dst, src):
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
    return np.linalg.solve(np.array(rows, float), np.array(src, float).ravel())


def load(path):
    im = Image.open(ROOT / path).convert("RGBA")
    if path.startswith(FIX):  # without the shadow it was cut out with
        im.putalpha(im.getchannel("A").point(lambda a: 0 if a < 200 else a))
    im = im.crop(im.getchannel("A").point(lambda a: 255 if a > 20 else 0).getbbox())
    return im


def fit(im, box):
    k = min(box[0] / im.width, box[1] / im.height)
    how = Image.NEAREST if k > 2 else Image.LANCZOS
    return im.resize((round(im.width * k), round(im.height * k)), how)


def warp(im, squeeze=0.82, top=0.12, bottom=0.17):
    w = round(im.width * squeeze)
    a, b = w * top, w * bottom
    quad = [(0, 0), (w, a), (w, im.height - b), (0, im.height)]
    return im.transform((w, im.height), Image.PERSPECTIVE,
                        solve(quad, [(0, 0), (im.width, 0), (im.width, im.height), (0, im.height)]), Image.BICUBIC)


def save(name, im, size):
    out = Image.new("RGBA", size, GREEN + (255,))
    out.alpha_composite(im, ((size[0] - im.width) // 2, (size[1] - im.height) // 2))
    GUIDES.mkdir(exist_ok=True)
    out.convert("RGB").save(GUIDES / f"{name}.png")
    return f"art/queues/{GUIDES.name}/{name}.png"


END = (" Same painterly storybook pixel art style, dark brown outline, colours and lighting as the image. One single"
       " isolated {what}, all of it visible with a margin, on a flat solid chroma green background, no wall, no shadow, no text.")
SIDE = ("Redraw this {what} as a solid three-dimensional object fixed to a wall on the left that recedes away to the right. Keep its"
        " exact design, outline shape, perspective and position from the image: the left edge is nearer and taller, the right edge is"
        " further away and shorter. ")
jobs = []


def add(name, image, prompt, what):
    jobs.append({"name": name, "kind": "edit", "category": "prop", "image": image, "prompt": prompt + END.format(what=what),
                 "seeds": [1, 2], "reduce": False, "resolution": 1024})


for name, path, look in [
    ("sash", STILL + "windows/sash_window.png", "tall sash window"),
    ("arched", STILL + "windows/arched_window.png", "arched window"),
    ("round", STILL + "windows/round_window.png", "round window"),
    ("porthole", WIN + "Round Porthole Window_Front.png", "round wooden porthole window"),
    ("gothic-dormer", WIN + "Gothic Dormer Window_Front.png", "gothic dormer window"),
    ("triangle-dormer", WIN + "Triangle Dormer Window_Front.png", "triangular attic window"),
    ("shoji", WIN + "Shoji Window_Front.png", "shoji window"),
    ("victorian-sash", WIN + "Victorian Sash Window_Front.png", "Victorian sash window"),
    ("stained-glass", WIN + "Stained Glass Window_Front.png", "stained glass window"),
]:
    glass = "Keep the coloured glass exactly as it is." if name == "stained-glass" else \
        "The glass panes stay flat solid chroma green so the sky can show through."
    add(f"s1-{name}-side", save(name, warp(fit(load(path), (700, 960))), (896, 1184)),
        SIDE.format(what=look) + "Give the frame real thickness: the inside face of the frame on the right shows, and the sill sticks"
        " out from the wall. " + glass, look)

for name, path, look in [
    ("plank-shelf", CUT + "Plank Shelf.png", "wooden plank wall shelf"),
    ("scalloped-shelf", CUT + "Scalloped Shelf.png", "scalloped wall shelf"),
    ("walnut-shelf", CUT + "Walnut Shelf.png", "walnut wall shelf"),
    ("room-shelf", FIX + "shelf_top.png", "wooden wall shelf with two brackets"),
]:
    flat = fit(load(path), (1150, 420))
    w, h = round(flat.width * 0.6), flat.height
    rise = round(w * 0.12)
    # long and low, so both edges climb towards the corner and it shrinks as it goes
    front = flat.transform((w, h + rise), Image.PERSPECTIVE,
                           solve([(0, rise), (w, 0), (w, round(h * 0.72)), (0, rise + h)],
                                 [(0, 0), (flat.width, 0), (flat.width, h), (0, h)]), Image.BICUBIC)
    # the end nearest you, sticking out from the wall on its left
    a = np.asarray(front)
    col = a[:, 20:40]
    solid = np.nonzero((col[..., 3] > 128).any(1))[0]
    y0, y1 = int(solid.min()), int(solid.max())
    shade = tuple(int(v * 0.8) for v in np.median(col[col[..., 3] > 128][:, :3], 0)) + (255,)
    deep = 90
    im = Image.new("RGBA", (front.width + deep, front.height), (0, 0, 0, 0))
    im.alpha_composite(front, (deep, 0))
    ImageDraw.Draw(im).polygon([(0, y0 - 6), (deep + 24, y0), (deep + 24, y1), (0, y1 - 6)], fill=shade, outline=(60, 25, 15, 255))
    add(f"s2-{name}-side", save(name, im, (1184, 896)),
        SIDE.format(what=look) + "The shelf sticks out from the wall towards the right: its short near end faces us on the left, its long"
        " front edge runs away to the right, and its flat top shows as a thin strip. The brackets go back to the wall. ", look)

for name, path, look in [
    ("lantern-lamp", CUT + "Lantern Wall Lamp.png", "lantern wall lamp"),
    ("tulip-lamp", CUT + "Tulip Wall Lamp.png", "tulip wall lamp"),
    ("moon-lamp", CUT + "Moon Wall Lamp.png", "moon wall lamp"),
]:
    # These are already drawn from the side (wall plate on the right), so it's the front that's missing.
    add(f"f3-{name}-front", save(name, fit(load(path), (560, 900)), (896, 1184)),
        f"Redraw this {look} seen perfectly straight on from the front, symmetrical, fixed to the wall behind it: the same shade in the"
        " middle, the wall plate directly behind it and centred, the arm pointing at us and mostly hidden. Same design, colours and"
        " size. ", look)

# Front views for the two pieces that only have a side one.
w = load(FIX + "window.png")
frame = w.crop((8, 0, w.width - 26, w.height))
flat = frame.transform((420, 900), Image.PERSPECTIVE, solve([(0, 0), (420, 0), (420, 900), (0, 900)],
                       [(0, 0), (frame.width, 0), (frame.width, 436), (0, 545)]), Image.BICUBIC)
a = np.asarray(flat).copy()
blue = (a[..., 2].astype(int) > a[..., 0].astype(int) + 25) & (a[..., 2] > 150)
a[blue] = GREEN + (255,)
add("f1-corner-window-front", save("corner-window", Image.fromarray(a), (896, 1184)),
    "Redraw this wooden window seen perfectly straight on from the front, symmetrical: a tall plain brown wooden frame with a top rail,"
    " one horizontal bar across the middle and a simple bottom rail, two glass panes. Add the missing top rail so the frame is"
    " complete on all four sides. The glass panes are flat solid chroma green so the sky can show through. ", "window")
add("f2-room-lamp-front", save("room-lamp", fit(load(FIX + "lamp.png"), (560, 800)), (896, 1184)),
    "Redraw this wall lamp seen perfectly straight on from the front, symmetrical, fixed to the wall behind it: the same cream glass cup"
    " shade in the middle, the same round brown wooden wall plate directly behind and below it, the short arm hidden. The lamp is"
    " switched off, no glow. ", "wall lamp")

queue = {"batch": "experiments-2026-12-27-side-views",
         "title": "Side-wall views for the windows and shelves, plus front views for the lamps and the room's own window",
         "prefix": {"edit": ""}, "jobs": jobs}
(ROOT / "art/queues/2026-12-27-side-views.json").write_text(json.dumps(queue, indent=1), encoding="utf-8")
print(len(jobs), "jobs,", sum(len(j["seeds"]) for j in jobs), "pictures")
