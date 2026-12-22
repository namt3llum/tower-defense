"""Trees, bushes and rocks for the five biomes. Leaves are real little
polygons with normals fanned out from the crown, so they light softly."""
import math
import random

from lib import *


def leaves(m, r, blobs, count, size, tints, seed=0, droop=0.0, mat="leaf", snow=0.0):
    """Leaf quads scattered through ellipsoid blobs [(centre, radius, flatten)]."""
    rng = random.Random(seed)
    allc = sum((Vector(b[0]) for b in blobs), Vector()) / len(blobs)
    qs, ns, ts = [], [], []
    vol = [b[1] ** 2 for b in blobs]
    for _ in range(count):
        c, rad, fl = rng.choices(blobs, vol)[0]
        d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1) + 0.25)).normalized()
        t = rng.uniform(0.55, 1.0) ** 0.5
        p = Vector(c) + Vector((d.x, d.y, d.z * fl)) * rad * t
        out = (d * 0.75 + (p - allc).normalized() * 0.5 + Vector((0, 0, 0.35))).normalized()
        f = (out + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.7, 0.7))) * 0.7).normalized()
        a = f.cross(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))).normalized()
        b = f.cross(a)
        a = (a - Vector((0, 0, droop))).normalized()
        s = size * rng.uniform(0.7, 1.3)
        qs.append((p, p + a * s * 0.5 + b * s * 0.32, p + a * s, p + a * s * 0.5 - b * s * 0.32))
        ns.append(out)
        if snow and out.z > 0.35 and rng.random() < snow:
            ts.append(None)
        else:
            k = rng.uniform(0.75, 1.2) * (0.62 + 0.45 * t)
            tc = rng.choice(tints)
            ts.append((tc[0] * k, tc[1] * k, tc[2] * k))
    reg = [i for i, t in enumerate(ts) if t]
    sn = [i for i, t in enumerate(ts) if not t]
    m.quads([qs[i] for i in reg], mat, [ns[i] for i in reg], [ts[i] for i in reg])
    if sn:
        m.quads([qs[i] for i in sn], "snow", [ns[i] for i in sn])


def rel(hexes, mat="leaf"):
    b = srgb(MATS[mat][0])
    return [tuple(srgb(h)[i] / b[i] for i in range(3)) for h in hexes]


def trunk(m, h, r, mat, branches, rng, lean=0.3, spread=1.0):
    top = Vector((rng.uniform(-lean, lean), rng.uniform(-lean, lean), h))
    m.limb([((0, 0, -0.2), r * 1.6), ((0, 0, h * 0.18), r), (top * 0.6, r * 0.75), (top, r * 0.4)], mat, n=6, rough=0.35, seed=rng.random() * 9)
    tips = []
    for i in range(branches):
        a = math.tau * (i + rng.uniform(-0.2, 0.2)) / branches
        z = h * rng.uniform(0.5, 0.85)
        b = Vector((top.x * z / h, top.y * z / h, z))
        t = b + Vector((math.cos(a), math.sin(a), rng.uniform(0.5, 0.9))) * h * 0.38 * spread
        m.limb([(b, r * 0.45), (b.lerp(t, 0.55) + Vector((0, 0, -0.08)), r * 0.28), (t, 0.04)], mat, n=4)
        tips.append(t)
    return top, tips


def broadleaf(name, h, R, tints, seed, bark="bark", n=900, size=0.42):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        m.joint(J(SWAY, (0, 0, 0), 0.018, rng.random()))
        top, tips = trunk(m, h, 0.24 * h / 3.2, bark, 5, rng)
        blobs = [(top + Vector((0, 0, R * 0.45)), R * 0.85, 0.8)] + [(t, R * rng.uniform(0.5, 0.68), 0.75) for t in tips]
        leaves(m, R, blobs, n, size, rel(tints), seed)
        return m
    return f


