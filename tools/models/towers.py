"""Defence towers (three levels each), the headquarters and the spawn gate."""
import math

from lib import *


def ring(n, r, off=0.0):
    return [(r * math.cos(math.tau * (i + off) / n), r * math.sin(math.tau * (i + off) / n), math.degrees(math.tau * (i + off) / n))
            for i in range(n)]


def foundation(m, lv):
    m.joint()
    m.cyl(2.12, 0.5, (0, 0, 0.12), (0, 0, 22.5), "concrete", r2=1.98, n=8, bevel=0.08)
    m.cyl(1.72, 0.3, (0, 0, 0.5), (0, 0, 22.5), "hull", n=8, bevel=0.06)
    m.torus(1.6, 0.055, (0, 0, 0.66), mat="g_team", n=32, m=6)
    for x, y, a in ring(8, 1.86):
        m.cyl(0.07, 0.1, (x, y, 0.4), mat="steel", n=6, bevel=0.0)
    if lv >= 2:
        for x, y, a in ring(4, 1.72, 0.5):
            m.prism([(-0.42, 0), (0.42, 0), (0.3, 0.42), (-0.12, 1.0), (-0.42, 1.0)], 0.7, (x, y, 0.3), (0, 0, a), "plate", 0.06, inset=0.1)
            m.box((0.1, 0.4, 0.09), (x * 1.13, y * 1.13, 0.86), (0, -55, a), "g_team", 0)
    if lv >= 3:
        for x, y, a in ring(4, 1.78, 0.0):
            m.box((0.34, 0.9, 0.5), (x, y, 0.55), (0, 0, a), "gold", 0.07)
            m.cyl(0.07, 0.7, (x, y, 1.0), mat="steel", n=8, bevel=0.0)
            m.ball(0.11, (x, y, 1.4), mat="g_amber", sub=1)


def gun(lv):
    m = Model("gun_%d" % lv)
    foundation(m, lv)
    m.cyl(0.95, 0.5, (0, 0, 0.85), mat="dark", n=20, bevel=0.06)
    m.cyl(0.72, 0.4, (0, 0, 1.2), mat="steel", n=20, bevel=0.05)
    Y = J(YAW)
    m.joint(Y)
    m.cyl(1.0, 0.18, (0, 0, 1.42), mat="hull", n=20, bevel=0.05)
    # Sloped armoured body.
    m.prism([(-1.1, 0), (0.75, 0), (1.05, 0.35), (0.55, 1.02), (-0.75, 1.08), (-1.2, 0.6)], 1.3, (0, 0, 1.5), mat="plate", bevel=0.07, inset=0.16)
    m.prism([(-0.5, 0), (0.35, 0), (0.2, 0.2), (-0.4, 0.2)], 0.7, (-0.1, 0, 2.55), mat="team", bevel=0.04)
    m.box((0.12, 0.5, 0.12), (0.83, 0, 2.18), (0, 35, 0), "g_team", 0)
    m.box((0.5, 0.9, 0.5), (-1.15, 0, 1.95), mat="hull", bevel=0.07)
    for i in range(3):
        m.box((0.06, 0.66, 0.06), (-1.42, 0, 1.8 + i * 0.15), mat="dark", bevel=0)
    for s in (-1, 1):
        m.joint(Y)
        y = s * 0.92
        m.box((0.95, 0.42, 0.62), (0.05, y, 1.98), mat="hull", bevel=0.08)
        m.cyl(0.36, 0.36, (-0.3, s * 1.2, 1.9), mat="olive", axis="y", n=16)
        m.cyl(0.14, 0.4, (-0.3, s * 1.24, 1.9), mat="steel", axis="y", n=10)
        levels = [0.0] if lv < 3 else [0.17, -0.17]
        for dz in levels:
            z = 2.0 + dz
            if lv == 1:
                m.joint(Y, J(RECOIL, (0, 0, 0), 0.32, 0.0 if s > 0 else 0.5))
                m.cyl(0.13, 0.6, (0.75, y, z), mat="hull", axis="x", n=12)
                m.cyl(0.075, 1.3, (1.4, y, z), mat="steel", axis="x", n=10, bevel=0.0)
                m.cyl(0.12, 0.3, (2.0, y, z), mat="dark", axis="x", n=10, bevel=0.03)
            else:
                m.joint(Y, J(SPIN, (0, y, z), 1.0))
                R = 0.13 if lv == 2 else 0.095
                m.cyl(R * 2.0, 0.2, (0.62, y, z), mat="steel", axis="x", n=14, bevel=0.03)
                m.cyl(R * 1.8, 0.1, (1.35, y, z), mat="dark", axis="x", n=14, bevel=0.02)
                m.cyl(R * 1.8, 0.12, (2.0, y, z), mat="gold" if lv == 3 else "copper", axis="x", n=14, bevel=0.02)
                for k in range(5):
                    a = k * math.tau / 5
                    m.cyl(R * 0.46, 1.55, (1.4, y + R * math.cos(a), z + R * math.sin(a)), mat="steel", axis="x", n=6, bevel=0)
    m.joint(Y)
    if lv >= 2:
        for s in (-1, 1):
            m.prism([(-0.6, 0), (0.6, 0.1), (0.35, 0.62), (-0.45, 0.62)], 0.12, (-0.05, s * 1.28, 2.1), (s * 14, 0, 0), "team", 0.04)
    if lv >= 3:
        m.joint(Y, J(ROTOR, (-0.75, 0, 0), 2.0))
        m.cyl(0.05, 0.4, (-0.75, 0, 2.8), mat="steel", n=8, bevel=0)
        m.box((0.12, 0.9, 0.34), (-0.7, 0, 3.05), (0, 12, 0), "plate", 0.04)
        m.box((0.05, 0.7, 0.05), (-0.62, 0, 3.05), mat="g_amber", bevel=0)
    m.marks["muzzle"] = (2.2, 0.92, 2.0)
    m.marks["top"] = (0, 0, 3.0)
    return m


