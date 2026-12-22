"""Writes the 2026-12-09 room queue: empty wallpapers, floorboards, their drawer icons, rugs in
Kayleigh's style, and windows, shelves and lamps as separate pieces (they are going to be placeable).

    python art/queues/make_2026-12-09-room.py

Walls and floors are full-room images (3904x1088, context/room-art-spec.md), repainted from the
plain room at resolution 2048 so the corners, floor line and perspective stay on the template.
Walls are EMPTY (no window, shelves or lamp): those come back as separate pieces. Every wall and
floor take gets its own icon, made from that take, in the style of Kayleigh's wallpaper icons.
"""
import json
from pathlib import Path
import numpy as np
from PIL import Image

GAME = Path(__file__).resolve().parents[2]
HERE = Path(__file__).parent
PREP = GAME / "art/forge/refs/room"
GREEN = (0, 177, 64)
PLAIN_WALL = "assets/main_menu/backgrounds/White Wall.jpeg"
PLAIN_FLOOR = "assets/main_menu/backgrounds/wide-background.png"
WALL_ICON = "assets/main_menu/Background and Floor Icons/BG Icons/Red Brick Wall Icon.png"
S3 = [1, 2, 3]

STYLE = "Same soft painterly cosy illustration style as the image. "
CUTOUT = " One single isolated object on a flat solid chroma green background, the whole object visible with a margin, no shadow, no text."


def key_white(src, name, width):
    """A rug delivered on white, keyed to transparent and scaled down for upload."""
    im = Image.open(GAME / src).convert("RGB")
    a = np.asarray(im).astype(int)
    alpha = np.where(a.min(-1) >= 245, 0, 255).astype(np.uint8)
    out = Image.fromarray(np.dstack([a.astype(np.uint8), alpha]), "RGBA")
    out = out.crop(out.getbbox())
    out = out.resize((width, round(out.height * width / out.width)), Image.LANCZOS)
    out.save(PREP / f"{name}.png")
    return f"art/forge/refs/room/{name}.png"


