#!/usr/bin/env python3
"""Between-sector information screen: SATURN + a swarm of alien towers + a magnifier circle with one tower.

Square 3000x3000 picture of a spaceship console: bezel, bolts, buttons, and a black screen showing the
planet with its rings, a few hundred towers (the swarm hangs in the ring plane, nearer = bigger) and a round
"magnifier" with the real tower model (build_alien_tower_ref) and a leader line to the tower it magnifies.
It is meant to be shrunk to 300x300 and then to 1 bit, so every shape is bold and high-contrast.

Run:  python tools/ship_ref/build_infographic_saturn.py
      -> ship_ref/infographic_saturn.png (3000x3000), infographic_saturn_300.png, infographic_saturn_300_1bit.png
"""
import math
import os
import random
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ship_ref as S                                         # noqa: E402
import build_alien_tower_ref as AT                                 # noqa: E402

OUT = S.OUT
N = 3000                      # final size
K = 2                         # supersampling of every layer
SX0, SY0, SX1, SY1 = 190, 190, 2810, 2420          # the screen (final px)
SW, SH = SX1 - SX0, SY1 - SY0
THETA = -17.0                 # the ring plane's tilt on screen (deg, counter-clockwise)
SEED = 65
FD = "C:/Windows/Fonts/"

PAPER = (255, 244, 220)       # warm white of the screen's drawing
CYAN = (150, 235, 255)


def font(name, size):
    return ImageFont.truetype(FD + name, int(size * K))


def rot(x, y, deg):
    a = math.radians(deg)
    return x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)


# ------------------------------------------------------------------ the screen (local coords, origin = screen corner)
SATC = (1170.0, 1500.0)       # Saturn centre in screen-local px
SATR = 430.0
INSC = (2020.0, 600.0)        # magnifier centre
INSR = 410.0


def sat_to_screen(u, v):
    """(u along the ring plane, v toward the viewer, in px) -> screen-local px."""
    x, y = rot(u, v, THETA)
    return SATC[0] + x, SATC[1] + y


def draw_ring_layers():
    """returns (back, front) RGBA layers of the rings at K x scale"""
    W, H = SW * K, SH * K
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    cx, cy = SATC[0] * K, SATC[1] * K
    k = 0.30                                                # ellipse flattening
    # (inner, outer, grey) in planet radii: C ring faint, B ring bright, Cassini gap, A ring, Encke thin gap
    bands = [(1.22, 1.50, 120), (1.50, 1.95, 245), (2.03, 2.30, 200), (2.34, 2.40, 150)]
    for r0, r1, g in bands:
        steps = int((r1 - r0) * SATR * 0.5)
        for i in range(steps + 1):
            r = (r0 + (r1 - r0) * i / max(steps, 1)) * SATR
            sh = 1.0 - 0.18 * ((i * 7) % 5) / 4.0           # fine groove texture
            c = int(g * sh)
            d.ellipse((cx - r * K, cy - r * k * K, cx + r * K, cy + r * k * K), outline=(c, int(c * 0.93), int(c * 0.78), 255),
                      width=max(2, int(1.2 * K)))
    back = lay.copy()
    front = lay.copy()
    ImageDraw.Draw(back).rectangle((0, int(cy), W, H), fill=(0, 0, 0, 0))
    ImageDraw.Draw(front).rectangle((0, 0, W, int(cy)), fill=(0, 0, 0, 0))
    rotc = (cx, cy)
    back = back.rotate(-THETA, resample=Image.BICUBIC, center=rotc)
    front = front.rotate(-THETA, resample=Image.BICUBIC, center=rotc)
    return back, front


def planet_layer():
    W, H = SW * K, SH * K
    cx, cy, R = SATC[0] * K, SATC[1] * K, SATR * K
    x0, y0 = int(cx - R) - 2, int(cy - R) - 2
    n = int(2 * R) + 4
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32)
    px = (xs + x0 - cx) / R
    py = (ys + y0 - cy) / R
    r2 = px * px + py * py
    inside = r2 <= 1.0
    pz = np.sqrt(np.clip(1 - r2, 0, 1))
    # band coordinate along the planet's axis (perpendicular to the ring plane)
    a = math.radians(THETA)
    bq = -px * math.sin(a) + py * math.cos(a)
    bands = (0.5 + 0.28 * np.sin(bq * 17.0 + 0.8 * np.sin(bq * 5.0)) + 0.14 * np.sin(bq * 41.0)).astype(np.float32)
    L = np.array((-0.55, -0.45, 0.70), np.float32)
    L /= np.linalg.norm(L)
    lam = np.clip(px * L[0] + py * L[1] + pz * L[2], 0, 1)
    lam = 0.10 + 0.90 * lam ** 0.85
    g = (110 + 130 * bands) * lam
    rgb = np.stack([g, g * 0.90, g * 0.68], -1)
    alpha = np.clip((1.0 - np.sqrt(r2)) * R * 0.9, 0, 1)                 # soft edge
    rgba = np.concatenate([rgb, (alpha * 255)[..., None]], -1).astype(np.uint8)
    rgba[~inside & (alpha <= 0)] = 0
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    lay.paste(Image.fromarray(rgba, "RGBA"), (x0, y0))
    # a thin bright limb so it survives 1-bit conversion
    d = ImageDraw.Draw(lay)
    d.ellipse((cx - R, cy - R, cx + R, cy + R), outline=PAPER + (255,), width=int(5 * K))
    return lay


