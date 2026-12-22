"""The troops players send, and the wild creatures of the waves."""
import math

from lib import *


def leg(m, s, hip, knee, foot, r, armour, off, swing=0.6, bend=1.0, bulk=1.0, foot_len=0.55):
    """One robot leg: thigh swings at the hip, shin bends at the knee."""
    y = s * hip[1]
    A = J(SWING, (hip[0], y, hip[2]), swing, off)
    B = J(KNEE, (knee[0], y, knee[2]), bend, off)
    m.joint(A)
    m.cyl(r * 1.5, r * 2.4, (hip[0], y, hip[2]), mat="dark", axis="y", n=12)
    m.limb([((hip[0], y, hip[2]), r), ((knee[0], y, knee[2]), r * 0.8)], "dark", n=8)
    m.box((r * 3.0 * bulk, r * 2.6 * bulk, (hip[2] - knee[2]) * 0.72), ((hip[0] + knee[0]) / 2 + r * 0.4, y + s * r * 0.3, (hip[2] + knee[2]) / 2), (0, 8, 0), armour, r * 0.45, taper=(0.85, 0.9))
    m.joint(A, B)
    m.cyl(r * 1.25, r * 2.5, (knee[0], y, knee[2]), mat="steel", axis="y", n=10)
    m.limb([((knee[0], y, knee[2]), r * 0.8), ((foot[0], y, foot[2] + r * 1.4), r * 0.65)], "dark", n=8)
    m.box((r * 2.7 * bulk, r * 2.4 * bulk, (knee[2] - foot[2]) * 0.62), ((foot[0] + knee[0]) / 2 + r * 0.3, y, (foot[2] + knee[2]) / 2 + r * 0.2), (0, -5, 0), armour, r * 0.45, taper=(1.12, 1.1))
    m.prism([(-foot_len * 0.4, 0), (foot_len * 0.7, 0), (foot_len * 0.6, r * 0.9), (0, r * 1.8), (-foot_len * 0.4, r * 1.2)], r * 3.0 * bulk, (foot[0], y, foot[2]), mat="hull", bevel=r * 0.3)


def runner():
    """Light scout android, all legs and sensors."""
    m = Model("runner")
    for s, off in ((1, 0.0), (-1, 0.5)):
        leg(m, s, (0, 0.34, 1.75), (0.14, 0.34, 0.95), (-0.05, 0.34, 0.0), 0.13, "plate", off, 0.75, 1.35, 1.0, 0.5)
    T = J(NOD, (0, 0, 1.8), 0.07)
    m.joint(T)
    m.box((0.42, 0.62, 0.3), (0, 0, 1.82), mat="dark", bevel=0.08)
    m.at((0.1, 0, 2.35), (0, 14, 0))
    m.prism([(-0.36, -0.45), (0.22, -0.45), (0.46, 0.1), (0.3, 0.48), (-0.28, 0.5), (-0.46, 0.1)], 0.86, mat="team", bevel=0.09, inset=0.16)
    m.box((0.1, 0.34, 0.12), (0.43, 0, 0.06), mat="g_team", bevel=0)
    m.box((0.34, 0.6, 0.7), (-0.5, 0, 0.12), mat="hull", bevel=0.09)
    for s in (-1, 1):
        m.cyl(0.1, 0.5, (-0.6, s * 0.2, -0.3), (0, 15, 0), "g_amber", n=10, bevel=0)
        m.limb([((-0.55, s * 0.25, 0.4), 0.03), ((-0.85, s * 0.32, 1.1), 0.012)], "steel", n=5)
    m.at()
    # Head with a wide visor.
    m.at((0.34, 0, 3.12))
    m.ball(0.34, mat="plate", squash=(1.15, 0.9, 0.95), sub=2)
    m.box((0.2, 0.56, 0.16), (0.27, 0, 0.02), mat="g_team", bevel=0.05)
    m.box((0.6, 0.12, 0.12), (-0.1, 0, 0.32), mat="team", bevel=0.03)
    m.at()
    for s, off in ((1, 0.5), (-1, 0.0)):
        A = J(SWING, (0.08, s * 0.56, 2.72), 0.8, off)
        m.joint(A)
        m.ball(0.2, (0.08, s * 0.56, 2.72), mat="team", sub=2)
        m.limb([((0.08, s * 0.58, 2.68), 0.1), ((-0.12, s * 0.64, 2.2), 0.08)], "dark", n=7)
        m.limb([((-0.12, s * 0.64, 2.2), 0.09), ((0.42, s * 0.6, 2.1), 0.07)], "dark", n=7)
        m.box((0.42, 0.2, 0.2), (0.16, s * 0.62, 2.16), (0, 10, 0), "plate", 0.05)
    m.marks["top"] = (0, 0, 3.7)
    return m