def cannon(lv):
    m = Model("cannon_%d" % lv)
    foundation(m, lv)
    m.cyl(1.35, 0.55, (0, 0, 0.85), mat="hull", r2=1.15, n=8, bevel=0.07)
    Y = J(YAW)
    m.joint(Y)
    m.cyl(1.25, 0.2, (0, 0, 1.22), mat="dark", n=24)
    # Two cheek plates carry the barrel.
    for s in (-1, 1):
        m.prism([(-1.15, 0), (0.85, 0), (0.95, 0.5), (0.35, 1.35), (-0.45, 1.35), (-1.3, 0.55)], 0.34, (0, s * 0.92, 1.3), mat="sand", bevel=0.08)
        m.cyl(0.36, 0.16, (0, s * 1.12, 2.1), mat="steel", axis="y", n=16)
        m.cyl(0.16, 0.2, (0, s * 1.16, 2.1), mat="g_hot", axis="y", n=12, bevel=0)
        m.box((0.7, 0.06, 0.16), (-0.55, s * 1.1, 1.68), mat="team", bevel=0.0)
        if lv >= 2:
            m.prism([(-0.7, 0), (1.0, 0), (1.2, 0.45), (0.8, 0.9), (-0.5, 0.9)], 0.16, (0.1, s * 1.24, 1.25), (s * 6, 0, 0), "team", 0.05)
    m.box((0.9, 1.3, 0.6), (-0.95, 0, 1.6), mat="hull", bevel=0.1)
    R = J(RECOIL, (0, 0, 0), 0.6)
    bores = [0.0] if lv < 3 else [-0.36, 0.36]
    L = 0.0 if lv == 1 else 0.35
    for b in bores:
        k = 1.0 if lv < 3 else 0.72
        m.joint(Y, REST)
        m.cyl(0.52 * k, 0.9, (0.35, b, 2.15), (0, -8, 0), "hull", axis="x", n=20)
        m.joint(Y, R)
        m.cyl(0.36 * k, 2.0 + L, (1.3 + L / 2, b, 2.28), (0, -8, 0), "steel", axis="x", n=18, bevel=0.03, r2=0.3 * k)
        for i in range(3):
            m.cyl(0.4 * k, 0.09, (0.95 + i * 0.26, b, 2.235 + i * 0.037), (0, -8, 0), "copper" if lv < 3 else "gold", axis="x", n=18, bevel=0.02)
        x = 2.3 + L
        m.cyl(0.47 * k, 0.5, (x, b, 2.42 + L * .07), (0, -8, 0), "dark", axis="x", n=18, bevel=0.05)
        m.cyl(0.27 * k, 0.06, (x + 0.25, b, 2.46 + L * .07), (0, -8, 0), "rubber", axis="x", n=16, bevel=0)
        m.cyl(0.6 * k, 0.8, (-0.45, b, 2.05), (0, -8, 0), "hull", axis="x", n=20, bevel=0.1)
    m.joint(Y)
    if lv >= 3:
        for i in range(4):
            m.box((0.08, 1.1, 0.1), (-1.42, 0, 1.42 + i * 0.14), mat="g_hot", bevel=0)
        m.box((0.5, 0.9, 0.18), (-0.35, 0, 2.72), mat="team", bevel=0.05)
    m.marks["muzzle"] = (2.7, 0, 2.5)
    m.marks["top"] = (0, 0, 3.0)
    return m


