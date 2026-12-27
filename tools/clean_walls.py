"""Paint the window, shelves and lamp out of a wallpaper, using the wallpaper's own art.

    python tools/clean_walls.py --out <folder> [ids...]        (needs opencv-python, scipy)

Writes <id>_Clean.png at the template size. Only the pixels behind a fixture change.

The wallpapers repeat along the back wall, and the side walls are the same pattern carried
on round the corner in perspective. So each hole is filled from the back wall: a sideways
shift for the shelves, a perspective warp for the window and lamp. The warp is found by
search (which bit of back wall best matches what's visible round the hole), nudged into
line, then blended so brightness meets the surroundings at the edge of the hole.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.linalg import spsolve

ROOT = Path(__file__).resolve().parent.parent
W, H = 3904, 1088
LEFT, RIGHT, FLOOR = 366, 3450, 701   # corners and floor line of the template
FLOOR_L, FLOOR_R = 866, 896           # where the floor line leaves the picture
# How each wall gets filled. "warp" (the default) copies from the back wall. "columns" is for
# stripes: every column carries its own colour through the hole. "grain" is for planks and
# slats: the same, but carrying the grain. "rigid" keeps mortar lines straight by skipping
# the local nudging. "glow" takes out light painted round the lamp: centre x, y and radius.
# "courses" is for bricks: the shelves' hole is squared off to whole rows, and the side walls
# are relaid complete, since a patch never quite meets the joints around it. "corner" is
# where this wall's own corner line is, if not the usual place; "source" the stretch of back
# wall to copy from; "also" extra circles to repaint (a flower the window cut in half).
# "lamp" widens the lamp's hole where it hangs further right than the template's.
WALLS = {
    "plain": {"rigid": True, "corner": 363},
    "brick": {"rigid": True, "courses": (99, 454)},
    "cats": {"lamp": 30},
    "dark_grey": {"rigid": True},
    "dark_brick": {"rigid": True, "courses": (99, 454), "as": "brick", "glow": (3650, 270, 330)},
    "ravens": {"lamp": 32, "shelf_right": 702},
    "floral": {"also": (208, 527, 44)},
    "slat_panel": {"rigid": True, "corner": 359, "source": (366, 1370), "speck": (3776, 38, 26)},
    "modern_thin_slats": {"mode": "grain", "glow": (3650, 270, 400)},
    "stripes": {"mode": "columns"},
    "red_stripes": {"mode": "columns", "lamp": 14},
    "thick_wood": {"mode": "grain"},
    "white": {"rigid": True, "corner": 363},
}


def holes(template: dict, spec: dict) -> dict:
    corner = spec.get("corner", LEFT)
    out = {}
    for f in template["fixtures"]:
        a = np.asarray(Image.open(ROOT / f["src"]).convert("RGBA"))[..., 3]
        m = np.zeros((H, W), np.uint8)
        x, y = f["at"]
        m[y:y + a.shape[0], x:x + a.shape[1]] = (a > 8) * 255
        if f["id"] == "lamp":
            wide = m.copy()
            for d in range(0, spec.get("lamp", 0) + 1, 2):
                wide |= np.roll(m, d, 1)
            m = wide
        m = cv2.dilate(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25)))
        if f["id"].startswith("shelf"):
            # the painted shadows fall further right and down than the cut-out's do
            m |= np.roll(np.roll(m, 14, 1), 8, 0)
            m[:, :corner + 3] = 0
            if "courses" in spec:
                m[spec["courses"][0]:spec["courses"][1], corner + 3:716] = 255
            if "shelf_right" in spec:
                m[:, spec["shelf_right"]:] = 0
            out["shelves"] = out.get("shelves", 0) | m
        else:
            if f["id"] == "window":
                # most walls hang it a little further right than the one it was cut from
                for d in range(4, 17, 4):
                    m |= np.roll(m, 4, 1)
                m[:, corner - 9:] = 0
                if "also" in spec:
                    x, y, r = spec["also"]
                    cv2.circle(m, (x, y), r, 255, -1)
                m[:20] = m[20]
            out[f["id"]] = m
    return out


def features(im: np.ndarray, blur: float) -> np.ndarray:
    """Detail without the lighting, so a dim corner still matches a bright middle."""
    g = im.astype(np.float32)
    return cv2.GaussianBlur(g, (0, 0), blur) - cv2.GaussianBlur(g, (0, 0), 40)


def score(a, b, m):
    a, b = a[m], b[m]
    a = a - a.mean(0); b = b - b.mean(0)
    return float((a * b).sum() / np.sqrt((a * a).sum() * (b * b).sum() + 1e-6))


def side_matrix(side: str, x0: float, near: float, far: float) -> np.ndarray:
    """Back wall -> side wall. `x0` is the back wall column that meets the corner; `near`
    and `far` are the side wall's length and the back wall length squeezed into it."""
    if side == "right":
        dst = [(RIGHT, 0), (RIGHT, FLOOR), (W, FLOOR_R), (W, near)]
        src = [(x0, 0), (x0, FLOOR), (x0 + far, FLOOR), (x0 + far, 0)]
    else:
        dst = [(LEFT, 0), (LEFT, FLOOR), (0, FLOOR_L), (0, near)]
        src = [(x0, 0), (x0, FLOOR), (x0 - far, FLOOR), (x0 - far, 0)]
    return cv2.getPerspectiveTransform(np.float32(src), np.float32(dst))


