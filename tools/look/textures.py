"""Draws the game's tileable surface textures from noise: ground, road and
rock for each biome (albedo with height in alpha), water ripples, and the
wear-and-grain map the models share.
Run: python tools/look/textures.py  (writes assets/tex/)"""
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/tex")
N = 512


def fbm(beta, seed, n=N, lo=1.0, hi=1e9, stretch=(1, 1)):
    """Tileable noise with a 1/f^beta spectrum, scaled to 0..1."""
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((n, n)))
    ky, kx = np.meshgrid(np.fft.fftfreq(n) * n * stretch[0], np.fft.fftfreq(n) * n * stretch[1], indexing="ij")
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    a = k ** (-beta / 2) * (k >= lo) * (k <= hi)
    a[0, 0] = 0
    x = np.real(np.fft.ifft2(f * a))
    lo_, hi_ = np.percentile(x, [1, 99])
    return np.clip((x - lo_) / (hi_ - lo_), 0, 1)


def cells(count, seed, n=N, jitter=1.0):
    """Tileable Voronoi: distance to the nearest point, gap to the second, cell id."""
    rng = np.random.default_rng(seed)
    g = int(np.sqrt(count))
    base = np.stack(np.meshgrid(np.arange(g), np.arange(g), indexing="ij"), -1).reshape(-1, 2) + 0.5
    pts = (base + (rng.random((g * g, 2)) - 0.5) * jitter) / g * n
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    d1 = np.full((n, n), 1e9, np.float32)
    d2 = d1.copy()
    cid = np.zeros((n, n), np.int32)
    for i, (py, px) in enumerate(pts):
        dy = np.abs(yy - py); dy = np.minimum(dy, n - dy)
        dx = np.abs(xx - px); dx = np.minimum(dx, n - dx)
        d = np.hypot(dy, dx)
        near = d < d1
        d2 = np.where(near, d1, np.minimum(d2, d))
        cid = np.where(near, i, cid)
        d1 = np.where(near, d, d1)
    s = n / g
    return d1 / s, (d2 - d1) / s, rng.random(g * g)[cid]


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(h, cols):
    h = np.clip(h, 0, 1) * (len(cols) - 1)
    i = np.minimum(h.astype(int), len(cols) - 2)
    f = (h - i)[..., None]
    c = np.array([[int(x[j:j + 2], 16) for j in (0, 2, 4)] for x in cols], np.float32)
    return c[i] * (1 - f) + c[i + 1] * f


def shade(rgb, k):
    return rgb * k[..., None]


def save(name, rgb, height):
    a = np.dstack([np.clip(rgb, 0, 255), np.clip(height, 0, 1) * 255]).astype(np.uint8)
    Image.fromarray(a, "RGBA").save(os.path.join(OUT, name + ".png"))


def cavity(h, k=2.2):
    """Darkens dips: height minus its blurred self."""
    f = np.fft.fft2(h)
    fy, fx = np.meshgrid(np.fft.fftfreq(N), np.fft.fftfreq(N), indexing="ij")
    b = np.real(np.fft.ifft2(f * np.exp(-(fx ** 2 + fy ** 2) * 2 * (np.pi * 7) ** 2)))
    return np.clip(1 + (h - b) * k, 0.45, 1.4)


def pebbles(count, seed, size=0.34, keep=0.5):
    d, _, cid = cells(count, seed)
    r = size * (0.45 + 0.55 * ((cid * 7.13) % 1))
    m = (cid < keep) * np.clip(1 - (d / r) ** 2, 0, 1) ** 0.5
    return m, cid


def turf(name, cols, seed, blades=1.0):
    fine = fbm(0.6, seed, lo=30) * 0.5 + fbm(1.6, seed + 1, lo=6) * 0.5
    big = fbm(2.6, seed + 2, hi=12)
    h = fine * 0.75 + big * 0.25
    save(name, shade(ramp(fine * 0.55 + big * 0.45, cols), cavity(h, 1.8)), h)


def dirt(name, cols, seed, stone, keep=0.32):
    h = fbm(2.2, seed) * 0.6 + fbm(1.0, seed + 1, lo=20) * 0.4
    p1, c1 = pebbles(900, seed + 2, 0.36, keep)
    p2, c2 = pebbles(3600, seed + 3, 0.36, keep)
    hh = np.maximum(h * 0.55, np.maximum(p1 * 0.85, p2 * 0.65) * (np.maximum(p1, p2) > 0.05))
    rgb = ramp(h, cols)
    for p, c in ((p2, c2), (p1, c1)):
        m = smooth(p, 0.05, 0.3)[..., None]
        rgb = rgb * (1 - m) + ramp((c * 3.7) % 1, stone) * (0.55 + 0.4 * p[..., None]) * m
    save(name, shade(rgb, cavity(hh, 1.7)), hh)