def tower_poly(cx, cy, length, ang, wfrac=0.13):
    """slender bipyramid drawn symbolically: returns (left half, right half, outline) polygons in local px"""
    h, w = length / 2, length * wfrac
    pts = [(0, -h), (w, 0), (0, h), (-w, 0)]
    c, s = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    P = [(cx + x * c - y * s, cy + x * s + y * c) for x, y in pts]
    return P


def draw_tower(d, cx, cy, length, ang, depth=0.5):
    """a tower as a PIXEL of the final 300x300 picture (10 px cells, snapped to the grid): near ones are 1x2 cells"""
    gx, gy = round(cx / 10) * 10, round(cy / 10) * 10
    h = 30 if depth > 0.85 else (20 if depth > 0.5 else 10)
    d.rectangle((gx * K, (gy - h + 10) * K, (gx + 10) * K - 1, (gy + 10) * K - 1), fill=PAPER + (255,))


def tower_swarm():
    rnd = random.Random(SEED)
    towers = []
    tries = 0
    while len(towers) < 300 and tries < 60000:
        tries += 1
        rho = rnd.uniform(1.05, 2.85) * SATR
        phi = rnd.uniform(0, 2 * math.pi)
        u = rho * math.cos(phi)
        v = rho * math.sin(phi) * 0.34 + rnd.gauss(0, 0.20) * SATR
        depth = (v / (SATR * 0.95) + 1) / 2                  # 0 far .. 1 near
        depth = min(max(depth, 0.0), 1.0)
        length = 52 + 100 * depth ** 1.2 + rnd.uniform(-8, 8)
        x, y = sat_to_screen(u, v)
        behind = v < 0
        if behind and math.hypot(x - SATC[0], y - SATC[1]) < SATR * 1.04 + length * 0.4:
            continue
        if math.hypot(x - INSC[0], y - INSC[1]) < INSR + 60:
            continue
        if x < 90 or x > SW - 90 or y < 160 or y > SH - 130:
            continue
        if False:                              # title text
            continue
        if False:                         # bottom caption
            continue
        if any(math.hypot(x - o[0], y - o[1]) < (length + o[2]) * 0.40 for o in towers):
            continue
        towers.append((x, y, length, -THETA * 0 + THETA + rnd.uniform(-14, 14), depth, behind))
    towers.sort(key=lambda t: t[4])
    return towers


def tower_inset():
    """the real tower model on a transparent background -> RGBA, rotated"""
    sz = 1500
    kw = dict(size=sz, ss=2, scale=6.3, center=(0, 0, 0), edge_dz=0.7)
    m = AT.build()
    a = np.asarray(S.render(m, 45, 8, bg=(0, 0, 0), **kw).convert("RGB"), np.float32)
    b = np.asarray(S.render(m, 45, 8, bg=(255, 255, 255), **kw).convert("RGB"), np.float32)
    alpha = np.clip(1.0 - (b - a).mean(-1) / 255.0, 0, 1)
    col = np.where(alpha[..., None] > 0.02, a / np.maximum(alpha[..., None], 0.02), 0)
    col = np.clip((col / 255.0) ** 0.62 * 255 * 1.25, 0, 255)          # lifted: bright on the dark lens, like the swarm
    rgba = np.concatenate([col, (alpha * 255)[..., None]], -1).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    return im.rotate(0, resample=Image.BICUBIC, expand=False)