def pine(name, h, R, tints, seed, snow=0.0, layers=9, n=520):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        m.joint(J(SWAY, (0, 0, 0), 0.014, rng.random()))
        m.limb([((0, 0, -0.2), 0.26), ((0, 0, h * 0.5), 0.15), ((0, 0, h), 0.03)], "bark", n=7, rough=0.2)
        tint = rel(tints)
        qs, ns, ts, sq, sn = [], [], [], [], []
        for i in range(n):
            u = (rng.random() ** 0.72)
            layer = math.floor((1 - u) * layers) / layers
            z = h * (0.16 + 0.84 * (layer + 0.03))
            rad = R * (1 - layer) ** 0.85 + 0.12
            a = rng.uniform(0, math.tau)
            t = rng.uniform(0.25, 1.0) ** 0.6
            d = Vector((math.cos(a), math.sin(a), 0))
            p = d * rad * t + Vector((0, 0, z - t * rad * 0.38 + rng.uniform(-0.08, 0.08)))
            f2 = (d + Vector((0, 0, -0.45)) + Vector((rng.uniform(-.5, .5), rng.uniform(-.5, .5), rng.uniform(-.2, .2)))).normalized()
            b = f2.cross(Vector((0, 0, 1))).normalized()
            s = 0.82 * rng.uniform(0.7, 1.25)
            q = (p, p + f2 * s * 0.45 + b * s * 0.25, p + f2 * s, p + f2 * s * 0.45 - b * s * 0.25)
            nn = (d * 0.8 + Vector((0, 0, 0.75))).normalized()
            if rng.random() < snow * (0.4 + 0.6 * t):
                sq.append([v + Vector((0, 0, 0.03)) for v in q])
                sn.append(nn)
            else:
                k = rng.uniform(0.75, 1.2) * (0.45 + 0.6 * t)
                c = rng.choice(tint)
                qs.append(q); ns.append(nn); ts.append((c[0] * k, c[1] * k, c[2] * k))
        m.quads(qs, "leaf", ns, ts)
        if sq:
            m.quads(sq, "snow", sn)
        return m
    return f


def bare(name, h, seed, mat="char", ember=False, snow=False):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        top, tips = trunk(m, h, 0.26, mat, 6, rng, 0.5, 1.25)
        for t in tips + [top]:
            for i in range(3):
                d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.2, 1.1))) * 0.8
                m.limb([(t * 0.93, 0.06), (t + d, 0.015)], mat, n=3)
        if ember:
            for i in range(7):
                a = rng.uniform(0, math.tau)
                z = rng.uniform(0.2, h * 0.7)
                m.ball(0.07, (0.24 * math.cos(a), 0.24 * math.sin(a), z), mat="lava", sub=1, squash=(1, 1, 2.6))
        return m
    return f


def bush(name, R, tints, seed, n=230, snow=0.0, size=0.42):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        m.joint(J(SWAY, (0, 0, 0), 0.02, rng.random()))
        blobs = [((rng.uniform(-.7, .7) * R, rng.uniform(-.7, .7) * R, R * 0.42), R * rng.uniform(0.55, 0.8), 0.75) for _ in range(5)]
        leaves(m, R, blobs, n, size, rel(tints), seed, snow=snow)
        return m
    return f


def rock(name, R, seed, mat="stone", parts=3, squash=0.75, tint2=None, moss=None, glow=False):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        def shade(p, n):
            v = 0.82 + 0.3 * noise.fractal(p * 1.3, 1, 2, 3)
            if moss and n.z > 0.55 and noise.noise(p * 1.1 + Vector((seed, 0, 0))) > -0.1:
                b = srgb(MATS[mat][0])
                return tuple(v * moss[i] / b[i] for i in range(3))
            return (v, v, v)
        for i in range(parts):
            r = R * (1.0 if i == 0 else rng.uniform(0.35, 0.62))
            a = rng.uniform(0, math.tau)
            d = 0 if i == 0 else R * rng.uniform(0.75, 1.0)
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
            # Slice the ball with random planes: crisp broken faces.
            cuts = [(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.7) + 0.1)).normalized(), rng.uniform(0.62, 0.9)) for _ in range(13)]
            for v in bm.verts:
                for n, c in cuts:
                    over = v.co.dot(n) - c
                    if over > 0:
                        v.co -= n * over
                v.co += v.co * 0.05 * noise.fractal(v.co * 3 + Vector((seed, i, 0)), 1, 2, 3)
                v.co = Vector((v.co.x * rng_s[i % 3], v.co.y, v.co.z * squash)) * r
            m.emit(bm, mat, angle=24, tint=shade, loc=(d * math.cos(a), d * math.sin(a), r * squash * 0.35), rot=(0, 0, rng.uniform(0, 360)))
            if glow:
                for _ in range(3):
                    b = rng.uniform(0, math.tau)
                    m.ball(r * 0.13, (d * math.cos(a) + r * 0.8 * math.cos(b), d * math.sin(a) + r * 0.8 * math.sin(b), 0.08), mat="lava", sub=1, squash=(1.6, 1.6, 0.6))
        return m
    rng_s = [1.15, 0.9, 1.3]
    return f