def cliff(name, cols, seed, layered=0.35):
    _, gap, cid = cells(64, seed)
    _, gap2, _ = cells(400, seed + 4)
    crack = smooth(gap, 0.0, 0.10) * (0.6 + 0.4 * smooth(gap2, 0.0, 0.12))
    f = fbm(2.3, seed + 1)
    s = fbm(2.0, seed + 2, stretch=(1, 7))
    h = (f * (1 - layered) + s * layered) * 0.7 + cid * 0.3
    h = h * (0.35 + 0.65 * crack)
    save(name, shade(ramp(f * 0.5 + s * 0.3 + cid * 0.2, cols), cavity(h, 1.9)), h)


def main():
    os.makedirs(OUT, exist_ok=True)
    turf("meadow_ground", ["2f4a1c", "44662a", "5a7d33", "7d9444"], 1)
    dirt("meadow_road", ["4b3a29", "6b543b", "86704f", "9c8763"], 2, ["6f6a60", "938c7e", "b0a893"])
    cliff("meadow_rock", ["4c4a45", "75726a", "96928a"], 3)
    turf("autumn_ground", ["43391a", "615420", "7c6b2c", "93763a"], 11)
    dirt("autumn_road", ["33261c", "4c392a", "654e3a", "7a624a"], 12, ["5c554c", "7f776a", "9b9282"])
    cliff("autumn_rock", ["454039", "6b645a", "8c8376"], 13)
    snow = fbm(2.8, 21) * 0.8 + fbm(1.4, 22, lo=16) * 0.2
    save("winter_ground", shade(ramp(snow, ["c3d2e4", "dbe6f1", "eef4fa", "fbfdff"]), cavity(snow, 0.9)), snow)
    dirt("winter_road", ["6d727a", "8b9199", "aab1ba", "c5ccd5"], 23, ["4d5258", "6d737a", "8f959c"], 0.35)
    cliff("winter_rock", ["3e444d", "5f6771", "838c97"], 24)
    yy, xx = np.mgrid[0:N, 0:N] / N
    warp = fbm(2.8, 31, hi=8)
    rip = 0.5 + 0.5 * np.sin((yy * 13 + warp * 2.6 + 0.0 * xx) * 2 * np.pi)
    sand = rip * 0.45 + fbm(2.2, 32) * 0.35 + fbm(0.3, 33, lo=60) * 0.2
    save("desert_ground", shade(ramp(sand, ["b08a56", "c9a269", "dcb97e", "ebcd96"]), cavity(sand, 0.7)), sand)
    dirt("desert_road", ["85603c", "a37a4f", "bb9264", "cda87a"], 34, ["8c6a4a", "ab8763", "c7a680"], 0.28)
    cliff("desert_rock", ["7d4f31", "a56c43", "c58b5b", "d8a877"], 35, 0.8)
    d, gap, cid = cells(144, 41)
    crust = smooth(gap, 0.0, 0.13) * (0.55 + 0.45 * cid) * 0.7 + fbm(1.8, 42) * 0.3
    save("volcanic_ground", shade(ramp(crust, ["151314", "2a2625", "3d3734", "544b46"]), cavity(crust, 1.6)), crust)
    dirt("volcanic_road", ["2e2724", "463b35", "5d5047", "74655a"], 43, ["3b3634", "5a5350", "7a726d"], 0.35)
    cliff("volcanic_rock", ["191716", "302c2a", "4a4441"], 44)
    # Water: two ripple heights and foam.
    w = np.dstack([fbm(3.2, 51, lo=3), fbm(3.0, 52, lo=5), 1 - smooth(cells(196, 53)[1], 0.0, 0.22)])
    Image.fromarray((w * 255).astype(np.uint8)).save(os.path.join(OUT, "water.png"))
    # Models: R wear blotches, G grain height, B roughness breakup.
    scr = np.maximum(fbm(1.2, 63, stretch=(1, 14)), fbm(1.2, 64, stretch=(14, 1)))
    det = np.dstack([fbm(2.4, 61) * 0.7 + fbm(1.0, 62, lo=24) * 0.3, fbm(1.7, 65, lo=4), smooth(scr, 0.35, 1.0) * 0.5 + fbm(2.0, 66) * 0.5])
    Image.fromarray((det * 255).astype(np.uint8)).save(os.path.join(OUT, "detail.png"))


main()