def build_screen():
    W, H = SW * K, SH * K
    rnd = random.Random(SEED + 1)
    scr = Image.new("RGBA", (W, H), (6, 9, 12, 255))
    d = ImageDraw.Draw(scr)
    for _ in range(420):                                       # stars
        x, y = rnd.uniform(0, W), rnd.uniform(0, H)
        r = rnd.choice((1.5, 1.5, 2.5, 3.5)) * K
        c = rnd.randint(150, 255)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(c, c, c, 255))
    # faint orbit guide around Saturn
    cx, cy = SATC[0] * K, SATC[1] * K

    back, front = draw_ring_layers()
    scr.alpha_composite(back)
    swarm = tower_swarm()
    # towers behind the ring plane first, then planet, then front ring, then near towers
    for t in swarm:
        if t[5]:
            draw_tower(d, t[0], t[1], t[2], t[3], t[4])
    scr.alpha_composite(planet_layer())
    scr.alpha_composite(front)
    d = ImageDraw.Draw(scr)
    for t in swarm:
        if not t[5]:
            draw_tower(d, t[0], t[1], t[2], t[3], t[4])

    # the magnified tower: pick a near tower close to the magnifier and ring it
    cand = [t for t in swarm if not t[5] and t[4] > 0.6]
    sel = min(cand, key=lambda t: math.hypot(t[0] - 1650, t[1] - 1050))
    sx, sy = sel[0], sel[1]
    rr = 56
    d.ellipse(((sx - rr) * K, (sy - rr) * K, (sx + rr) * K, (sy + rr) * K), outline=(8, 10, 12, 255), width=int(17 * K))
    d.ellipse(((sx - rr) * K, (sy - rr) * K, (sx + rr) * K, (sy + rr) * K), outline=(255, 255, 255, 255), width=int(8 * K))
    # leader line: from the ring to the magnifier edge, dashed
    ang = math.atan2(INSC[1] - sy, INSC[0] - sx)
    p0 = (sx + math.cos(ang) * rr, sy + math.sin(ang) * rr)
    p1 = (INSC[0] - math.cos(ang) * (INSR + 14), INSC[1] - math.sin(ang) * (INSR + 14))
    L = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    n = int(L / 44)
    for col, wd in (((8, 10, 12, 255), 17), ((255, 255, 255, 255), 8)):
      for i in range(n):
        if i % 2 == 0:
            a0, a1 = i / n, (i + 1) / n
            d.line([((p0[0] + (p1[0] - p0[0]) * a0) * K, (p0[1] + (p1[1] - p0[1]) * a0) * K),
                    ((p0[0] + (p1[0] - p0[0]) * a1) * K, (p0[1] + (p1[1] - p0[1]) * a1) * K)], fill=col, width=int(wd * K))

    # the magnifier
    ix, iy, ir = INSC[0] * K, INSC[1] * K, INSR * K
    d.ellipse((ix - ir, iy - ir, ix + ir, iy + ir), fill=(12, 20, 28, 255))
    # a faint grid inside
    gl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(gl)
    for g in range(-8, 9):
        gd.line([(ix + g * 90 * K, iy - ir), (ix + g * 90 * K, iy + ir)], fill=(50, 78, 96, 255), width=2 * K)
        gd.line([(ix - ir, iy + g * 90 * K), (ix + ir, iy + g * 90 * K)], fill=(50, 78, 96, 255), width=2 * K)
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).ellipse((ix - ir, iy - ir, ix + ir, iy + ir), fill=255)
    gl.putalpha(Image.composite(gl.getchannel("A"), Image.new("L", (W, H), 0), mask))
    scr.alpha_composite(gl)
    tw = tower_inset().resize((int(1500 * K / 1.5 * 0.0 + 1500 * K * 1.22),) * 2, Image.LANCZOS)
    tl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    tl.paste(tw, (int(ix - tw.width / 2), int(iy - tw.height / 2)))
    tl.putalpha(Image.composite(tl.getchannel("A"), Image.new("L", (W, H), 0), mask))
    scr.alpha_composite(tl)
    d = ImageDraw.Draw(scr)
    d.ellipse((ix - ir, iy - ir, ix + ir, iy + ir), outline=PAPER + (255,), width=int(16 * K))
    d.ellipse((ix - ir - 30 * K, iy - ir - 30 * K, ix + ir + 30 * K, iy + ir + 30 * K), outline=(120, 110, 90, 255), width=int(4 * K))
    for t in range(0, 360, 15):                                  # bezel ticks
        a = math.radians(t)
        r0, r1 = ir + 30 * K, ir + (58 if t % 45 == 0 else 44) * K
        d.line([(ix + math.cos(a) * r0, iy + math.sin(a) * r0), (ix + math.cos(a) * r1, iy + math.sin(a) * r1)],
               fill=PAPER + (255,), width=int(5 * K))

    # frame ticks on the screen's edges
    for i in range(0, SW, 100):
        d.line([(i * K, 0), (i * K, (14 if i % 500 else 30) * K)], fill=(70, 100, 110, 255), width=3 * K)
    return scr.resize((SW, SH), Image.LANCZOS)