def mesa(name, R, H, seed):
    """Layered desert rock stack."""
    def f():
        m = Model(name)
        rng = random.Random(seed)
        bands = [(1, 1, 1), (1.25, 1.12, 1.0), (0.82, 0.76, 0.72), (1.12, 0.95, 0.82)]
        def shade(p, n):
            return tuple(c * (0.9 + 0.2 * noise.noise(p * 2)) for c in bands[int((p.z + 0.12 * noise.noise(p * 1.5)) / H * 9) % 4])
        prof, z = [(0, H)], H
        prof = []
        for i in range(10):
            u = i / 9
            prof.append((R * (1.15 - 0.45 * u) * (1.0 + (0.09 if i % 2 else -0.06)), H * u))
        prof.append((0, H))
        bm = bmesh.new()
        N = 18
        rings = []
        for r, z in prof[:-1]:
            rings.append([bm.verts.new((r * math.cos(k * math.tau / N) * (1 + 0.22 * noise.noise(Vector((math.cos(k * math.tau / N) * 1.4, math.sin(k * math.tau / N) * 1.4, z * 0.15 + seed)))),
                                        r * math.sin(k * math.tau / N) * (1 + 0.22 * noise.noise(Vector((math.cos(k * math.tau / N) * 1.4 + 9, math.sin(k * math.tau / N) * 1.4, z * 0.15 + seed)))), z - 0.1)) for k in range(N)])
        for a, b in zip(rings, rings[1:]):
            for k in range(N):
                bm.faces.new((a[k], a[(k + 1) % N], b[(k + 1) % N], b[k]))
        bm.faces.new(rings[-1])
        m.emit(bm, "redrock", angle=28, tint=shade)
        for i in range(4):
            a = rng.uniform(0, math.tau)
            m.ball(R * rng.uniform(0.16, 0.3), (R * 1.25 * math.cos(a), R * 1.25 * math.sin(a), 0.1), mat="redrock", sub=2, rough=0.25, flat=True, seed=i)
        return m
    return f


def cactus(name, h, seed, arms=2):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        def ribbed(pts, r):
            bm = bmesh.new()
            N, rings = 20, []
            P = [Vector(p) for p in pts]
            path = []
            for i in range(len(P) - 1):
                for s in range(4):
                    path.append(P[i].lerp(P[i + 1], s / 4))
            path.append(P[-1])
            for i, p in enumerate(path):
                d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
                x = d.cross(Vector((0.02, 1, 0))).normalized()
                y = d.cross(x)
                u = i / (len(path) - 1)
                rr = r * (1.0 if u < 0.8 else math.sqrt(max(0.05, 1 - ((u - 0.8) / 0.2) ** 2)))
                rings.append([bm.verts.new(p + (x * math.cos(k * math.tau / N) + y * math.sin(k * math.tau / N)) * rr * (1.0 if k % 2 else 0.78)) for k in range(N)])
            for a, b in zip(rings, rings[1:]):
                for k in range(N):
                    bm.faces.new((a[k], a[(k + 1) % N], b[(k + 1) % N], b[k]))
            bm.faces.new(rings[-1])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            m.emit(bm, "cactus", angle=50, tint=lambda p, n: (0.8 + p.z / h * 0.4,) * 3)
        ribbed([(0, 0, -0.1), (0, 0, h * 0.5), (0.05, 0, h)], 0.42)
        for i in range(arms):
            a = i * math.pi + rng.uniform(-0.5, 0.5)
            z = h * rng.uniform(0.35, 0.5)
            c, s = math.cos(a), math.sin(a)
            ribbed([(0, 0, z), (c * 0.85, s * 0.85, z + 0.1), (c * 1.05, s * 1.05, z + 0.6), (c * 1.05, s * 1.05, z + h * rng.uniform(0.32, 0.5))], 0.27)
        return m
    return f


def crystals(name, seed, mat="crystal", n=6, h=2.2, base="basalt"):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        m.ball(0.9, (0, 0, 0), mat=base, sub=2, squash=(1.2, 1.2, 0.4), rough=0.3, flat=True)
        for i in range(n):
            a = math.tau * i / n + rng.uniform(-0.3, 0.3)
            k = 1.0 if i == 0 else rng.uniform(0.4, 0.75)
            d = 0.0 if i == 0 else 0.55
            r = 0.3 * k
            m.lathe([(r * 0.8, 0), (r, h * k * 0.7), (0, h * k)], (d * math.cos(a), d * math.sin(a), 0.05),
                    (0 if i == 0 else -22 * math.sin(a), 0 if i == 0 else 22 * math.cos(a), rng.uniform(0, 60)), mat, n=6, angle=12)
        return m
    return f


def tuft(name, blades, h, w, seed):
    """One clump of grass blades; white, tinted per instance in the game."""
    def f():
        m = Model(name)
        rng = random.Random(seed)
        qs, ns, ts = [], [], []
        for i in range(blades):
            a = rng.uniform(0, math.tau)
            p = Vector((math.cos(a), math.sin(a), 0)) * rng.uniform(0, 0.42)
            d = Vector((math.cos(a + rng.uniform(-1, 1)), math.sin(a + rng.uniform(-1, 1)), 0))
            side = d.cross(Vector((0, 0, 1))) * w
            hh = h * rng.uniform(0.6, 1.15)
            mid = p + Vector((0, 0, hh * 0.55)) + d * hh * 0.12
            tip = p + Vector((0, 0, hh)) + d * hh * 0.42
            v = rng.uniform(0.8, 1.15)
            qs.append((p - side, p + side, mid + side * 0.7, mid - side * 0.7))
            ns.append(Vector((0, 0, 1)))
            ts.append((0.86 * v,) * 3)
            qs.append((mid - side * 0.7, mid + side * 0.7, tip, tip))
            ns.append(Vector((0, 0, 1)))
            ts.append((1.0 * v,) * 3)
        m.quads(qs, "white", ns, ts)
        return m
    return f