def knight():
    """Heavy powered armour with a tower shield and an energy blade."""
    m = Model("knight")
    for s, off in ((1, 0.0), (-1, 0.5)):
        leg(m, s, (0, 0.5, 1.75), (0.1, 0.5, 0.95), (-0.05, 0.52, 0.0), 0.2, "plate", off, 0.5, 0.8, 1.05, 0.75)
    T = J(NOD, (0, 0, 1.8), 0.05)
    m.joint(T)
    m.box((0.7, 0.95, 0.42), (0, 0, 1.82), mat="hull", bevel=0.1)
    m.box((0.2, 0.34, 0.55), (0.36, 0, 1.6), mat="team", bevel=0.05)
    m.prism([(-0.6, -0.55), (0.42, -0.55), (0.75, 0.05), (0.5, 0.62), (-0.45, 0.68), (-0.75, 0.1)], 1.5, (0.05, 0, 2.58), mat="plate", bevel=0.11, inset=0.14)
    m.prism([(-0.2, -0.3), (0.2, -0.3), (0.26, 0.3), (-0.2, 0.3)], 0.62, (0.56, 0, 2.6), mat="team", bevel=0.06)
    m.cyl(0.13, 0.1, (0.82, 0, 2.62), mat="g_team", axis="x", n=12, bevel=0)
    m.box((0.45, 1.0, 0.9), (-0.78, 0, 2.6), mat="hull", bevel=0.11)
    for s in (-1, 1):
        m.cyl(0.14, 0.45, (-0.95, s * 0.3, 3.15), (0, 14, 0), "dark", n=10)
        m.cyl(0.1, 0.06, (-1.0, s * 0.3, 3.38), (0, 14, 0), "g_hot", n=10, bevel=0)
        # Pauldrons.
        m.at((0.02, s * 1.0, 3.02), (s * -16, 0, 0))
        m.ball(0.52, mat="team", squash=(1.05, 0.92, 0.85), sub=2, cut=-0.2)
        m.box((0.9, 0.14, 0.1), (0, s * 0.3, 0.3), (s * -30, 0, 0), "gold", 0.03)
        m.at()
    # Helmet: crest and a glowing slit.
    m.at((0.22, 0, 3.52))
    m.prism([(-0.36, -0.3), (0.3, -0.34), (0.44, 0.0), (0.24, 0.36), (-0.24, 0.38), (-0.42, 0.1)], 0.64, mat="steel", bevel=0.08, inset=0.18)
    m.box((0.1, 0.46, 0.09), (0.38, 0, 0.06), mat="g_team", bevel=0)
    m.prism([(-0.6, 0.0), (0.2, 0.3), (0.1, 0.62), (-0.5, 0.5)], 0.1, mat="team", bevel=0.03)
    m.at()
    # Sword arm.
    m.joint(J(SWING, (0, -1.02, 2.95), 0.35, 0.0))
    m.limb([((0, -1.05, 2.9), 0.17), ((-0.05, -1.15, 2.25), 0.15), ((0.45, -1.15, 2.0), 0.14)], "dark", n=8)
    m.box((0.6, 0.36, 0.36), (0.25, -1.15, 2.08), (0, 24, 0), "plate", 0.08)
    m.at((0.6, -1.15, 1.95), (0, -58, 0))
    m.box((0.3, 0.42, 0.12), (0.12, 0, 0), mat="gold", bevel=0.03)
    m.prism([(0.2, -0.13), (2.0, -0.1), (2.4, 0.1), (2.0, 0.13), (0.2, 0.13)], 0.08, mat="g_team", bevel=0.02)
    m.at()
    # Shield arm.
    m.joint(J(SWING, (0, 1.02, 2.95), 0.12, 0.5))
    m.limb([((0, 1.05, 2.9), 0.17), ((0.1, 1.2, 2.2), 0.15), ((0.6, 1.1, 2.15), 0.14)], "dark", n=8)
    m.at((0.78, 1.0, 1.95), (0, 0, 0))
    m.prism([(-0.62, 1.0), (0.62, 1.0), (0.72, 0.4), (0.55, -0.7), (0, -1.25), (-0.55, -0.7), (-0.72, 0.4)], 0.18, rot=(0, 0, 90), mat="team", bevel=0.06)
    m.prism([(-0.4, 0.75), (0.4, 0.75), (0.46, 0.35), (0.34, -0.5), (0, -0.85), (-0.34, -0.5), (-0.46, 0.35)], 0.1, (0.1, 0, 0), (0, 0, 90), "plate", 0.04)
    m.box((0.06, 0.1, 1.1), (0.17, 0, 0.02), mat="g_team", bevel=0)
    m.at()
    m.marks["top"] = (0, 0, 4.3)
    return m


