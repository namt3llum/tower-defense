"""Shapes the battlefield of every map in scripts/maps.gd: a height grid
(roads worn in, the river cut, hills rising around the field) and a control
image the ground shader blends its surfaces by.
Run: python tools/look/maps.py OUT_DIR, then tests/bake_models.gd with MAPS=OUT_DIR.

Control image: R distance to the road's edge, G distance to the river's bank
(both 0.5 + units / 16), B broad noise, A the land's height, (h + 2) / 20."""
import os
import re
import struct
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../..")
sys.path.insert(0, HERE)
X, Z = 130.0, 90.0          # Half size of the modelled land.
PX = 4                      # Control texels per unit.
ROAD, BANK = 2.1, 1.5     # Half widths.


def noise2(x, z, cell, seed):
    """Smooth value noise at world points."""
    rng = np.random.default_rng(seed)
    g = rng.random((128, 128))
    u, v = x / cell + 40, z / cell + 40
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    fu, fv = u - i, v - j
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
    a = g[i % 128, j % 128] * (1 - fu) + g[(i + 1) % 128, j % 128] * fu
    b = g[i % 128, (j + 1) % 128] * (1 - fu) + g[(i + 1) % 128, (j + 1) % 128] * fu
    return a * (1 - fv) + b * fv


def fractal(x, z, cell, seed, o=4):
    return sum(noise2(x, z, cell / 2 ** k, seed + k) / 2 ** (k + 1) for k in range(o)) / (1 - 0.5 ** o)


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def seg(x, z, a, b):
    ax, az, bx, bz = *a, *b
    dx, dz = bx - ax, bz - az
    t = np.clip(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
    return np.hypot(x - ax - t * dx, z - az - t * dz)


def lanes(points):
    top = [((x - 640) / 10, (y - 344) / 10) for x, y in points]
    return [top, [(-x, -z) for x, z in top]]


def fields(x, z, lns, seed):
    d = np.full(x.shape, 1e9)
    for ln in lns:
        for a, b in zip(ln, ln[1:]):
            d = np.minimum(d, seg(x, z, a, b))
        # The road runs on out of the map behind the gate.
        a = ln[0]
        s = -1 if a[0] < 0 else 1
        d = np.minimum(d, seg(x, z, a, (a[0] + s * 90, a[1])))
    road = d - ROAD + (fractal(x, z, 3.0, seed + 90) - 0.5) * 0.45
    mid = (fractal(x, x * 0, 26, seed + 70) - 0.5) * smooth(np.abs(x), 50, 90) * 22 + (fractal(x, x * 0, 9, seed + 71) - 0.5) * 0.7
    river = np.abs(z - mid) - BANK - smooth(np.abs(x), 60, 95) * 2.0 + (fractal(x, z, 2.5, seed + 72) - 0.5) * 0.4
    return road, river


def height(x, z, road, river, seed, wild):
    out = np.maximum(np.abs(x) - 66, np.abs(z) - 32.5)
    out = np.where((np.abs(x) > 66) & (np.abs(z) > 32.5), np.hypot(np.maximum(np.abs(x) - 66, 0), np.maximum(np.abs(z) - 32.5, 0)), out)
    rise = smooth(out, 0, 26)
    hill = fractal(x, z, 24, seed) * 13 * wild + np.abs(fractal(x, z, 11, seed + 8) - 0.5) * 7 * wild
    # Low on the near side, so hills never hide the field.
    hill *= np.where(z > 0, 0.35, 1.0)
    h = rise * hill * smooth(river, 1, 14) * (0.12 + 0.88 * smooth(road, 1, 9))
    h += (fractal(x, z, 5, seed + 5) - 0.5) * 0.16 * smooth(road, 0.3, 2.5) * smooth(river, 0.5, 2)
    h -= 0.32 * (1 - smooth(road, -0.55, 0.35))
    h -= 1.5 * (1 - smooth(river, -0.9, 0.55))
    return h


def axis(inner, outer, step):
    a = np.arange(0, inner + 1e-6, step)
    b = inner + (outer - inner) * (np.linspace(0, 1, 15)[1:] ** 1.25)
    p = np.concatenate([a, b])
    return np.concatenate([-p[:0:-1], p])


def main(out):
    os.makedirs(out, exist_ok=True)
    src = open(os.path.join(ROOT, "scripts/maps.gd")).read()
    maps = [[tuple(map(float, p)) for p in re.findall(r"Vector2\((\d+), (\d+)\)", m)]
            for m in re.findall(r'"points": \[(.*?)\]', src, re.S)]
    wild = [0.8, 0.95, 1.25, 1.0, 1.35]
    for n, pts in enumerate(maps):
        lns = lanes(pts)
        seed = 100 * n + 7
        gx, gz = axis(68, X, 0.7), axis(33.6, Z, 0.7)
        x, z = np.meshgrid(gx, gz, indexing="xy")
        road, river = fields(x, z, lns, seed)
        h = height(x, z, road, river, seed, wild[n % 5])
        e = 0.35
        def at(dx, dz):
            r, w = fields(x + dx, z + dz, lns, seed)
            return height(x + dx, z + dz, r, w, seed, wild[n % 5])
        nx, nz = -(at(e, 0) - at(-e, 0)) / (2 * e), -(at(0, e) - at(0, -e)) / (2 * e)
        ln = np.sqrt(nx ** 2 + nz ** 2 + 1)
        v = np.stack([x, h, z, nx / ln, 1 / ln, nz / ln], -1).astype(np.float32)
        with open(os.path.join(out, "map_%d.land" % n), "wb") as f:
            f.write(struct.pack("<II", len(gx), len(gz)) + v.tobytes())
        w, hh = int(2 * X * PX), int(2 * Z * PX)
        cx, cz = np.meshgrid((np.arange(w) + 0.5) / PX - X, (np.arange(hh) + 0.5) / PX - Z)
        road, river = fields(cx, cz, lns, seed)
        h = height(cx, cz, road, river, seed, wild[n % 5])
        big = fractal(cx, cz, 17, seed + 30, 3)
        img = np.dstack([0.5 + road / 16, 0.5 + river / 16, np.clip(big * 1.7 - 0.35, 0, 1), (h + 2) / 20])
        Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(
            os.path.join(ROOT, "assets/maps/map_%d.png" % n))
        print("map", n, len(gx) * len(gz), "verts")


if __name__ == "__main__":
    os.makedirs(os.path.join(ROOT, "assets/maps"), exist_ok=True)
    main(sys.argv[1])