def find_side(im, side, hole, blocked, source):
    lo, hi = (RIGHT + 8, W) if side == "right" else (0, LEFT - 8)
    yy, xx = np.mgrid[0:H, 0:W]
    floor = FLOOR + (xx - RIGHT) * (FLOOR_R - FLOOR) / (W - RIGHT) if side == "right" \
        else FLOOR + (LEFT - xx) * (FLOOR_L - FLOOR) / LEFT
    wall = (xx >= lo) & (xx < hi) & (yy < floor - 14)
    vis = wall & (blocked == 0)
    # back wall that isn't itself behind a fixture, the floor or a side wall
    ok = ((xx > source[0]) & (xx < source[1]) & (yy < FLOOR - 6) & (blocked == 0)).astype(np.uint8)

    def scorer(k, blur):
        S = np.diag([1 / k, 1 / k, 1]); Si = np.diag([k, k, 1])
        small = cv2.resize(features(im, blur), (W // k, H // k), interpolation=cv2.INTER_AREA)
        oks = ok[::k, ::k]
        x_a, x_b = lo // k, (hi + k - 1) // k
        shift = np.array([[1, 0, -x_a], [0, 1, 0], [0, 0, 1]], float)
        ref, vs = small[:, x_a:x_b], vis[::k, ::k][:, x_a:x_b]
        hs = hole[::k, ::k][:, x_a:x_b] > 0
        size = (x_b - x_a, H // k)

        def attempt(x0, near, far):
            if far < 280:
                return -1
            M = shift @ S @ side_matrix(side, x0, near, far) @ Si
            good = cv2.warpPerspective(oks, M, size, flags=cv2.INTER_NEAREST) > 0
            good[:max(1, 24 // k)] = True   # a sliver at the very top is mirrored in
            if (hs & ~good).mean() > 0.0005:
                return -1
            m = vs & good
            if m.sum() < 0.6 * vs.sum():
                return -1
            return score(cv2.warpPerspective(small, M, size), ref, m)
        return attempt

    coarse, fine = scorer(8, 12), scorer(4, 4)
    tries = []
    for near in (30, -30, -90, -150):
        for far in range(300, 1050, 40):
            r = range(LEFT + 10, RIGHT - far - 10, 16) if side == "right" else range(LEFT + far + 10, RIGHT - 10, 16)
            tries += [(coarse(x0, near, far), x0, near, far) for x0 in r]
    tries.sort(reverse=True)
    starts = []
    for t in tries:
        if all(abs(t[1] - o[1]) > 40 or abs(t[3] - o[3]) > 80 for o in starts):
            starts.append(t)
        if len(starts) == 10:
            break
    best = (-2,)
    for t in starts:
        here = (fine(*t[1:]), *t[1:])
        step = np.array([8, 20, 20.0])
        while step[0] > 0.4:
            moved = False
            for i in range(3):
                for d in (-1, 1):
                    p = np.array(here[1:], float); p[i] += d * step[i]
                    v = fine(*p)
                    if v > here[0]:
                        here = (v, *p); moved = True
            if not moved:
                step /= 2
        best = max(best, here)
    M = side_matrix(side, *best[1:])
    src = cv2.warpPerspective(im, M, (W, H), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
    good = cv2.warpPerspective(ok, M, (W, H), flags=cv2.INTER_NEAREST) > 0
    return src, vis & good, best


def find_shift(im, hole, blocked, source):
    f = features(im, 2)
    ys, xs = np.nonzero(hole)
    y0, y1, x0, x1 = max(0, ys.min() - 60), ys.max() + 60, LEFT + 8, xs.max() + 90
    ref = f[y0:y1, x0:x1]; vis = blocked[y0:y1, x0:x1] == 0
    best = (-2, 0)
    for dx in range(x1 - x0, source[1] - x1):
        s = score(f[y0:y1:3, x0 + dx:x1 + dx:3], ref[::3, ::3], vis[::3, ::3])
        if s > best[0]:
            best = (s, dx)
    return np.roll(im, -best[1], 1), blocked == 0, best


def straighten(src, im, vis, hole):
    """Drift left over after the warp, measured where both can be seen, eased across the hole."""
    ys, xs = np.nonzero(hole)
    y0, y1 = max(0, ys.min() - 130), min(H, ys.max() + 130)
    x0, x1 = max(0, xs.min() - 130), min(W, xs.max() + 130)
    a = cv2.cvtColor(im[y0:y1, x0:x1], cv2.COLOR_RGB2GRAY)
    b = cv2.cvtColor(src[y0:y1, x0:x1], cv2.COLOR_RGB2GRAY)
    v = vis[y0:y1, x0:x1]
    b2 = np.where(v, b, 0).astype(np.uint8); a2 = np.where(v, a, 0).astype(np.uint8)
    dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    flow = dis.calc(a2, b2, None)
    w = cv2.erode(v.astype(np.uint8), np.ones((9, 9))).astype(np.float32)
    w *= (np.abs(flow).max(2) < 14)
    out = np.zeros_like(flow)
    den = np.full(w.shape, 1e-6, np.float32)
    for sig in (12, 30, 80):   # near the edge follow it closely, in the middle the average
        g = cv2.GaussianBlur(w, (0, 0), sig) * (12 / sig) ** 3
        for c in range(2):
            out[..., c] += cv2.GaussianBlur(flow[..., c] * w, (0, 0), sig) * (12 / sig) ** 3
        den += g
    out /= den[..., None]
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    done = src.copy()
    done[y0:y1, x0:x1] = cv2.remap(src, xx + out[..., 0], yy + out[..., 1], cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
    return done


def spans(col):
    ys = np.nonzero(col)[0]
    if len(ys):
        for run in np.split(ys, np.nonzero(np.diff(ys) > 1)[0] + 1):
            yield run[0], run[-1] + 1


def floor_at(x):
    if x < LEFT:
        return FLOOR + (LEFT - x) * (FLOOR_L - FLOOR) / LEFT
    return FLOOR + max(0, x - RIGHT) * (FLOOR_R - FLOOR) / (W - RIGHT)


def fill_columns(im, hole):
    """Stripes: each column's colour above the hole eased into its colour below."""
    hole = cv2.dilate(hole, np.ones((21, 1), np.uint8))
    out = im.copy()
    for x in np.nonzero(hole.any(0))[0]:
        for a, b in spans(hole[:, x]):
            below = np.median(im[b:b + 14, x].astype(float), 0)
            above = np.median(im[a - 14:a, x].astype(float), 0) if a >= 20 else below
            t = np.linspace(0, 1, b - a)[:, None]
            out[a:b, x] = (above * (1 - t) + below * t).round()
    return out


def fill_grain(im, hole, skirting):
    """Planks: the grain below the hole mirrored up into it and drawn out to reach, meeting
    the grain above it (if there's any) halfway."""
    out = im.copy().astype(np.float32)
    f = im.astype(np.float32)
    top = np.full(W, -1.0); bot = np.full(W, -1.0)
    for x in np.nonzero(hole.any(0))[0]:
        ys = np.nonzero(hole[:, x])[0]      # one hole per column: both shelves at once
        top[x], bot[x] = ys[0], ys[-1] + 1
    for x in np.nonzero(top >= 0)[0]:
        a, b = int(top[x]), int(bot[x])
        n = b - a
        d = np.arange(n, 0, -1, dtype=np.float32)          # distance up from the bottom edge

        def pull(d, room, edge, sign):
            reach = d.max()
            if reach > room:     # starts at life size, stretches further in
                c = (reach - room) / reach ** 2
                d = d - c * d * d if reach <= 2 * room else room * (1 - np.exp(-d / room))
            at = np.clip(edge + sign * d, 0, H - 1)
            lo = np.floor(at).astype(int); hi = np.minimum(lo + 1, H - 1); t = (at - lo)[:, None]
            return f[lo, x] * (1 - t) + f[hi, x] * t
        def tone(a):        # the column's shading without its grain
            return np.stack([np.convolve(np.pad(a[:, c], 30, "edge"), np.ones(61) / 61, "valid") for c in range(3)], 1) + 1

        below = pull(d, floor_at(x) - skirting - b - 6, b, 1)
        if a < 20:
            out[a:b, x] = below
            continue
        above = pull(np.arange(1, n + 1, dtype=np.float32), a - 2, a - 1, -1)
        ramp = np.linspace(0, 1, n)[:, None]
        ta, tb = tone(above), tone(below)
        shade = ta[0] * (1 - ramp) + tb[-1] * ramp
        t = np.clip((np.arange(n) - n / 2) / 40 + 0.5, 0, 1)[:, None]
        out[a:b, x] = shade * (above / ta * (1 - t) + below / tb * t)
    return np.clip(out, 0, 255).round().astype(np.uint8)


def relay(im, src, blocked, side):
    """A whole side wall from the warped back wall, keeping the light the old one had."""
    yy, xx = np.mgrid[0:H, 0:W]
    lo, hi = (RIGHT + 6, W) if side == "right" else (0, LEFT - 6)
    floor = np.array([floor_at(x) for x in range(W)])[None]
    wall = (xx >= lo) & (xx < hi) & (yy < floor - 5)
    vis = (wall & (blocked == 0)).astype(np.float32)

    def light(a):
        g = sum(cv2.GaussianBlur(vis, (0, 0), s) * k for s, k in ((35, 1), (120, .02)))[..., None] + 1e-6
        f = np.log(a.astype(np.float32) + 4) * vis[..., None]
        return sum(cv2.GaussianBlur(f, (0, 0), s) * k for s, k in ((35, 1), (120, .02))) / g
    lit = (src.astype(np.float32) + 4) * np.exp(light(im) - light(src)) - 4
    out = im.copy()
    out[wall] = np.clip(lit, 0, 255).round().astype(np.uint8)[wall]
    return out


def unglow(im, blocked, glow):
    """The light painted round the lamp, taken back to the wall's own brightness."""
    cx, cy, r = glow
    yy, xx = np.mgrid[0:H, 0:W]
    x0 = max(0, cx - 2 * r)
    f = im[:, x0:].astype(np.float32) + 1
    xx, yy = xx[:, x0:], yy[:, x0:]
    wall = (yy < FLOOR + np.maximum(0, xx - RIGHT) * (FLOOR_R - FLOOR) / (W - RIGHT) - 8).astype(np.float32)
    dist = np.hypot(xx - cx, (yy - cy) * 0.9)
    far = wall * (dist > r)

    def smooth(m, sig):
        g = cv2.GaussianBlur(m, (0, 0), sig)[..., None] + 1e-6
        return cv2.GaussianBlur(np.log(f) * m[..., None], (0, 0), sig) / g
    now = smooth(wall, 45)
    want = smooth(far, 160)
    ease = np.clip((r * 1.15 - dist) / (r * 0.4), 0, 1)
    ease = (ease * ease * (3 - 2 * ease) * wall)[..., None]
    out = im.copy()
    out[:, x0:] = np.clip(f * np.exp(np.minimum(0, want - now) * ease) - 1, 0, 255).round()
    return out


def blend(im, src, hole, corner=0):
    """src inside the hole, plus the difference at its rim spread smoothly inwards."""
    ys, xs = np.nonzero(hole)
    n = len(ys)
    idx = -np.ones((H, W), int); idx[ys, xs] = np.arange(n)
    soft = lambda a: cv2.GaussianBlur(a.astype(np.float32), (0, 0), 1.5)
    # rim values from outside the hole only
    keep = (hole == 0).astype(np.float32)
    kw = cv2.GaussianBlur(keep, (0, 0), 3)[..., None] + 1e-6
    diff = cv2.GaussianBlur((im.astype(np.float32) - src.astype(np.float32)) * keep[..., None], (0, 0), 3) / kw
    rows, cols, vals = [], [], []
    b = np.zeros((n, 3)); diag = np.zeros(n)
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ny, nx = ys + dy, xs + dx
        inside = (ny >= 0) & (ny < H) & (nx >= 0) & (nx < W)
        if corner:   # the shelves run right up to the corner: nothing to match on that side
            inside &= nx >= corner + 3
        k = 4.0 if corner and dy else 1.0   # and the corner's shading runs up and down
        diag += inside * k
        i = np.nonzero(inside)[0]
        j = idx[ny[i], nx[i]]
        inn = j >= 0
        rows.append(i[inn]); cols.append(j[inn]); vals.append(-k * np.ones(inn.sum()))
        rim = i[~inn]
        b[rim] += k * diff[ny[rim], nx[rim]]
    rows.append(np.arange(n)); cols.append(np.arange(n)); vals.append(diag)
    A = coo_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))), (n, n)).tocsc()
    x = spsolve(A, b)
    out = im.copy()
    out[ys, xs] = np.clip(src[ys, xs] + x, 0, 255).round().astype(np.uint8)
    return out


def clean(wid: str, manifest: dict, out: Path) -> None:
    cv2.setNumThreads(2)
    entry = next(w for w in manifest["walls"] if w["id"] == wid)
    im = Image.open(ROOT / manifest["walls_src"] / entry.get("painted", entry["src"])).convert("RGB")
    if im.width != W:
        x = (im.width - W) // 2
        im = im.crop((x, 0, x + W, H))
    im = np.asarray(im).copy()
    spec = WALLS[wid]
    hs = holes(manifest["template"], spec)
    blocked = np.clip(hs["window"].astype(int) + hs["lamp"] + hs["shelves"], 0, 255).astype(np.uint8)
    mode = spec.get("mode", "warp")
    source = spec.get("source", (LEFT + 8, RIGHT - 8))
    corner = spec.get("corner", LEFT)
    res = im
    if mode == "columns":
        for h in hs.values():
            res = fill_columns(res, h)
    elif mode == "grain":
        for h in hs.values():
            res = fill_grain(res, h, 60 if wid == "modern_thin_slats" else 8)
    else:
        nudge = (lambda src, vis, h: src) if spec.get("rigid") else (lambda src, vis, h: straighten(src, im, vis, h))
        src, vis, found = find_shift(im, hs["shelves"], blocked, source)
        print(wid, "shelves", [round(float(v), 2) for v in found])
        res = blend(res, nudge(src, vis, hs["shelves"]), hs["shelves"], corner=corner)
        guide = im
        if "as" in spec:   # same bricks, clearer mortar: line up with that wall instead
            twin = next(w for w in manifest["walls"] if w["id"] == spec["as"])
            guide = np.asarray(Image.open(ROOT / manifest["walls_src"] / twin.get("painted", twin["src"])).convert("RGB"))
        for name, side in (("window", "left"), ("lamp", "right")):
            src, vis, found = find_side(guide, side, hs[name], blocked, source)
            if guide is not im:
                src = cv2.warpPerspective(im, side_matrix(side, *found[1:]), (W, H),
                                          flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
            print(wid, name, [round(float(v), 2) for v in found], flush=True)
            if "courses" in spec:
                res = relay(res, src, blocked, side)
            else:
                res = blend(res, nudge(src, vis, hs[name]), hs[name])
    if "corner" in spec:   # the shelves' ends nick these walls' thin corner line: redraw it
        cols = slice(corner - 12, corner + 6)
        above, below = (np.median(im[r, cols].astype(float), 0) for r in (slice(60, 96), slice(470, 510)))
        t = np.linspace(0, 1, 374)[:, None, None]
        res = res.copy()
        res[96:470, cols] = (above * (1 - t) + below * t).round()
        hair = res[0].astype(int).sum(1) < res[3].astype(int).sum(1) - 60   # a hairline along the top
        res[:3, hair] = res[3, hair]
    if "speck" in spec:    # a stray mark in the delivery
        x, y, r = spec["speck"]
        spot = np.zeros((H, W), np.uint8)
        cv2.circle(spot, (x, y), r, 255, -1)
        res = blend(res, np.roll(res, 3 * r, 1), spot)
    if "glow" in spec:
        res = unglow(res, blocked, spec["glow"])
    out.mkdir(parents=True, exist_ok=True)
    Image.fromarray(res).save(out / f"{wid}_Clean.png")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("ids", nargs="*")
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    man = json.loads((ROOT / "tools/room_styles.json").read_text(encoding="utf-8"))
    for i in a.ids or WALLS:
        clean(i, man, a.out)