def medic():
    """Support android with a healing emitter on its back."""
    m = Model("medic")
    for s, off in ((1, 0.0), (-1, 0.5)):
        leg(m, s, (0, 0.38, 1.6), (0.12, 0.38, 0.88), (-0.05, 0.38, 0.0), 0.15, "white", off, 0.6, 1.1, 1.0, 0.55)
    T = J(NOD, (0, 0, 1.7), 0.06)
    m.joint(T)
    m.box((0.5, 0.72, 0.34), (0, 0, 1.68), mat="dark", bevel=0.09)
    m.prism([(-0.42, -0.5), (0.3, -0.5), (0.54, 0.05), (0.36, 0.5), (-0.34, 0.54), (-0.52, 0.1)], 1.0, (0.05, 0, 2.28), mat="white", bevel=0.12, inset=0.14)
    m.box((0.08, 0.5, 0.16), (0.56, 0, 2.34), mat="g_green", bevel=0)
    m.box((0.08, 0.16, 0.5), (0.56, 0, 2.34), mat="g_green", bevel=0)
    m.ball(0.36, (0.2, 0, 3.05), mat="white", squash=(1.05, 0.95, 0.95))
    m.box((0.2, 0.54, 0.2), (0.44, 0, 3.05), mat="g_team", bevel=0.05)
    m.box((0.5, 0.86, 0.95), (-0.66, 0, 2.3), mat="team", bevel=0.12)
    for s in (-1, 1):
        m.cyl(0.19, 0.95, (-0.82, s * 0.36, 2.35), mat="white", n=12, bevel=0.07)
        m.cyl(0.2, 0.3, (-0.82, s * 0.36, 2.35), mat="g_green", n=12, bevel=0)
    m.cyl(0.07, 0.9, (-0.75, 0, 3.2), mat="steel", n=8, bevel=0)
    m.joint(T, J(ROTOR, (-0.75, 0, 0), 1.6))
    m.torus(0.46, 0.06, (-0.75, 0, 3.72), mat="g_green", n=24, m=6)
    m.box((0.86, 0.08, 0.08), (-0.75, 0, 3.72), mat="white", bevel=0)
    m.ball(0.17, (-0.75, 0, 3.75), mat="g_green", sub=2)
    for s, off in ((1, 0.5), (-1, 0.0)):
        m.joint(J(SWING, (0.05, s * 0.66, 2.62), 0.45, off))
        m.ball(0.24, (0.05, s * 0.66, 2.62), mat="team", sub=2)
        m.limb([((0.05, s * 0.68, 2.58), 0.11), ((-0.05, s * 0.76, 2.1), 0.1), ((0.45, s * 0.7, 1.95), 0.08)], "dark", n=7)
        m.box((0.45, 0.25, 0.25), (0.25, s * 0.73, 2.0), (0, 16, 0), "white", 0.06)
    m.marks["top"] = (0, 0, 4.1)
    return m