# ------------------------------------------------------------------ the console around it
def lin_grad(w, h, c0, c1):
    t = np.linspace(0, 1, h, dtype=np.float32)[:, None, None]
    a = np.array(c0, np.float32)[None, None, :]
    b = np.array(c1, np.float32)[None, None, :]
    return Image.fromarray(np.broadcast_to(a + (b - a) * t, (h, w, 3)).astype(np.uint8), "RGB")


def screw(d, x, y, r, rnd):
    d.ellipse((x - r, y - r, x + r, y + r), fill=(52, 56, 64), outline=(120, 126, 138), width=4)
    d.ellipse((x - r * 0.72, y - r * 0.72, x + r * 0.72, y + r * 0.72), fill=(92, 98, 110))
    a = rnd.uniform(0, math.pi)
    dx, dy = math.cos(a) * r * 0.62, math.sin(a) * r * 0.62
    d.line([(x - dx, y - dy), (x + dx, y + dy)], fill=(30, 32, 38), width=6)


def build():
    rnd = random.Random(SEED + 2)
    img = lin_grad(N, N, (86, 92, 104), (52, 56, 66))
    d = ImageDraw.Draw(img)
    # outer bevel
    d.rounded_rectangle((18, 18, N - 18, N - 18), radius=110, outline=(150, 156, 170), width=8)
    d.rounded_rectangle((34, 34, N - 34, N - 34), radius=96, outline=(30, 33, 40), width=6)
    # panel seams
    d.line([(120, 2520), (N - 120, 2520)], fill=(34, 37, 44), width=8)
    d.line([(120, 2528), (N - 120, 2528)], fill=(120, 126, 140), width=4)
    # the screen recess
    d.rounded_rectangle((SX0 - 62, SY0 - 62, SX1 + 62, SY1 + 62), radius=70, fill=(28, 30, 36), outline=(150, 156, 170), width=8)
    d.rounded_rectangle((SX0 - 38, SY0 - 38, SX1 + 38, SY1 + 38), radius=52, fill=(10, 11, 14), outline=(70, 75, 86), width=6)
    scr = build_screen()
    m = Image.new("L", (SW, SH), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, SW, SH), radius=36, fill=255)
    img.paste(scr.convert("RGB"), (SX0, SY0), m)
    d = ImageDraw.Draw(img)
    # glass glint
    gl = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    img = Image.alpha_composite(img.convert("RGBA"), gl).convert("RGB")
    d = ImageDraw.Draw(img)
    # screws
    for x, y in ((100, 100), (N - 100, 100), (100, N - 100), (N - 100, N - 100), (N // 2, 100), (N // 2, N - 100)):
        screw(d, x, y, 34, rnd)
    # bottom control strip
    y0 = 2610
    fnt = ImageFont.truetype(FD + "consolab.ttf", 56)
    # buttons with LEDs
    cols = [(210, 70, 60), (235, 190, 60), (90, 200, 110), (90, 170, 230), (235, 190, 60), (210, 70, 60)]
    for i, c in enumerate(cols):
        x = 230 + i * 235
        d.rounded_rectangle((x, y0 + 40, x + 170, y0 + 150), radius=18, fill=(40, 44, 52), outline=(150, 156, 170), width=6)
        on = i in (1, 2, 3)
        d.ellipse((x + 62, y0 + 70, x + 108, y0 + 116), fill=c if on else tuple(int(v * 0.30) for v in c),
                  outline=(20, 22, 26), width=5)
    # a slider
    d.rounded_rectangle((1760, y0 + 70, 2330, y0 + 120), radius=24, fill=(24, 26, 32), outline=(150, 156, 170), width=5)
    for i in range(11):
        xx = 1790 + i * 52
        d.line([(xx, y0 + 140), (xx, y0 + 162 if i % 5 else y0 + 182)], fill=(190, 196, 208), width=5)
    d.rounded_rectangle((1980, y0 + 44, 2040, y0 + 146), radius=12, fill=(200, 206, 218), outline=(40, 44, 52), width=6)
    d.line([(2010, y0 + 60), (2010, y0 + 130)], fill=(60, 64, 72), width=6)
    # vent
    for i in range(7):
        yy = y0 + 40 + i * 24
        d.rounded_rectangle((2480, yy, 2780, yy + 12), radius=6, fill=(20, 22, 26))
    img.save(os.path.join(OUT, "infographic_saturn.png"))
    small = img.resize((300, 300), Image.LANCZOS)
    small.save(os.path.join(OUT, "infographic_saturn_300.png"))
    g = small.convert("L")
    g.point(lambda v: 255 if v > 118 else 0).convert("1").save(os.path.join(OUT, "infographic_saturn_300_1bit.png"))
    print("done")


if __name__ == "__main__":
    build()