def frost(lv):
    m = Model("frost_%d" % lv)
    foundation(m, lv)
    m.lathe([(0, 0.6), (1.3, 0.62), (1.32, 0.85), (1.05, 1.0), (0.72, 1.15), (0.62, 1.4), (0.8, 1.5), (0.8, 1.6), (0, 1.62)], mat="plate", n=24, angle=35)
    m.torus(0.68, 0.07, (0, 0, 1.28), mat="g_ice", n=24, m=6)
    n = 3 if lv == 1 else 4
    for x, y, a in ring(n, 1.18):
        m.cyl(0.27, 0.85, (x, y, 1.1), mat="white", n=14, bevel=0.09, seg=2)
        m.cyl(0.285, 0.12, (x, y, 1.1), mat="g_ice", n=14, bevel=0)
        m.cyl(0.13, 0.12, (x, y, 1.58), mat="steel", n=8)
    # Claws round the core.
    for x, y, a in ring(n, 0.0, 0.5):
        m.at(rot=(0, 0, a))
        m.limb([((0.6, 0, 1.4), 0.16), ((1.0, 0, 2.0), 0.13), ((0.95, 0, 2.7), 0.1), ((0.55, 0, 3.2), 0.05)], "steel", n=8)
        m.box((0.16, 0.24, 0.8), (1.12, 0, 2.25), (0, 3, 0), "team", 0.05)
        m.at()
    s = [0.8, 0.95, 1.1][lv - 1]
    m.joint(J(BOB, (0, 0, 0), 0.14), J(ROTOR, (0, 0, 0), 0.5))
    m.lathe([(0, -0.95), (0.42, -0.15), (0.46, 0.12), (0, 1.05)], (0, 0, 2.45), mat="ice", n=6, angle=10, ) if lv == 1 else \
        m.lathe([(0, -0.95 * s), (0.44 * s, -0.15), (0.48 * s, 0.15), (0, 1.15 * s)], (0, 0, 2.5), mat="ice", n=6, angle=10)
    if lv >= 2:
        for x, y, a in ring(3, 0.52):
            m.lathe([(0, -0.35), (0.14, 0), (0, 0.45)], (x, y, 2.35), (12, 0, a), "ice", n=5, angle=10)
    m.joint(J(ROTOR, (0, 0, 0), 1.2))
    m.torus(1.3 if lv < 3 else 1.4, 0.05, (0, 0, 2.35), (6, 0, 0), "steel", n=36, m=6)
    for x, y, a in ring(3, 1.3 if lv < 3 else 1.4):
        m.box((0.22, 0.4, 0.2), (x, y, 2.35 + y * math.tan(math.radians(6))), (0, 0, a), "g_ice", 0)
    if lv >= 3:
        m.joint(J(ROTOR, (0, 0, 0), -1.7))
        m.torus(1.12, 0.05, (0, 0, 2.75), (-14, 0, 0), "gold", n=32, m=6)
    m.marks["muzzle"] = (0, 0, 2.6)
    m.marks["top"] = (0, 0, 3.7)
    return m