def swarm():
    """Attack drone: a wedge body between two ducted fans."""
    m = Model("swarm")
    H = 2.5
    m.joint(J(BOB, (0, 0, 0), 0.16))
    m.prism([(-0.85, -0.05), (0.2, -0.22), (1.15, -0.05), (0.4, 0.24), (-0.7, 0.26)], 0.62, (0, 0, H), mat="team", bevel=0.07, inset=0.4)
    m.box((0.5, 0.3, 0.1), (-0.2, 0, H + 0.24), mat="hull", bevel=0.03)
    m.ball(0.17, (0.72, 0, H - 0.06), mat="g_team", sub=2)
    m.box((0.5, 0.16, 0.14), (0.55, 0, H - 0.27), mat="dark", bevel=0.04)
    m.prism([(-1.0, 0), (-0.5, 0), (-0.75, 0.6), (-1.1, 0.6)], 0.07, (0, 0, H + 0.18), mat="plate", bevel=0.02)
    for s in (-1, 1):
        c = (-0.1, s * 1.02, H)
        m.joint(J(BOB, (0, 0, 0), 0.16))
        m.box((0.4, 0.5, 0.1), (-0.05, s * 0.45, H), mat="hull", bevel=0.03)
        m.lathe([(0.56, -0.16), (0.66, -0.12), (0.67, 0.12), (0.57, 0.16), (0.54, 0.0), (0.56, -0.16)], c, mat="plate", n=22, angle=50)
        m.torus(0.665, 0.03, (c[0], c[1], H), mat="g_team", n=22, m=5)
        m.joint(J(BOB, (0, 0, 0), 0.16), J(ROTOR, (c[0], c[1], 0), 14.0 * s))
        m.cyl(0.12, 0.16, c, mat="steel", n=8)
        for k in range(3):
            m.at(c, (0, 0, k * 120))
            m.box((0.5, 0.13, 0.02), (0.29, 0, 0.02), (18, 0, 0), "dark", 0)
            m.at()
    m.marks["top"] = (0, 0, 3.1)
    return m


def brute():
    """Siege tank."""
    m = Model("brute")
    for s in (-1, 1):
        y = s * 1.12
        m.joint()
        m.prism([(-1.7, 0.45), (-1.35, 0.06), (1.3, 0.06), (1.8, 0.55), (1.45, 0.98), (-1.45, 0.98)], 0.62, (0, y, 0), mat="rubber", bevel=0.1)
        # Track links that run with the ground.
        for i in range(17):
            m.joint(J(TREAD, (0, 0, 0), 0.19, 0))
            m.box((0.1, 0.68, 0.07), (-1.44 + i * 0.18, y, 0.985), mat="hull", bevel=0)
        for i in range(5):
            x = -1.15 + i * 0.58
            m.joint(J(WHEEL, (x, y, 0.42), 1.0))
            m.cyl(0.3, 0.12, (x, y + s * 0.3, 0.42), mat="hull", axis="y", n=10, bevel=0.04)
            m.box((0.42, 0.05, 0.09), (x, y + s * 0.38, 0.42), mat="steel", bevel=0)
        m.joint()
        m.prism([(-1.65, 0), (1.5, 0), (1.75, 0.12), (1.4, 0.3), (-1.55, 0.3)], 0.76, (0, y, 0.98), mat="team", bevel=0.06)
        m.box((0.12, 0.3, 0.12), (1.66, y, 1.16), mat="g_white", bevel=0)
    m.joint()
    m.prism([(-1.55, 0.35), (1.3, 0.35), (1.85, 0.85), (1.1, 1.25), (-1.4, 1.3), (-1.75, 0.9)], 1.7, mat="olive", bevel=0.09)
    m.box((0.3, 1.2, 0.3), (-1.65, 0, 1.0), mat="hull", bevel=0.05)
    for s in (-1, 1):
        m.cyl(0.1, 0.3, (-1.85, s * 0.42, 1.12), mat="g_hot", axis="x", n=10, bevel=0)
    T = J(BOB, (0, 0, 0), 0.03)
    m.joint(T)
    m.cyl(0.85, 0.16, (-0.1, 0, 1.36), mat="dark", n=20)
    m.prism([(-1.15, 0), (0.7, 0), (0.95, 0.28), (0.4, 0.72), (-0.85, 0.76), (-1.3, 0.35)], 1.5, (-0.1, 0, 1.42), mat="olive", bevel=0.1, inset=0.2)
    m.prism([(-0.55, 0), (0.25, 0), (0.12, 0.12), (-0.5, 0.12)], 0.9, (-0.15, 0, 2.12), mat="team", bevel=0.03)
    m.cyl(0.24, 0.5, (0.85, 0, 1.76), mat="hull", axis="x", n=14)
    m.cyl(0.14, 1.7, (1.8, 0, 1.78), mat="steel", axis="x", n=12, bevel=0.0)
    m.cyl(0.21, 0.4, (2.55, 0, 1.78), mat="dark", axis="x", n=12, bevel=0.04)
    m.cyl(0.28, 0.16, (-0.45, 0.35, 2.28), mat="hull", n=14)
    m.box((0.12, 0.4, 0.1), (0.62, -0.34, 2.06), (0, 30, 0), "g_team", 0)
    m.limb([((-1.0, -0.45, 2.1), 0.03), ((-1.35, -0.5, 3.1), 0.012)], "steel", n=5)
    m.marks["top"] = (0, 0, 2.7)
    return m