def on_green(crop, name, size):
    """A fixture crop scaled into a green canvas: sets the shape of the result."""
    src = Image.open(PREP / f"{crop}-crop.png").convert("RGB")
    w, h = size
    scale = min(w * 0.7 / src.width, h * 0.7 / src.height)
    src = src.resize((round(src.width * scale), round(src.height * scale)), Image.LANCZOS)
    canvas = Image.new("RGB", size, GREEN)
    canvas.paste(src, ((w - src.width) // 2, (h - src.height) // 2))
    canvas.save(PREP / f"{name}.png")
    return f"art/forge/refs/room/{name}.png"


def edit(name, prompt, image, seeds, category, ref=None, reduce=False, resolution=None):
    j = {"name": name, "kind": "edit", "category": category, "image": image, "prompt": prompt, "seeds": list(seeds),
         "reduce": reduce}
    if ref:
        j["ref"] = ref
    if resolution:
        j["resolution"] = resolution
    return j


ICON = {"painted": True, "canvas": [1200, 800], "anchor_height": 760}

WALLS = [
    ("w1-moths-moons", "dusty sage green covered in small cream and gold moths and tiny crescent moons, an evenly repeating vintage print", "Sage Moths"),
    ("w2-starry-night", "deep navy blue covered in small gold constellations, tiny stars and crescent moons, an evenly repeating print", "Starry Night"),
    ("w3-fox-fern", "warm cream woodland print of little sleeping orange foxes curled among green ferns and tiny mushrooms, evenly repeating", "Fox & Fern"),
]
FLOORS = [
    ("f1-herringbone", "honey-coloured oak herringbone parquet, the zig-zag rows running back toward the far wall"),
    ("f2-chevron-walnut", "dark walnut chevron parquet with crisp V-shaped rows pointing toward the far wall, a soft sheen"),
    ("f3-whitewashed", "wide whitewashed pale oak floorboards with soft grey grain and a few knots, long planks running left to right"),
]
RUGS = [
    ("r1-sage-checker", "a sage green and cream checkerboard rug with a short cream fringe at both ends"),
    ("r2-round-jute", "a round woven jute rug in natural honey and tan rings"),
    ("r3-kilim-stripes", "a kilim rug with bold rainbow stripes in rust, mustard, teal and plum, tassels at both ends"),
    ("r4-mushroom", "a cottagecore rug in cream with little red toadstools, ferns and a scalloped green border"),
    ("r5-moroccan", "a faded terracotta Moroccan rug with a cream trellis pattern and a long fringe"),
    ("r6-plum-moths", "a dark plum gothic rug with a gold border and pale moths in the corners"),
]
FIXTURES = [  # (name, prompt, crop, prep size, reduce)
    ("x1-window-sash", "a tall old wooden sash window seen at the same angle on the same side wall, honey wood frame, four panes, a little sill", "window", (640, 1024)),
    ("x2-window-arched", "an arched window seen at the same angle on the same side wall, dark wood frame with a rounded top and small panes", "window", (640, 1024)),
    ("x3-window-round", "a round porthole window seen at the same angle on the same side wall, thick honey wood frame divided into four panes", "window", (640, 1024)),
    ("x4-shelf-plank", "a single rustic floating plank shelf with chunky dark iron brackets, front view", "shelf", (1024, 384)),
    ("x5-shelf-scalloped", "a single cream painted wooden shelf with a scalloped front edge and curly brackets, front view", "shelf", (1024, 384)),
    ("x6-shelf-walnut", "a single slim walnut shelf with a brass rail along its front and neat brass brackets, front view", "shelf", (1024, 384)),
    ("x7-lamp-tulip", "a small wall sconce with a frosted pink glass tulip shade on a brass arm, lit softly", "lamp", (512, 640)),
    ("x8-lamp-lantern", "a small black iron lantern wall sconce with a warm candle glow", "lamp", (512, 640)),
    ("x9-lamp-moon", "a small wall lamp shaped like a glowing crescent moon on a little brass bracket", "lamp", (512, 640)),
]
FIX_REDUCE = {"window": {"painted": True, "canvas": [320, 576], "anchor_height": 540},
              "shelf": {"painted": True, "canvas": [352, 112], "anchor_height": 88},
              "lamp": {"painted": True, "canvas": [160, 192], "anchor_height": 150}}


def jobs():
    PREP.mkdir(parents=True, exist_ok=True)
    out = []
    for key, pattern, label in WALLS:
        out.append(edit(key, STYLE + "Remove the window, the two wooden shelves and the small wall lamp completely. Wallpaper the whole back "
                        f"wall and both side walls with one continuous new patterned wallpaper: {pattern}. The motifs are large and clearly visible, "
                        "each about the size of a hand, like the bold patterned wallpapers in a cosy illustrated room, evenly lit and "
                        "not dark. Where the window, shelves and "
                        "lamp were there is only wallpaper now. Keep the corners, the perspective of the side walls and the soft lighting "
                        "exactly as they are. The floor stays exactly as it is.", PLAIN_WALL, S3, "wall", resolution=2048))
    for key, pattern in FLOORS:
        out.append(edit(key, STYLE + f"Repaint only the floor as {pattern}, in the same perspective, soft warm light. Keep everything above "
                        "the floor line exactly as it is.", PLAIN_FLOOR, S3, "floor", resolution=2048))
    # one icon per take, made from that take
    for key, pattern, label in WALLS:
        for s in S3:
            out.append(edit(f"{key}-icon-t{s}", "Keep this exact rolled wallpaper icon: the same shape, the roll with its curl on the left, the "
                            f"chunky black outline and the same size. Replace only the brick pattern with the wallpaper from image 2: {pattern}. "
                            "Flat chroma green background, no text.", WALL_ICON, [1], "icon", ref=[f"@{key}-s{s}"], reduce=ICON))
    for key, pattern in FLOORS:
        for s in S3:
            out.append(edit(f"{key}-icon-a-t{s}", "Turn this rolled wallpaper icon into a floor sample icon in exactly the same style: a flat "
                            f"rectangular swatch of the floor from image 2 ({pattern}) seen from straight above, with its bottom-right corner "
                            "curling up, the same chunky black outline. Flat chroma green background, no text.",
                            WALL_ICON, [1], "icon", ref=[f"@{key}-s{s}"], reduce=ICON))
            out.append(edit(f"{key}-icon-b-t{s}", "Turn this rolled wallpaper icon into a floor tile icon in exactly the same style: a small "
                            f"square piece of the floor from image 2 ({pattern}) seen at a slight angle from above, showing its thickness at "
                            "the front edge, the same chunky black outline. Flat chroma green background, no text.",
                            WALL_ICON, [1], "icon", ref=[f"@{key}-s{s}"], reduce=ICON))
    persian = key_white("assets/main_menu/environment/static_src/rugs/Persian Rug Green.jpeg", "rug-persian", 1360)
    modern = key_white("assets/main_menu/environment/static_src/rugs/Modern Rug.jpeg", "rug-modern", 1360)
    for i, (key, what) in enumerate(RUGS):
        out.append(edit(key, f"Replace this rug with {what}, drawn at exactly the same low viewing angle, size and painterly style as "
                        "image 1 and image 2." + CUTOUT, persian if i % 2 == 0 else modern, S3, "rug",
                        ref=[modern if i % 2 == 0 else persian],
                        reduce={"painted": True, "canvas": [1000, 560], "anchor_height": 540}))
    for key, what, crop, size in FIXTURES:
        glass = " The glass panes are flat solid chroma green so the sky can show through." if crop == "window" else ""
        out.append(edit(key, STYLE + f"Replace this with {what}, the same size and lighting." + glass + CUTOUT,
                        on_green(crop, f"{crop}-green", size), S3, "fixture", reduce=FIX_REDUCE[crop]))
    return out


if __name__ == "__main__":
    q = {"batch": "experiments-2026-12-09e-room", "prefix": {"edit": ""},
         "title": "Room: empty wallpapers, floorboards and their drawer icons, rugs in Kayleigh's style, placeable windows, shelves and lamps",
         "jobs": jobs()}
    (HERE / "2026-12-09e-room.json").write_text(json.dumps(q, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(len(q["jobs"]), "experiments", sum(len(j["seeds"]) for j in q["jobs"]), "jobs")
