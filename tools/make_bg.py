"""Draws the arena background: deep space with a spiral galaxy, stars and a planet.

Low-res pixel art (332x192, drawn at 4x = 1328x768, i.e. the 1280x720 arena plus the
24 px margin the screen shake needs), ordered-dithered to a stepped palette.
Kept dark: only a few stars and the galaxy core get bright, so mines and scrap read.
Run: python tools/make_bg.py   ->  assets/sprites/bg.png   (same seed, same picture)
"""
import math
import random
from pathlib import Path
from PIL import Image

W, H = 332, 192
SEED = 7
STEP = 6                            # colour step per channel (the pixel-art palette)

GALAXY = (214, 62, 80.0, -0.45, 0.42)   # centre x, y, radius, tilt (rad), y squash
PLANET = (300, 182, 62.0)               # centre x, y, radius: half off the bottom-right
SUN = (-0.75, -0.55)                    # light direction on the planet (from the upper left)

rng = random.Random(SEED)
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def noise_grid(cell):
    gw, gh = W // cell + 2, H // cell + 2
    g = [[rng.random() for _ in range(gw)] for _ in range(gh)]

    def at(x, y):
        fx, fy = (x % W) / cell, (y % H) / cell
        ix, iy = int(fx), int(fy)
        tx, ty = fx - ix, fy - iy
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = g[iy][ix] + (g[iy][ix + 1] - g[iy][ix]) * tx
        b = g[iy + 1][ix] + (g[iy + 1][ix + 1] - g[iy + 1][ix]) * tx
        return a + (b - a) * ty
    return at


n_big, n_mid, n_small = noise_grid(48), noise_grid(16), noise_grid(6)


def cloud(x, y):
    return 0.55 * n_big(x, y) + 0.3 * n_mid(x, y) + 0.15 * n_small(x, y)


img = [[(0.0, 0.0, 0.0)] * W for _ in range(H)]
gx, gy, gr, tilt, squash = GALAXY
px_, py_, pr = PLANET
lx, ly = SUN
ln = math.hypot(lx, ly)
lx, ly = lx / ln, ly / ln

for y in range(H):
    for x in range(W):
        # Sky: navy at the top to a faint violet at the bottom.
        t = y / H
        r, g, b = 7 + 4 * t, 8 + 1 * t, 17 + 5 * t

        # Nebula: two faint clouds, magenta and teal.
        neb = max(0.0, cloud(x, y) - 0.52) * 2.4
        r += 34 * neb
        g += 8 * neb
        b += 40 * neb
        neb2 = max(0.0, cloud(x + 157, y + 91) - 0.58) * 2.4
        g += 22 * neb2
        b += 26 * neb2

        # Spiral galaxy: rotate, squash, two log-spiral arms + a small warm core.
        dx, dy = x - gx, y - gy
        ux = dx * math.cos(tilt) - dy * math.sin(tilt)
        uy = (dx * math.sin(tilt) + dy * math.cos(tilt)) / squash
        rad = math.hypot(ux, uy)
        if rad < gr * 1.6:
            th = math.atan2(uy, ux)
            arm = 0.5 + 0.5 * math.cos(2 * (th - 2.4 * math.log(rad + 1.0)))
            arm = arm ** 3 * math.exp(-rad / (gr * 0.42))
            arm *= 0.7 + 0.6 * n_small(x * 1.7, y * 1.7)
            core = math.exp(-(rad / 7.0) ** 2)
            glow = math.exp(-rad / (gr * 0.25)) * 0.35
            k = rad / gr
            r += 92 * arm * (0.9 - 0.3 * k) + 105 * core + 50 * glow
            g += 72 * arm * (0.6 + 0.2 * k) + 90 * core + 38 * glow
            b += 124 * arm + 66 * core + 56 * glow

        img[y][x] = (r, g, b)

# Stars: many dim single pixels, a few brighter ones with a small cross.
for _ in range(330):
    x, y = rng.randrange(W), rng.randrange(H)
    v = rng.choice((14, 18, 22, 26, 30, 38))
    tint = rng.choice(((1.0, 1.0, 1.15), (1.15, 1.05, 0.9), (0.95, 1.0, 1.2)))
    r, g, b = img[y][x]
    img[y][x] = (r + v * tint[0], g + v * tint[1], b + v * tint[2])
for _ in range(9):
    x, y = rng.randrange(4, W - 4), rng.randrange(4, H - 4)
    for (ox, oy), v in (((0, 0), 120), ((1, 0), 40), ((-1, 0), 40), ((0, 1), 40), ((0, -1), 40)):
        r, g, b = img[y + oy][x + ox]
        img[y + oy][x + ox] = (r + v, g + v, b + v * 1.1)

# Planet: shaded sphere with banded clouds, a dark night side and a thin lit atmosphere rim.
for y in range(H):
    for x in range(W):
        dx, dy = (x - px_) / pr, (y - py_) / pr
        d2 = dx * dx + dy * dy
        if d2 > 1.12:
            continue
        if d2 > 1.0:   # atmosphere halo just outside the disc, lit side only
            a = (1.12 - d2) / 0.12 * max(0.0, dx * lx + dy * ly)
            r, g, b = img[y][x]
            img[y][x] = (r + 10 * a, g + 30 * a, b + 40 * a)
            continue
        dz = math.sqrt(1.0 - d2)
        light = max(0.0, dx * lx + dy * ly + dz * 0.55) / 1.15
        band = 0.5 + 0.5 * math.sin(dy * 7.0 + 1.3 * n_mid(x * 3, y * 3))
        base = (32 + 26 * band, 42 + 18 * band, 50 + 10 * band)   # muted teal with sandy bands
        shade = 0.12 + 0.88 * light
        edge = 1.0 + 0.6 * max(0.0, d2 - 0.8) * light              # bright limb on the lit side
        img[y][x] = tuple(v * shade * edge for v in base)

# Ordered dither to a stepped palette.
out = Image.new("RGB", (W, H))
pix = out.load()
lums = []
for y in range(H):
    for x in range(W):
        th = (BAYER[y % 4][x % 4] + 0.5) / 16.0
        c = tuple(max(0, min(255, int(math.floor(v / STEP + th)) * STEP)) for v in img[y][x])
        pix[x, y] = c
        lums.append(0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2])

path = Path(__file__).resolve().parent.parent / "assets" / "sprites" / "bg.png"
out.save(path)
lums.sort()
print(f"{path}  {W}x{H}  luminance mean {sum(lums)/len(lums):.1f}  p99 {lums[int(len(lums)*0.99)]:.0f}  max {lums[-1]:.0f}")