# --- Wild creatures ------------------------------------------------------------

def slime():
    """A glistening acid blob with nuclei glowing under its skin."""
    m = Model("slime")
    m.joint(J(SQUASH, (0, 0, 0), 0.16))
    m.ball(1.15, (0, 0, 0.72), mat="slime", sub=3, squash=(1.12, 1.0, 0.86), rough=0.16, freq=1.3, seed=3, cut=-0.72)
    m.ball(1.45, (-0.1, 0, 0.1), mat="slime", sub=3, squash=(1.05, 1.0, 0.24), rough=0.35, freq=2.2, seed=5, cut=-0.08)
    import random
    r = random.Random(4)
    for i in range(16):
        a, e = r.uniform(0, math.tau), r.uniform(0.1, 1.2)
        d = 1.08
        m.ball(r.uniform(0.1, 0.27), (d * 1.1 * math.cos(a) * math.cos(e), d * math.sin(a) * math.cos(e), 0.72 + d * 0.84 * math.sin(e)), mat="slime2", sub=1)
    for y, z, s in ((0.36, 1.15, 0.2), (-0.38, 1.1, 0.2), (0.0, 1.42, 0.14)):
        m.ball(s, (1.0 - abs(z - 1) * 0.3, y, z), mat="g_acid", sub=2)
        m.box((0.05, 0.05, s * 1.5), (1.0 - abs(z - 1) * 0.3 + s * 0.96, y, z), mat="dark", bevel=0)
    m.marks["top"] = (0, 0, 2.1)
    return m


def wolf():
    """Lean pack hunter with bone plates and a glowing spine."""
    m = Model("wolf")
    B = J(NOD, (0, 0, 1.3), 0.09)
    m.joint(B)
    m.limb([((-1.1, 0, 1.35), 0.32), ((-0.4, 0, 1.38), 0.36), ((0.45, 0, 1.45), 0.56), ((1.0, 0, 1.6), 0.44)], "fur", n=12, rough=0.35, seed=2)
    m.limb([((0.9, 0, 1.65), 0.4), ((1.35, 0, 1.95), 0.3)], "fur2", n=10, rough=0.4, seed=4)
    m.limb([((1.3, 0, 2.02), 0.32), ((1.7, 0, 1.98), 0.25), ((2.15, 0, 1.82), 0.13)], "fur", n=10, rough=0.1)
    m.limb([((1.55, 0, 1.76), 0.14), ((2.0, 0, 1.6), 0.08)], "hide", n=8)
    for s in (-1, 1):
        m.spike((1.25, s * 0.18, 2.2), (1.05, s * 0.32, 2.72), 0.12, "fur2")
        m.ball(0.075, (1.66, s * 0.2, 2.1), mat="g_violet", sub=1)
        m.spike((2.05, s * 0.07, 1.75), (2.08, s * 0.08, 1.55), 0.04, "bone")
    for i in range(6):
        x = -0.95 + i * 0.36
        z = 1.62 + 0.3 * math.sin((i + 1) / 6 * 2.2)
        m.spike((x, 0, z), (x - 0.28, 0, z + 0.46), 0.11, "bone")
        m.ball(0.07, (x + 0.16, 0, z + 0.08), mat="g_violet", sub=1)
    m.joint(B, J(SWAY, (-1.2, 0, 1.4), 0.35))
    m.limb([((-1.2, 0, 1.42), 0.17), ((-1.8, 0, 1.55), 0.2), ((-2.4, 0, 1.8), 0.05)], "fur2", n=8, rough=0.4)
    for s in (-1, 1):
        for x, off, up in ((0.62, 0.0 if s > 0 else 0.12, 1.4), (-0.95, 0.5 if s > 0 else 0.62, 1.35)):
            hip = (x, s * 0.34, up)
            A = J(SWING, hip, 0.85, off)
            m.joint(A)
            m.limb([(hip, 0.3), ((x - 0.05, s * 0.4, 0.75), 0.15)], "fur", n=9, rough=0.25)
            m.joint(A, J(KNEE, (x - 0.05, s * 0.4, 0.75), 1.0, off))
            m.limb([((x - 0.05, s * 0.4, 0.75), 0.14), ((x + 0.02, s * 0.4, 0.2), 0.08), ((x + 0.18, s * 0.4, 0.08), 0.1)], "fur2", n=8)
    m.marks["top"] = (0, 0, 2.9)
    return m