def sniper(lv):
    m = Model("sniper_%d" % lv)
    foundation(m, lv)
    H = 3.1
    # Lattice mast.
    m.box((1.35, 1.35, 0.5), (0, 0, 0.85), mat="hull", bevel=0.12)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.limb([((sx * 0.85, sy * 0.85, 0.6), 0.13), ((sx * 0.42, sy * 0.42, H - 0.2), 0.09)], "steel", n=8)
    for z, w in ((1.45, 0.72), (2.1, 0.58), (2.7, 0.48)):
        for r in range(4):
            m.at(rot=(0, 0, 90 * r))
            m.box((0.08, w * 2, 0.08), (w, 0, z), mat="hull", bevel=0)
            m.at()
    m.cyl(0.22, H - 0.8, (0, 0, 1.9), mat="dark", n=12)
    m.box((0.5, 0.5, 0.16), (0, 0, 2.05), mat="g_team", bevel=0)
    m.cyl(0.8, 0.22, (0, 0, H), mat="plate", n=8, bevel=0.06)
    Y = J(YAW)
    m.joint(Y)
    z = H + 0.62
    m.cyl(0.4, 0.4, (0, 0, H + 0.2), mat="steel", n=16)
    m.prism([(-1.35, -0.3), (0.7, -0.35), (0.95, 0.0), (0.6, 0.4), (-0.9, 0.42), (-1.45, 0.1)], 0.72, (0, 0, z), mat="hull", bevel=0.07, inset=0.14)
    m.prism([(-1.1, 0), (0.3, 0), (0.15, 0.2), (-0.95, 0.2)], 0.5, (0, 0, z + 0.36), mat="team", bevel=0.04)
    m.cyl(0.15, 0.8, (-0.1, 0, z + 0.75), mat="dark", axis="x", n=12)
    m.cyl(0.12, 0.05, (0.32, 0, z + 0.75), mat="g_red", axis="x", n=12, bevel=0)
    m.box((0.5, 0.5, 0.55), (-1.45, 0, z - 0.12), mat="plate", bevel=0.08)
    L = [2.6, 3.0, 3.4][lv - 1]
    m.joint(Y, J(RECOIL, (0, 0, 0), 0.5))
    for s in (-1, 1):
        m.prism([(0.4, -0.2), (0.6 + L, -0.07), (0.75 + L, 0.05), (0.6 + L, 0.13), (0.4, 0.22)], 0.13, (0, s * 0.19, z), mat="steel" if lv < 3 else "gold", bevel=0.03)
    m.box((L - 0.1, 0.07, 0.1), (0.5 + L / 2, 0, z), mat="g_violet", bevel=0)
    for i in range(2 + lv):
        m.box((0.16, 0.62, 0.5), (0.95 + i * (L - 0.7) / (1 + lv), 0, z), mat="dark", bevel=0.05)
        if lv >= 2:
            m.box((0.07, 0.66, 0.08), (0.95 + i * (L - 0.7) / (1 + lv), 0, z + 0.22), mat="g_violet", bevel=0)
    m.joint(Y)
    if lv >= 2:
        for s in (-1, 1):
            m.prism([(-1.2, -0.3), (0.2, -0.3), (0.45, 0.1), (0.1, 0.42), (-1.0, 0.42)], 0.1, (0, s * 0.5, z), mat="plate", bevel=0.04)
            m.cyl(0.16, 0.7, (-0.85, s * 0.66, z - 0.05), mat="g_violet" if lv == 3 else "copper", axis="x", n=12, bevel=0.03)
    m.marks["muzzle"] = (0.8 + L, 0, z)
    m.marks["top"] = (0, 0, H + 1.6)
    return m


def hq():
    """The command centre each side defends, facing its gate along +X."""
    m = Model("hq")
    m.cyl(3.7, 0.6, (0, 0, 0.1), (0, 0, 22.5), "concrete", r2=3.5, n=8, bevel=0.1)
    m.cyl(3.15, 0.3, (0, 0, 0.5), (0, 0, 22.5), "hull", n=8, bevel=0.08)
    m.torus(3.0, 0.07, (0, 0, 0.66), mat="g_team", n=40, m=6)
    # Main hall: stacked bevelled octagons.
    m.cyl(2.35, 1.5, (0, 0, 1.35), (0, 0, 22.5), "plate", r2=2.05, n=8, bevel=0.12)
    m.cyl(2.12, 0.28, (0, 0, 2.2), (0, 0, 22.5), "team", n=8, bevel=0.06)
    m.cyl(1.7, 1.1, (0, 0, 2.85), (0, 0, 22.5), "plate", r2=1.35, n=8, bevel=0.12)
    m.cyl(1.55, 0.16, (0, 0, 2.62), (0, 0, 22.5), "g_team", n=8, bevel=0)
    for x, y, a in ring(8, 2.1):
        if abs(a) < 1:
            continue
        m.box((0.16, 0.75, 0.32), (x * 0.985, y * 0.985, 1.5), (0, -11, a), "dark", 0.04)
        m.box((0.18, 0.55, 0.1), (x * 0.99, y * 0.99, 1.5), (0, -11, a), "g_white", 0)
    # Gate.
    m.box((0.7, 1.7, 1.55), (2.1, 0, 1.2), mat="hull", bevel=0.12)
    m.box((0.12, 1.1, 1.1), (2.47, 0, 1.08), mat="dark", bevel=0.05)
    for z in (0.75, 1.05, 1.35):
        m.box((0.06, 0.95, 0.06), (2.54, 0, z), mat="g_team", bevel=0)
    # Corner towers with buttresses.
    for x, y, a in ring(4, 2.75, 0.5):
        m.cyl(0.62, 2.3, (x, y, 1.5), (0, 0, a), "hull", r2=0.5, n=8, bevel=0.08)
        m.cyl(0.66, 0.3, (x, y, 2.6), (0, 0, a), "team", n=8, bevel=0.06)
        m.cyl(0.4, 0.3, (x, y, 2.9), (0, 0, a), "steel", n=8, bevel=0.06)
        m.ball(0.2, (x, y, 3.1), mat="g_team", sub=2)
    # Command dome, mast and dish.
    m.lathe([(1.22, 0), (1.15, 0.35), (0.85, 0.75), (0.4, 0.98), (0, 1.05)], (0, 0, 3.35), mat="hull", n=24, angle=50)
    m.torus(1.2, 0.09, (0, 0, 3.4), mat="gold", n=28, m=6)
    m.cyl(0.07, 2.2, (-0.55, 0.55, 4.9), mat="steel", n=8, bevel=0)
    m.ball(0.13, (-0.55, 0.55, 6.05), mat="g_red", sub=1)
    for z, w in ((4.9, 0.9), (5.4, 0.6)):
        m.box((0.05, w, 0.05), (-0.55, 0.55, z), (0, 0, 40), "steel", 0)
    m.joint(J(ROTOR, (0, 0, 0), 0.35))
    m.cyl(0.14, 0.6, (0, 0, 4.6), mat="steel", n=10)
    m.lathe([(0, 0), (0.45, 0.06), (0.85, 0.3), (1.05, 0.58), (0.98, 0.56), (0.8, 0.36), (0.42, 0.14), (0, 0.1)], (0.1, 0, 5.0), (0, 62, 0), "white", n=24, angle=60)
    m.limb([((0.1, 0, 5.0), 0.05), ((0.85, 0, 5.4), 0.03)], "steel", n=6)
    m.ball(0.1, (0.88, 0, 5.42), mat="g_amber", sub=1)
    m.marks["top"] = (0, 0, 6.2)
    return m


