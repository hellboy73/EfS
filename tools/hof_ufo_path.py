"""hof_ufo_path.py - the UFO's fly-by over the HALL OF FAME board (screens.s hof_ufo).

Prints the key table `hu_k` for screens.s: the path sampled every HU_STEP frames,
which hof_ufo interpolates in a straight line between. Portrait coordinates (x 0..299
left to right, y 0..399 top to bottom), stored as b = (p + 40) / 2 so a byte covers
-40..470.

The flight (the user, 2026-12-03): in from the left, down into the gap between the
table and the marquee, a figure eight there, then off to the top right corner. Every
leg is a curve, and the speed is never constant: the entry slows down into the eight,
the eight is run at an even pace in its parameter (so the UFO is fast through the
crossing and slow round the loops, like a pendulum), and the exit speeds up.

    python tools/hof_ufo_path.py          # prints the .byte lines
"""
import math

HU_STEP = 8          # frames a key lasts (hof_ufo's shift by 3)
CX, CY = 150, 342    # the eight's middle: under the table (last entry y 296..304),
                     #   over the marquee (y 384..391)
A, B = 100, 14       # the eight's half-width and the height of each loop
T8 = 360             # frames for the eight
WAIT = 40            # frames of the hold before the UFO comes in
V_IN = 3.2           # px a frame as it comes in...
V_OUT = 7.0          # ...and as it leaves


def bez(p, t):
    u = 1 - t
    return tuple(u**3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t**3 * d
                 for a, b, c, d in zip(*p))


def arc_table(p, n=2000):
    """cumulative length along a Bezier, for walking it at a chosen speed"""
    pts = [bez(p, i / n) for i in range(n + 1)]
    s = [0.0]
    for a, b in zip(pts, pts[1:]):
        s.append(s[-1] + math.dist(a, b))
    return pts, s


def at_len(pts, s, d):
    i = min(range(len(s)), key=lambda k: abs(s[k] - d))
    return pts[i]


def leg(p, v0, v1):
    """the Bezier walked with the speed going linearly from v0 to v1: frame positions"""
    pts, s = arc_table(p)
    L = s[-1]
    T = round(2 * L / (v0 + v1))
    out = []
    for f in range(T):
        t = f / T
        d = L * (v0 * t + (v1 - v0) * t * t / 2) / ((v0 + v1) / 2)
        out.append(at_len(pts, s, d))
    return out


# the eight starts and ends at its middle heading right and UP: (A, -2B) per radian
w = 2 * math.pi / T8
v8 = math.hypot(A, 2 * B) * w
k = 60 / math.hypot(A, 2 * B)
d8 = (A * k, -2 * B * k)

frames = [(-40, 335)] * WAIT
frames += leg(((-40, 335), (30, 362), (CX - d8[0], CY - d8[1]), (CX, CY)), V_IN, v8)
frames += [(CX + A * math.sin(w * f), CY - B * math.sin(2 * w * f)) for f in range(T8)]
frames += leg(((CX, CY), (CX + d8[0], CY + d8[1]), (300, 300), (330, -30)), v8, V_OUT)
frames += [(330, -30)]          # gone: hof_ufo stops at the last key

keys = frames[::HU_STEP]
if (len(frames) - 1) % HU_STEP:
    keys.append(frames[-1])
bx = [round((x + 40) / 2) for x, y in keys]
by = [round((y + 40) / 2) for x, y in keys]
assert all(0 <= b <= 255 for b in bx + by)
assert max(y for x, y in frames[WAIT:-1] if 0 < x < 300) <= 362, "into the marquee"


def rows(name, v):
    print(f"; {name}")
    for i in range(0, len(v), 16):
        print("            .byte   " + ", ".join(str(b) for b in v[i:i + 16]))


print(f"HU_N        = {len(keys)}                ; keys, {HU_STEP} frames each: "
      f"{len(frames) - 1} frames of flight from the hold's start")
print("hu_k:")
rows("x", bx)
rows("y", by)