def beetle():
    """Armoured burrower: split shell, mandibles, glowing seams."""
    m = Model("beetle")
    m.joint(J(NOD, (0, 0, 1), 0.04))
    m.ball(1.0, (-0.35, 0, 0.75), mat="hide", squash=(1.35, 1.0, 0.55), sub=2)
    for s in (-1, 1):
        m.at((-0.4, s * 0.06, 0.8), (s * 6, 0, s * 3))
        m.ball(1.08, mat="chitin", squash=(1.42, 1.0, 0.92), sub=3, cut=-0.05, rough=0.05, freq=3)
        m.at()
    m.box((2.5, 0.09, 0.09), (-0.45, 0, 1.74), (0, 4, 0), "g_violet", 0)
    for i in range(4):
        x = -1.25 + i * 0.52
        for s in (-1, 1):
            m.spike((x, s * 0.55, 1.5 - abs(x + 0.4) * 0.22), (x - 0.22, s * 0.85, 1.98 - abs(x + 0.4) * 0.2), 0.12, "bone")
    m.ball(0.72, (0.92, 0, 0.78), mat="chitin", squash=(0.75, 1.05, 0.75), sub=2)
    m.ball(0.42, (1.42, 0, 0.62), mat="chitin", squash=(1, 1.1, 0.8), sub=2)
    m.spike((1.45, 0, 0.85), (2.1, 0, 1.65), 0.18, "chitin_e")
    for s in (-1, 1):
        m.ball(0.1, (1.68, s * 0.27, 0.78), mat="g_acid", sub=1)
        m.limb([((1.65, s * 0.2, 0.5), 0.1), ((2.1, s * 0.42, 0.45), 0.09), ((2.4, s * 0.1, 0.42), 0.02)], "bone", n=7)
        for i, x in enumerate((0.75, -0.2, -1.1)):
            off = (0.5 if i % 2 else 0.0) + (0.0 if s > 0 else 0.5)
            hx = x
            m.joint(J(SWING, (hx, s * 0.8, 0.7), 0.35, off), J(FLAP, (hx, s * 0.8, 0.7), 0.16 * s, off))
            m.limb([((hx, s * 0.75, 0.65), 0.14), ((hx + (1 - i) * 0.25, s * 1.4, 0.95), 0.11), ((hx + (1 - i) * 0.5, s * 1.75, 0.05), 0.04)], "chitin_e", n=7)
        m.joint(J(NOD, (0, 0, 1), 0.04))
    m.marks["top"] = (0, 0, 2.3)
    return m