def flower(name, seed):
    def f():
        m = Model(name)
        rng = random.Random(seed)
        for i in range(5):
            a = rng.uniform(0, math.tau)
            c = Vector((math.cos(a) * rng.uniform(0.1, 0.8), math.sin(a) * rng.uniform(0.1, 0.8), rng.uniform(0.35, 0.6)))
            qs = []
            for k in range(5):
                b = k * math.tau / 5
                d = Vector((math.cos(b), math.sin(b), 0.35)) * 0.17
                s = Vector((-math.sin(b), math.cos(b), 0)) * 0.08
                qs.append((c, c + d * 0.6 + s, c + d, c + d * 0.6 - s))
            m.quads(qs, "white", [Vector((0, 0, 1))] * 5)
            m.ball(0.05, c + Vector((0, 0, 0.03)), mat="gold", sub=1)
        return m
    return f


GREEN = ["4f7a2c", "5f8d33", "47702c", "7a9c3e"]
AUT = ["c4611d", "d98a26", "a8401c", "e0ab3a", "b8521a"]
AUT2 = ["d9a02c", "e8bb45", "c4781f"]
SNOWY = ["3f5a48", "4b6a52", "35503f"]
DRY = ["8a8443", "a39a55", "6f7038"]
MOSS = (0.50, 0.56, 0.30)
SNOWC = (0.93, 0.96, 1.0)

ALL = [
    broadleaf("meadow_tree_a", 3.4, 1.9, GREEN, 1, n=640, size=0.56), broadleaf("meadow_tree_b", 2.5, 1.35, ["6b9138", "7fa544", "5a8232"], 2, "bark2", n=420, size=0.46),
    pine("meadow_pine", 5.6, 1.75, ["3d6632", "4a763a", "34592e"], 3), bush("meadow_bush", 0.9, GREEN, 4),
    rock("meadow_rock_a", 1.1, 5, moss=MOSS), rock("meadow_rock_b", 1.75, 6, moss=MOSS, parts=4),
    broadleaf("autumn_tree_a", 3.4, 1.9, AUT, 11, n=640, size=0.56), broadleaf("autumn_tree_b", 2.6, 1.4, AUT2, 12, "bark2", n=440, size=0.46),
    pine("autumn_pine", 5.4, 1.7, ["5a6a30", "6c7836", "4c5c2c"], 13), bush("autumn_bush", 0.9, ["a8501f", "c47a2a", "7f6a2a"], 14),
    rock("autumn_rock_a", 1.1, 15, moss=(0.42, 0.34, 0.14)), rock("autumn_rock_b", 1.75, 16, moss=(0.42, 0.34, 0.14), parts=4),
    pine("winter_tree_a", 5.4, 1.9, SNOWY, 21, snow=0.55, n=640), bare("winter_tree_b", 3.0, 22, "bark2"),
    pine("winter_pine", 4.2, 1.5, SNOWY, 23, snow=0.65), bush("winter_bush", 0.85, SNOWY, 24, snow=0.75),
    rock("winter_rock_a", 1.1, 25, "stone2", moss=SNOWC), rock("winter_rock_b", 1.75, 26, "stone2", moss=SNOWC, parts=4),
    cactus("desert_tree_a", 4.4, 31, 2), cactus("desert_tree_b", 2.9, 32, 1),
    mesa("desert_pine", 1.9, 5.5, 33), bush("desert_bush", 0.8, DRY, 34, n=150, size=0.38),
    rock("desert_rock_a", 1.1, 35, "redrock"), mesa("desert_rock_b", 1.45, 2.3, 36),
    bare("volcanic_tree_a", 3.8, 41, ember=True), bare("volcanic_tree_b", 2.6, 42),
    crystals("volcanic_pine", 43, "chitin", 7, 4.2), crystals("volcanic_bush", 44, "lava", 5, 1.0),
    rock("volcanic_rock_a", 1.1, 45, "basalt", glow=True), rock("volcanic_rock_b", 1.75, 46, "basalt", parts=4, glow=True),
    crystals("winter_crystal", 47, "ice", 6, 1.8, "stone2"),
    tuft("grass", 6, 0.8, 0.06, 51), flower("flower", 52),
]
