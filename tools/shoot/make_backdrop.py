"""Paint a staged, personal-info-free desktop for filming Focus Fox.

A soft wallpaper plus two generic 'work' windows (a writing app and a task list), baked
into one image the size of the primary screen. backdrop.py shows it full screen, under the
fox and the launcher, so trailer footage never shows anyone's real desktop.

    python tools/shoot/make_backdrop.py --size 2560x1600 --out build/shoot/backdrop.png
"""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONTS = Path("C:/Windows/Fonts")


def font(name, px):
    return ImageFont.truetype(str(FONTS / name), px)


def wallpaper(w, h):
    top, bottom = (24, 44, 66), (92, 84, 128)
    im = Image.new("RGB", (w, h))
    px = ImageDraw.Draw(im)
    for y in range(h):
        t = y / (h - 1)
        px.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    for cx, cy, r, col in [(0.78, 0.22, 0.30, (120, 170, 210, 70)), (0.15, 0.75, 0.35, (170, 130, 200, 60)),
                           (0.55, 0.95, 0.25, (240, 170, 140, 45))]:
        R = r * w
        g.ellipse([cx * w - R, cy * h - R, cx * w + R, cy * h + R], fill=col)
    glow = glow.filter(ImageFilter.GaussianBlur(w * 0.08))
    im = im.convert("RGBA")
    im.alpha_composite(glow)
    return im


def window(im, box, title, s):
    x0, y0, x1, y1 = box
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([x0 + 6 * s, y0 + 14 * s, x1 + 6 * s, y1 + 18 * s], 14 * s, fill=(0, 0, 0, 90))
    im.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(18 * s)))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle(box, 12 * s, fill=(250, 249, 247), outline=(210, 208, 204), width=max(1, s // 2))
    d.rounded_rectangle([x0, y0, x1, y0 + 44 * s], 12 * s, fill=(238, 236, 233))
    d.rectangle([x0, y0 + 30 * s, x1, y0 + 44 * s], fill=(238, 236, 233))
    d.text((x0 + 18 * s, y0 + 12 * s), title, font=font("segoeui.ttf", 15 * s), fill=(60, 60, 64))
    for i, glyph in enumerate(["✕", "▢", "—"]):
        d.text((x1 - (40 + i * 44) * s - 0, y0 + 10 * s), glyph, font=font("seguisym.ttf", 15 * s), fill=(90, 90, 96))
    return d


def wrap(d, text, f, width):
    lines, line = [], ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if d.textlength(trial, font=f) > width:
            lines.append(line)
            line = word
        else:
            line = trial
    return lines + [line]


ESSAY = [
    "Why we take breaks",
    "Attention isn't a tap you can leave running. Most of us can hold real focus for somewhere "
    "between twenty and fifty minutes before it starts to fray: we reread the same sentence, we "
    "check a tab we didn't need, we drift.",
    "The trick isn't to push through that. It's to plan for it. Work in short, honest blocks, "
    "then step away properly, stand up, look at something far away, make a cup of tea, and "
    "come back while the thread is still warm.",
    "It sounds too simple to matter. But a day built from small blocks has edges, and edges "
    "make it easier to start. The hardest part of a long task is rarely the middle; it's the "
    "first five minutes.",
    "So: one block at a time.",
]
TASKS = [(True, "Inbox zero"), (True, "Reply to Sam about Friday"), (False, "Essay draft: intro + section 1"),
         (False, "Chapter 4 notes"), (False, "Book dentist appointment"), (False, "Water the plants"),
         (False, "Portfolio: update case study")]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", default="2560x1600")
    ap.add_argument("--out", default="build/shoot/backdrop.png")
    a = ap.parse_args()
    w, h = map(int, a.size.split("x"))
    s = 2 if h >= 1400 else 1
    im = wallpaper(w, h)

    # Writing app, left. Its lower edge sits where the fox walks, so she crosses over it.
    bx = (int(w * 0.07), int(h * 0.09), int(w * 0.52), int(h * 0.80))
    d = window(im, bx, "Notes  ·  Why we take breaks", s)
    x, y = bx[0] + 64 * s, bx[1] + 96 * s
    d.line([(bx[0], bx[1] + 70 * s), (bx[2], bx[1] + 70 * s)], fill=(228, 226, 222), width=s)
    for tool, tx in [("B", 0), ("I", 34), ("U", 64), ("H1", 104), ("•", 150), ("“ ”", 180)]:
        d.text((bx[0] + (24 + tx) * s, bx[1] + 48 * s), tool, font=font("segoeuib.ttf", 13 * s), fill=(120, 118, 114))
    body = font("georgia.ttf", 17 * s)
    for i, para in enumerate(ESSAY):
        f = font("georgiab.ttf", 28 * s) if i == 0 else body
        for line in wrap(d, para, f, bx[2] - x - 64 * s):
            d.text((x, y), line, font=f, fill=(40, 40, 44))
            y += (40 if i == 0 else 29) * s
        y += 16 * s
    d.rectangle([x + d.textlength("So: one block at a time.", font=body) + 3 * s, y - 45 * s - 16 * s,
                 x + d.textlength("So: one block at a time.", font=body) + 4 * s, y - 22 * s - 16 * s], fill=(40, 40, 44))

    # Task list, right.
    tx = (int(w * 0.58), int(h * 0.16), int(w * 0.90), int(h * 0.74))
    d = window(im, tx, "Today", s)
    y = tx[1] + 70 * s
    d.text((tx[0] + 32 * s, y), "Today", font=font("segoeuib.ttf", 24 * s), fill=(40, 40, 44))
    d.text((tx[0] + 32 * s, y + 36 * s), "2 of 7 done", font=font("segoeui.ttf", 13 * s), fill=(130, 128, 124))
    y += 80 * s
    for done, label in TASKS:
        cx = tx[0] + 32 * s
        d.rounded_rectangle([cx, y + 3 * s, cx + 20 * s, y + 23 * s], 5 * s, outline=(150, 150, 150) if not done else (214, 121, 65),
                            fill=(214, 121, 65) if done else None, width=2 * s // 1 if s else 1)
        if done:
            d.line([(cx + 5 * s, y + 13 * s), (cx + 9 * s, y + 18 * s), (cx + 16 * s, y + 8 * s)], fill="white", width=3 * s // 1)
        d.text((cx + 34 * s, y), label, font=font("segoeui.ttf", 17 * s), fill=(150, 148, 144) if done else (40, 40, 44))
        if done:
            d.line([(cx + 34 * s, y + 13 * s), (cx + 34 * s + d.textlength(label, font=font("segoeui.ttf", 17 * s)), y + 13 * s)],
                   fill=(150, 148, 144), width=s)
        y += 44 * s

    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    im.convert("RGB").save(out)
    print(out, im.size)


if __name__ == "__main__":
    main()