def bat():
    """A leathery flier; two wing segments a side beat in turn."""
    m = Model("bat")
    H = 2.7
    O = J(BOB, (0, 0, 0), 0.22)
    m.joint(O)
    m.limb([((-0.55, 0, H - 0.05), 0.16), ((-0.1, 0, H), 0.32), ((0.4, 0, H + 0.08), 0.27)], "fur", n=10, rough=0.4)
    m.ball(0.27, (0.62, 0, H + 0.16), mat="fur2", sub=2)
    for s in (-1, 1):
        m.spike((0.55, s * 0.14, H + 0.32), (0.45, s * 0.3, H + 0.78), 0.1, "membrane")
        m.ball(0.065, (0.83, s * 0.12, H + 0.22), mat="g_red", sub=1)
        W = J(FLAP, (0, s * 0.22, H + 0.06), 0.75 * s, 0.0)
        W2 = J(FLAP, (0, s * 1.15, H + 0.1), 0.6 * s, 0.18)
        m.joint(W)
        def sheet(pts, mat):
            bm = bmesh.new()
            vs = [bm.verts.new(p) for p in pts]
            bm.faces.new(vs)
            ws = [bm.verts.new((p[0], p[1], p[2] - 0.03)) for p in pts]
            bm.faces.new(list(reversed(ws)))
            m.emit(bm, mat, angle=180, long_edge=0.8)
        y1, y2 = s * 0.2, s * 1.15
        a = [(0.42, y1, H + 0.1), (0.55, y2, H + 0.12), (-0.62, y2, H + 0.06), (-0.55, s * 0.6, H + 0.04), (-0.7, y1, H)]
        sheet(a if s > 0 else a[::-1], "membrane")
        m.limb([((0.3, y1, H + 0.1), 0.07), ((0.55, y2, H + 0.13), 0.05)], "fur", n=6)
        m.joint(W, W2)
        b = [(0.55, y2, H + 0.12), (0.2, s * 2.15, H + 0.1), (-0.35, s * 1.95, H + 0.08), (-0.62, y2, H + 0.06)]
        sheet(b if s > 0 else b[::-1], "membrane")
        m.limb([((0.55, y2, H + 0.13), 0.05), ((0.2, s * 2.15, H + 0.11), 0.02)], "fur", n=6)
        m.limb([((0.55, y2, H + 0.12), 0.035), ((-0.35, s * 1.9, H + 0.09), 0.015)], "fur", n=5)
        m.joint(O)
    m.marks["top"] = (0, 0, 3.4)
    return m