def gate():
    """The portal enemy troops step out of, facing +X."""
    m = Model("gate")
    for s in (-1, 1):
        m.box((1.8, 1.3, 0.7), (0, s * 2.9, 0.25), mat="concrete", bevel=0.12)
        m.prism([(-0.7, 0), (0.7, 0), (0.45, 2.6), (0.05, 3.7), (-0.4, 3.7), (-0.55, 2.4)], 0.8, (0, s * 2.85, 0.4), (s * 7, 0, 0), "hull", 0.1, inset=0.1)
        m.prism([(-0.4, 0), (0.55, 0), (0.35, 1.9), (-0.25, 1.9)], 0.18, (0.05, s * 3.33, 0.9), (s * 7, 0, 0), "team", 0.05)
        m.box((0.14, 0.14, 2.2), (0.5, s * 2.5, 1.9), (s * 7, -6, 0), "g_team", 0)
        m.limb([((0, s * 2.45, 4.0), 0.3), ((0, s * 1.5, 4.7), 0.24), ((0, s * 0.5, 4.95), 0.2)], "hull", n=8)
        m.cyl(0.3, 0.35, (0, s * 2.45, 4.05), mat="steel", axis="x", n=12)
    m.cyl(0.5, 0.5, (0, 0, 4.95), mat="steel", axis="x", n=8, bevel=0.08)
    m.cyl(0.32, 0.56, (0, 0, 4.95), mat="g_team", axis="x", n=8, bevel=0)
    return m


def beacon():
    """Small light post along the road."""
    m = Model("beacon")
    m.cyl(0.2, 0.2, (0, 0, 0.08), mat="concrete", n=8)
    m.box((0.16, 0.16, 0.9), (0, 0, 0.55), mat="hull", bevel=0.03)
    m.box((0.18, 0.18, 0.2), (0, 0, 0.85), mat="g_team", bevel=0)
    m.box((0.22, 0.22, 0.08), (0, 0, 1.0), mat="dark", bevel=0.02)
    return m


def crate():
    m = Model("crate")
    m.box((1.1, 0.8, 0.7), (0, 0, 0.35), mat="olive", bevel=0.08)
    m.box((0.16, 0.84, 0.74), (0.3, 0, 0.35), mat="hull", bevel=0.03)
    m.box((0.16, 0.84, 0.74), (-0.3, 0, 0.35), mat="hull", bevel=0.03)
    m.box((0.6, 0.55, 0.5), (0.75, 0.75, 0.25), (0, 0, 24), "sand", 0.07)
    return m


ALL = [lambda f=f, l=l: f(l) for f in (gun, cannon, frost, sniper) for l in (1, 2, 3)] + [hq, gate, beacon, crate]
