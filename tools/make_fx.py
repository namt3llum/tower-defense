"""Draw the game's effect and ambient particle textures (procedural, no
source art): python3 -I tools/make_fx.py [OUT_DIR]   (default assets/fx).

Most are white or grey so the game tints them per use (smoke, glow, ring,
streak, leaf); the flame, ice shard, chunk and the ground marks carry their
own colors. Everything is drawn with numpy noise, so it is CC0 like the
rest of the game's own art."""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "assets", "fx")
os.makedirs(OUT, exist_ok=True)
RNG = np.random.default_rng(7)


def grid(n):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2.0
    return (x - c) / c, (y - c) / c


def value_noise(n, cells, seed):
    r = np.random.default_rng(seed)
    g = r.random((cells + 1, cells + 1)).astype(np.float32)
    g[-1, :] = g[0, :]
    g[:, -1] = g[:, 0]
    img = Image.fromarray((g * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC)
    return np.asarray(img, np.float32) / 255.0


def fbm(n, seed, octaves=5, base=4):
    out = np.zeros((n, n), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += amp * value_noise(n, base * 2 ** o, seed + o * 17)
        tot += amp
        amp *= 0.5
    return out / tot


def save(name, rgb, a):
    a = np.clip(a, 0, 1)
    if rgb.ndim == 2:
        rgb = np.stack([rgb] * 3, -1)
    arr = np.dstack([np.clip(rgb, 0, 1) * 255, a * 255]).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(os.path.join(OUT, name + ".png"))


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


n = 128
x, y = grid(n)
r = np.hypot(x, y)

# Soft glow: a gaussian dot.
g = np.exp(-(r ** 2) * 4.5)
save("soft", np.ones_like(g), g * smooth(1.0, 0.85, r))

# Smoke puff: billowy fbm inside a soft disc, lit from the top left.
for i in range(2):
    f = fbm(n, 11 + i * 5, 5, 3)
    edge = r + (f - 0.5) * 0.7
    a = smooth(0.95, 0.35, edge) * (0.55 + 0.45 * f)
    shade = 0.78 + 0.32 * np.clip(-(x + y) * 0.5 + (f - 0.5), -1, 1)
    save("smoke%d" % (i + 1), shade, a)

# Flame: a fireball, white-yellow core to orange to deep red ragged edge.
f = fbm(n, 31, 5, 3)
edge = r + (f - 0.5) * 0.8
heat = np.clip(1.0 - edge, 0, 1)
col = np.stack([np.ones_like(heat), smooth(0.05, 0.75, heat) * 0.95 + 0.05, smooth(0.45, 0.95, heat) * 0.9], -1)
save("flame", col, smooth(0.95, 0.5, edge))

# Ring (shockwave), streak (spark / tracer), 4-point star flare.
save("ring", np.ones_like(r), np.exp(-((r - 0.78) / 0.09) ** 2) * smooth(1.0, 0.95, r))
sx, sy = np.mgrid[0:32, 0:128].astype(np.float32)
sy, sx = sx, sy
u = (sx - 63.5) / 63.5
v = (sy - 15.5) / 15.5
st = np.exp(-(v ** 2) * 9) * np.clip(1 - np.abs(u), 0, 1) ** 1.5
save("streak", np.ones_like(st), st)
star = np.maximum(np.exp(-(np.abs(x) * 26 + y ** 2 * 3.5)), np.exp(-(np.abs(y) * 26 + x ** 2 * 3.5)))
star = np.maximum(star, np.exp(-(r ** 2) * 18))
save("star", np.ones_like(star), star)

# Ice shard: a long faceted crystal, pale cyan with a bright edge.
im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
d.polygon([(32, 2), (42, 30), (32, 62), (22, 30)], fill=(150, 220, 255, 235))
d.polygon([(32, 2), (42, 30), (32, 62)], fill=(205, 245, 255, 245))
d.line([(32, 4), (32, 60)], fill=(255, 255, 255, 255), width=2)
im.filter(ImageFilter.GaussianBlur(0.6)).save(os.path.join(OUT, "shard.png"))

# Rock / dirt chunk: an irregular stone, grey-brown (tinted per biome).
im = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
ang = np.sort(RNG.random(7) * 2 * np.pi)
pts = [(24 + np.cos(a) * (14 + RNG.random() * 8), 24 + np.sin(a) * (14 + RNG.random() * 8)) for a in ang]
d.polygon(pts, fill=(150, 140, 128, 255), outline=(70, 62, 55, 255))
d.polygon([(p[0] * 0.6 + 6, p[1] * 0.6 + 4) for p in pts], fill=(190, 182, 170, 255))
im.filter(ImageFilter.GaussianBlur(0.5)).save(os.path.join(OUT, "chunk.png"))

# Ground marks: scorch (soot with a ragged edge, darker rim), frost (icy
# crystalline star burst), goo (splat with drips). Laid on the ground.
f = fbm(n, 51, 5, 4)
edge = r + (f - 0.5) * 0.65
a = smooth(0.95, 0.45, edge) * (0.65 + 0.35 * f)
rim = np.exp(-((edge - 0.62) / 0.12) ** 2) * 0.25
save("scorch", np.full_like(r, 0.06) + 0.05 * f, np.clip(a + rim, 0, 0.95))
th = np.arctan2(y, x)
spikes = 0.55 + 0.35 * np.abs(np.cos(th * 4)) ** 6 + 0.15 * np.abs(np.cos(th * 9 + 0.5)) ** 8
edge = r / spikes + (f - 0.5) * 0.3
a = smooth(1.0, 0.6, edge) * (0.5 + 0.5 * f)
col = np.stack([0.75 + 0.2 * f, 0.92 + 0.08 * f, np.ones_like(f)], -1)
save("frostmark", col, a * 0.9)
blob = smooth(0.75, 0.55, r + (f - 0.5) * 0.4)
for i in range(7):
    a0 = i * 0.9 + 0.3
    cx, cy = np.cos(a0) * (0.62 + 0.1 * (i % 3)), np.sin(a0) * (0.62 + 0.1 * (i % 3))
    blob = np.maximum(blob, smooth(0.16, 0.08, np.hypot(x - cx, y - cy)))
save("goo", 0.85 + 0.15 * (1 - r), blob)

# Leaf (white, tinted autumn colors in game), petal, feather-light dust.
im = Image.new("L", (64, 64), 0)
d = ImageDraw.Draw(im)
d.ellipse((14, 4, 50, 60), fill=255)
d.polygon([(32, 0), (20, 14), (44, 14)], fill=255)
leaf = np.asarray(im.filter(ImageFilter.GaussianBlur(1.0)), np.float32) / 255
lx, ly = grid(64)
vein = np.exp(-(lx / 0.04) ** 2) * 0.25 + np.exp(-((np.abs(lx) - (ly + 1) * 0.25) / 0.05) ** 2) * 0.12
save("leaf", np.clip(1 - vein, 0, 1) * (0.85 + 0.15 * (1 - lx)), leaf)
im = Image.new("L", (32, 32), 0)
ImageDraw.Draw(im).ellipse((8, 2, 24, 30), fill=255)
save("petal", np.ones((32, 32), np.float32), np.asarray(im.filter(ImageFilter.GaussianBlur(1.5)), np.float32) / 255)

# Butterfly wing (one wing; the game mirrors and flaps it) and a top-down
# bird silhouette (gliding gull, also used for its shadow).
im = Image.new("L", (64, 64), 0)
d = ImageDraw.Draw(im)
d.ellipse((4, 4, 60, 40), fill=255)
d.ellipse((12, 30, 52, 62), fill=230)
wing = np.asarray(im.filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
wx, wy = grid(64)
spots = np.exp(-((wx - 0.3) ** 2 + (wy + 0.35) ** 2) / 0.03)
save("wing", np.clip(1 - 0.5 * spots - 0.3 * np.clip(-wx, 0, 1), 0, 1), wing)
im = Image.new("L", (128, 64), 0)
d = ImageDraw.Draw(im)
d.polygon([(64, 18), (100, 26), (126, 22), (104, 34), (70, 34), (64, 46), (58, 34), (24, 34), (2, 22), (28, 26)],
          fill=255)
d.ellipse((58, 10, 70, 50), fill=255)
bird = np.asarray(im.filter(ImageFilter.GaussianBlur(1.0)), np.float32) / 255
save("bird", np.ones_like(bird), bird)
print("wrote", sorted(os.listdir(OUT)))