def giant(name, skin, k, boss):
    """Ogre and Troll Chief: hulking bipeds, the boss with armour and a crown of horns."""
    m = Model(name)
    def P(x, y, z):
        return (x * k, y * k, z * k)
    m.joint()
    for s, off in ((1, 0.0), (-1, 0.5)):
        hip, knee = P(0, s * 0.5, 1.5), P(0.1, s * 0.58, 0.8)
        A = J(SWING, hip, 0.45, off)
        m.joint(A)
        m.limb([(hip, 0.46 * k), (knee, 0.31 * k)], skin, n=10, rough=0.25, seed=s)
        m.joint(A, J(KNEE, knee, 0.6, off))
        m.limb([(knee, 0.31 * k), (P(0, s * 0.6, 0.22), 0.27 * k)], skin, n=10, rough=0.25, seed=s + 5)
        m.limb([(P(-0.12, s * 0.6, 0.16), 0.24 * k), (P(0.4, s * 0.64, 0.12), 0.2 * k)], "hide", n=9)
        for t in (-0.14, 0.02, 0.18):
            m.spike(P(0.5, s * 0.64 + t, 0.12), P(0.72, s * 0.64 + t, 0.04), 0.07 * k, "bone")
    T = J(SWAY, P(0, 0, 1.4), 0.07)
    m.joint(T)
    m.limb([(P(-0.05, 0, 1.45), 0.62 * k), (P(0.08, 0, 2.05), 0.8 * k), (P(0.05, 0, 2.75), 0.85 * k), (P(0.2, 0, 3.1), 0.55 * k)], skin, n=16, rough=0.22, seed=7)
    m.ball(0.62 * k, P(0.32, 0, 1.95), mat="skin2" if not boss else "hide", squash=(0.8, 1.05, 0.95), sub=2)
    # Loincloth, belt and chest harness.
    m.torus(0.74 * k, 0.12 * k, P(0, 0, 1.45), mat="hide", n=20, m=6)
    m.prism([(-0.3, 0), (0.3, 0), (0.22, -0.75), (-0.1, -0.85)], 0.08 * k, P(0.72, 0, 1.45), (0, 0, 90), "flesh", 0.02)
    m.ball(0.17 * k, P(0.82, 0, 1.47), mat="bone", sub=1)
    # Head, sunk between the shoulders.
    m.limb([(P(0.45, 0, 3.22), 0.36 * k), (P(0.78, 0, 3.25), 0.36 * k)], skin, n=12, rough=0.15, seed=11)
    m.limb([(P(0.72, 0.2, 2.98), 0.16 * k), (P(0.98, 0, 2.95), 0.17 * k), (P(0.72, -0.2, 2.98), 0.16 * k)], skin, n=8)
    m.box((0.2 * k, 0.6 * k, 0.12 * k), P(1.05, 0, 3.42), (0, 20, 0), skin, 0.05)
    for s in (-1, 1):
        m.ball(0.075 * k, P(1.1, s * 0.16, 3.31), mat="g_amber" if not boss else "g_violet", sub=1)
        m.spike(P(1.03, s * 0.2, 3.0), P(1.14, s * 0.25, 3.32), 0.07 * k, "bone")
        if boss:
            m.limb([(P(0.6, s * 0.3, 3.5), 0.14 * k), (P(0.55, s * 0.75, 3.85), 0.1 * k), (P(0.85, s * 0.8, 4.35), 0.02 * k)], "bone", n=8)
        # Shoulders.
        if boss:
            m.at(P(0.0, s * 1.0, 3.05), (s * -20, 0, 0))
            m.ball(0.6 * k, mat="hull", squash=(1.05, 0.95, 0.75), sub=2, cut=-0.15)
            for a in (-0.3, 0.05, 0.4):
                m.spike((a * k, s * 0.2 * k, 0.35 * k), (a * k * 1.4, s * 0.5 * k, 0.85 * k), 0.12 * k, "bone")
            m.at()
    for i in range(4):
        m.spike(P(-0.6 - 0.12 * math.sin(i), 0, 1.9 + i * 0.36), P(-1.1, 0, 2.15 + i * 0.4), 0.14 * k, "bone")
        if boss:
            m.ball(0.09 * k, P(-0.72, 0.2, 2.0 + i * 0.33), mat="g_violet", sub=1)
            m.ball(0.09 * k, P(-0.72, -0.2, 2.0 + i * 0.33), mat="g_violet", sub=1)
    # Arms.
    for s, off in ((1, 0.5), (-1, 0.0)):
        sh, el, ha = P(0.05, s * 1.0, 2.85), P(0.0, s * 1.38, 1.95), P(0.45, s * 1.32, 1.25)
        m.joint(J(SWING, sh, 0.32, off))
        m.limb([(sh, 0.44 * k), (P(0.0, s * 1.25, 2.4), 0.35 * k), (el, 0.28 * k)], skin, n=10, rough=0.3, seed=s + 20)
        m.limb([(el, 0.29 * k), (P(0.2, s * 1.38, 1.62), 0.32 * k), (ha, 0.23 * k)], skin, n=10, rough=0.25, seed=s + 30)
        m.ball(0.3 * k, ha, mat=skin, sub=2, rough=0.2, freq=2)
        m.torus(0.33 * k, 0.07 * k, P(0.25, s * 1.37, 1.55), (0, 35, 0), "copper" if not boss else "hull", n=14, m=6)
        if s < 0:
            # A club: a tree trunk, or the chief's spiked maul.
            a, b = Vector(P(0.2, s * 1.32, 1.1)), Vector(P(1.75, s * 1.4, 2.35))
            m.limb([(a, 0.1 * k), (a.lerp(b, 0.55), 0.14 * k), (b, (0.3 if not boss else 0.18) * k)], "bark", n=9, rough=0.3)
            if boss:
                m.ball(0.48 * k, b, mat="stone2", sub=2, rough=0.3, freq=2, flat=True)
                for d in ((1, 0, 0.6), (0.2, 0.9, 0.5), (0.2, -0.9, 0.5), (0.3, 0, 1.2), (-0.6, 0, 0.9)):
                    q = Vector(d).normalized()
                    m.spike(b + q * 0.35 * k, b + q * 0.85 * k, 0.12 * k, "bone")
            else:
                for t, q in ((0.8, (0.5, 0.5, 0.7)), (0.95, (0.3, -0.7, 0.6)), (0.9, (-0.5, 0.1, 0.8))):
                    c = a.lerp(b, t)
                    m.spike(c + Vector(q) * 0.15 * k, c + Vector(q) * 0.6 * k, 0.08 * k, "bone")
    m.marks["top"] = P(0, 0, 4.0 if not boss else 4.6)
    return m


def ogre():
    return giant("ogre", "skin", 1.18, False)


def troll():
    return giant("troll", "troll", 1.34, True)


ALL = [runner, swarm, knight, medic, brute, slime, wolf, beetle, bat, ogre, troll]
