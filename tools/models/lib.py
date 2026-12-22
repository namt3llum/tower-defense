"""Small modelling kit on top of Blender's bmesh, for the game's 3D models.

Everything is modelled facing +X, with +Z up and +Y to the left, one unit
being 10 game pixels. Each piece carries a material and up to two joints:
B (inner, applied first) and A (outer). The joints are played back in the
vertex shader (assets/shaders/unit.gdshader), so a crowd of animated units
is one draw call per type and needs no skeletons.
"""
import json
import math
import random
import struct

import bmesh
from mathutils import Euler, Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

# Joint kinds, kept in step with unit.gdshader.
NONE, SWING, KNEE, FLAP, ROTOR, YAW, RECOIL, SPIN, BOB, SQUASH, NOD, WHEEL, SWAY, TREAD, PITCH = range(15)

# name: (sRGB color, roughness, metal, glow, team paint 0..1)
MATS = {
    "hull":    ("748090", 0.42, 0.25, 0, 0),
    "hull_e":  ("a9b4c0", 0.32, 0.55, 0, 0),
    "dark":    ("3b434d", 0.55, 0.30, 0, 0),
    "dark_e":  ("66707b", 0.42, 0.45, 0, 0),
    "steel":   ("a3adb8", 0.30, 0.55, 0, 0),
    "steel_e": ("d5dce2", 0.25, 0.55, 0, 0),
    "plate":   ("c9cbc6", 0.50, 0.15, 0, 0),
    "plate_e": ("f0f0ea", 0.42, 0.25, 0, 0),
    "sand":    ("a3947a", 0.60, 0.15, 0, 0),
    "sand_e":  ("cfc2a6", 0.50, 0.30, 0, 0),
    "olive":   ("5c6350", 0.60, 0.20, 0, 0),
    "olive_e": ("949b80", 0.45, 0.45, 0, 0),
    "copper":  ("c47a3c", 0.32, 0.6, 0, 0),
    "copper_e":("f0b880", 0.28, 0.6, 0, 0),
    "gold":    ("dba63c", 0.30, 0.6, 0, 0),
    "gold_e":  ("ffe09a", 0.28, 0.6, 0, 0),
    "rubber":  ("25282d", 0.85, 0.00, 0, 0),
    "rubber_e":("2e3237", 0.80, 0.00, 0, 0),
    "concrete":("7d8084", 0.88, 0.00, 0, 0),
    "concrete_e":("a9acae", 0.82, 0.00, 0, 0),
    "white":   ("e9eef0", 0.35, 0.05, 0, 0),
    "white_e": ("ffffff", 0.30, 0.05, 0, 0),
    "team":    ("ffffff", 0.42, 0.25, 0, 1.0),
    "team_e":  ("ffffff", 0.32, 0.35, 0, 0.7),
    "g_team":  ("ffffff", 0.40, 0.00, 1.35, 1.0),
    "g_amber": ("ffb347", 0.40, 0.00, 1.35, 0),
    "g_hot":   ("ff6a26", 0.40, 0.00, 1.35, 0),
    "g_ice":   ("6fe3ff", 0.40, 0.00, 1.35, 0),
    "g_violet":("b06bff", 0.40, 0.00, 1.35, 0),
    "g_green": ("5dff9a", 0.40, 0.00, 1.35, 0),
    "g_acid":  ("b6ff3c", 0.40, 0.00, 1.35, 0),
    "g_red":   ("ff3b2e", 0.40, 0.00, 1.35, 0),
    "g_white": ("fff1d8", 0.40, 0.00, 1.35, 0),
    "ice":     ("bfeaf7", 0.10, 0.10, 0.35, 0),
    "ice_e":   ("ffffff", 0.10, 0.10, 0.5, 0),
    # Creatures.
    "chitin":  ("4a3858", 0.30, 0.15, 0, 0),
    "chitin_e":("8a72a4", 0.25, 0.30, 0, 0),
    "hide":    ("5c5a62", 0.75, 0.00, 0, 0),
    "fur":     ("6c6580", 0.85, 0.00, 0, 0),
    "fur2":    ("7f7690", 0.85, 0.00, 0, 0),
    "skin":    ("86966a", 0.68, 0.00, 0, 0),
    "skin2":   ("96a06e", 0.68, 0.00, 0, 0),
    "troll":   ("66748a", 0.72, 0.00, 0, 0),
    "bone":    ("d8ccb0", 0.55, 0.00, 0, 0),
    "bone_e":  ("f4ecd8", 0.50, 0.00, 0, 0),
    "flesh":   ("7a2f4a", 0.40, 0.00, 0, 0),
    "membrane":("7d3a68", 0.50, 0.00, 0.12, 0),
    "slime":   ("7c9c38", 0.10, 0.00, 0.06, 0),
    "slime2":  ("96b84a", 0.08, 0.00, 0.12, 0),
    # Nature.
    "bark":    ("7a604a", 0.90, 0.00, 0, 0),
    "bark2":   ("8a8378", 0.90, 0.00, 0, 0),
    "char":    ("35302e", 0.85, 0.00, 0, 0),
    "stone":   ("b0aea4", 0.88, 0.00, 0, 0),
    "stone2":  ("9896a0", 0.90, 0.00, 0, 0),
    "redrock": ("b07a50", 0.92, 0.00, 0, 0),
    "basalt":  ("8c827c", 0.80, 0.00, 0, 0),
    "snow":    ("eef4fa", 0.60, 0.00, 0, 0),
    "leaf":    ("4f7a2c", 0.70, 0.00, 0, 0),
    "cactus":  ("5d7a45", 0.70, 0.00, 0, 0),
    "lava":    ("ff5a14", 0.60, 0.00, 1.5, 0),
    "crystal": ("7fd6ff", 0.10, 0.10, 0.5, 0),
}


def srgb(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def V(*a):
    return Vector(a)


class J:
    """A joint: kind, pivot, amplitude (radians or units), phase offset (turns)."""
    def __init__(self, kind=NONE, pivot=(0, 0, 0), amp=0.0, off=0.0):
        self.kind, self.pivot, self.amp, self.off = kind, tuple(pivot), amp, off

    def key(self):
        return (self.kind, self.pivot, self.amp, self.off)


REST = J()


class Model:
    def __init__(self, name):
        self.name = name
        self.tris = []      # (positions, normals, material name, tint, jointA, jointB)
        self.ja = REST
        self.jb = REST
        self.xf = Matrix.Identity(4)
        self.marks = {}     # Named points (muzzles) for the game.

    # -- state ---------------------------------------------------------------
    def joint(self, a=REST, b=REST):
        self.ja, self.jb = a, b
        return self

    def at(self, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
        s = (scale,) * 3 if isinstance(scale, (int, float)) else scale
        self.xf = Matrix.LocRotScale(Vector(loc), Euler([math.radians(r) for r in rot]), Vector(s))
        return self

    # -- emit ----------------------------------------------------------------
    def emit(self, bm, mat, edge=None, angle=40.0, long_edge=1.2, tint=None, loc=(0, 0, 0), rot=(0, 0, 0),
             scale=(1, 1, 1)):
        m = self.xf @ Matrix.LocRotScale(Vector(loc), Euler([math.radians(r) for r in rot]), Vector(scale))
        bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for _ in range(3):
            es = [e for e in bm.edges if e.calc_length() > long_edge]
            if not es:
                break
            bmesh.ops.subdivide_edges(bm, edges=es, cuts=1)
            bmesh.ops.triangulate(bm, faces=bm.faces)
        if m.determinant() < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.normal_update()
        lim = math.cos(math.radians(angle))
        areas = {f: f.calc_area() for f in bm.faces}
        for f in bm.faces:
            if areas[f] < 1e-7:
                continue
            ps, ns = [], []
            for v in f.verts:
                n = Vector()
                for g in v.link_faces:
                    if g.normal.dot(f.normal) >= lim:
                        n += g.normal * areas[g]
                ps.append(v.co.copy())
                ns.append(n.normalized() if n.length > 1e-9 else f.normal.copy())
            mt = mat if f.material_index == 0 or edge is None else edge
            t = tint(sum(ps, Vector()) / 3.0, f.normal) if tint else (1, 1, 1)
            self.tris.append((ps, ns, mt, t, self.ja, self.jb))
        bm.free()
        return self

    def _bevel(self, bm, bevel, seg, sharp=30.0):
        if bevel <= 0:
            return
        es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(sharp)]
        bmesh.ops.bevel(bm, geom=es, offset=bevel, offset_type='OFFSET', segments=seg, profile=0.5,
                        affect='EDGES', clamp_overlap=True, material=1)

    # -- shapes --------------------------------------------------------------
    def box(self, size, loc=(0, 0, 0), rot=(0, 0, 0), mat="hull", bevel=0.06, seg=1, taper=None, **k):
        """A bevelled box. taper=(tx, ty): scale of the top face."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            if taper and v.co.z > 0:
                v.co.x *= taper[0]
                v.co.y *= taper[1]
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        self._bevel(bm, bevel, seg)
        return self.emit(bm, mat, mat + "_e" if mat + "_e" in MATS else None, loc=loc, rot=rot, **k)

    def cyl(self, r, h, loc=(0, 0, 0), rot=(0, 0, 0), mat="hull", r2=None, n=16, bevel=0.05, seg=1, axis="z", **k):
        """A cylinder or cone centred on loc, along an axis."""
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
        self._bevel(bm, bevel, seg, 50.0)
        if axis == "x":
            bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi / 2, 3, 'Y'))
        elif axis == "y":
            bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(-math.pi / 2, 3, 'X'))
        return self.emit(bm, mat, mat + "_e" if mat + "_e" in MATS else None, loc=loc, rot=rot, **k)

    def lathe(self, prof, loc=(0, 0, 0), rot=(0, 0, 0), mat="hull", n=24, axis="z", **k):
        """Spins a (radius, height) profile. Ends close when their radius is 0."""
        bm = bmesh.new()
        rings = []
        for r, z in prof:
            if r < 1e-5:
                rings.append([bm.verts.new((0, 0, z))])
            else:
                rings.append([bm.verts.new((r * math.cos(i * math.tau / n), r * math.sin(i * math.tau / n), z))
                              for i in range(n)])
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                if len(a) == 1 and len(b) == 1:
                    continue
                if len(a) == 1:
                    bm.faces.new((a[0], b[j], b[i]))
                elif len(b) == 1:
                    bm.faces.new((a[i], a[j], b[0]))
                else:
                    bm.faces.new((a[i], a[j], b[j], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if axis == "x":
            bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi / 2, 3, 'Y'))
        return self.emit(bm, mat, loc=loc, rot=rot, **k)

    def torus(self, r, t, loc=(0, 0, 0), rot=(0, 0, 0), mat="steel", n=28, m=8, **k):
        prof = [(r + t * math.cos(a * math.tau / m), t * math.sin(a * math.tau / m)) for a in range(m + 1)]
        bm = bmesh.new()
        rings = [[bm.verts.new((p * math.cos(i * math.tau / n), p * math.sin(i * math.tau / n), z)) for i in range(n)]
                 for p, z in prof[:-1]]
        for q in range(m):
            a, b = rings[q], rings[(q + 1) % m]
            for i in range(n):
                j = (i + 1) % n
                bm.faces.new((a[i], a[j], b[j], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self.emit(bm, mat, loc=loc, rot=rot, angle=80, **k)

    def prism(self, pts, width, loc=(0, 0, 0), rot=(0, 0, 0), mat="hull", bevel=0.06, seg=1, plane="xz", inset=0.0,
              **k):
        """A side profile extruded across the model (plane xz) or upward (plane xy).
        inset pulls the outer faces in, for sloped armor."""
        bm = bmesh.new()
        c = Vector((sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)))
        def ring(s, f):
            out = []
            for p in pts:
                q = c + (Vector(p) - c) * f
                out.append(bm.verts.new((q.x, s, q.y) if plane == "xz" else (q.x, q.y, s)))
            return out
        w = width / 2
        rings = [ring(-w, 1 - inset), ring(0, 1), ring(w, 1 - inset)] if inset else [ring(-w, 1), ring(w, 1)]
        for a, b in zip(rings, rings[1:]):
            for i in range(len(pts)):
                j = (i + 1) % len(pts)
                bm.faces.new((a[i], a[j], b[j], b[i]))
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[-1])))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._bevel(bm, bevel, seg)
        return self.emit(bm, mat, mat + "_e" if mat + "_e" in MATS else None, loc=loc, rot=rot, **k)

    def ball(self, r, loc=(0, 0, 0), rot=(0, 0, 0), mat="hull", sub=2, squash=(1, 1, 1), rough=0.0, freq=1.0,
             seed=0, flat=False, cut=None, **k):
        """An ellipsoid, optionally roughened with noise and cut flat below z=cut."""
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
        for v in bm.verts:
            d = 1.0
            if rough:
                d += rough * noise.fractal(v.co * freq + Vector((seed * 7.3, seed * 3.1, seed)), 1.0, 2.0, 3)
            v.co = Vector((v.co.x * squash[0], v.co.y * squash[1], v.co.z * squash[2])) * r * d
            if cut is not None and v.co.z < cut:
                v.co.z = cut
        return self.emit(bm, mat, loc=loc, rot=rot, angle=20 if flat else 180, **k)

    def limb(self, pts, mat="hide", n=10, rough=0.0, seed=0, **k):
        """A smooth organic tube through (point, radius) pairs, with round ends."""
        P = [(Vector(p), r) for p, r in pts]
        # Catmull-Rom between the points.
        path = []
        for i in range(len(P) - 1):
            p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
            for s in range(4):
                t = s / 4
                def cr(a, b, c, d):
                    return 0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                  + (3 * b - a - 3 * c + d) * t ** 3)
                path.append((cr(p0[0], p1[0], p2[0], p3[0]), max(0.01, cr(p0[1], p1[1], p2[1], p3[1]))))
        path.append(P[-1])
        d0 = (path[1][0] - path[0][0]).normalized()
        d1 = (path[-1][0] - path[-2][0]).normalized()
        caps0 = [(path[0][0] - d0 * path[0][1] * s, path[0][1] * c) for s, c in ((0.95, 0.3), (0.7, 0.72))]
        caps1 = [(path[-1][0] + d1 * path[-1][1] * s, path[-1][1] * c) for s, c in ((0.7, 0.72), (0.95, 0.3))]
        path = caps0 + path + caps1
        bm = bmesh.new()
        rings = []
        up = Vector((0, 0, 1)) if abs(d0.z) < 0.8 else Vector((1, 0, 0))
        for i, (p, r) in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]).normalized()
            x = d.cross(up).normalized()
            up = x.cross(d).normalized()
            ring = []
            for a in range(n):
                w = x * math.cos(a * math.tau / n) + up * math.sin(a * math.tau / n)
                q = p + w * r
                if rough:
                    q += w * r * rough * noise.fractal(q * 1.6 + Vector((seed, 0, seed)), 1, 2, 2)
                ring.append(bm.verts.new(q))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self.emit(bm, mat, angle=80, **k)

    def spike(self, base, tip, r, mat="bone", n=6, **k):
        b, t = Vector(base), Vector(tip)
        mid = b.lerp(t, 0.5)
        return self.limb([(b, r), (mid, r * 0.6), (t, 0.02)], mat=mat, n=n, **k)

    def quads(self, quads, mat, normals=None, tints=None):
        """Loose double-sided leaves: each is 4 points; normals fake a full crown."""
        for i, q in enumerate(quads):
            ps = [Vector(p) for p in q]
            fn = (ps[1] - ps[0]).cross(ps[2] - ps[0])
            fn = fn.normalized() if fn.length > 1e-9 else Vector((0, 0, 1))
            n = normals[i] if normals else fn
            t = tints[i] if tints else (1, 1, 1)
            ps = [self.xf @ p for p in ps]
            for tri in ((0, 1, 2), (0, 2, 3)):
                self.tris.append(([ps[j] for j in tri], [n] * 3, mat, t, self.ja, self.jb))
        return self

    # -- export --------------------------------------------------------------
    def save(self, path, ao_rays=40, ao_dist=2.6, ground=True):
        rng = random.Random(1)
        dirs = []
        for i in range(ao_rays):
            z = math.sqrt(1 - (i + 0.5) / ao_rays)  # Cosine weighted.
            a = i * 2.399963
            s = math.sqrt(1 - z * z)
            dirs.append(Vector((s * math.cos(a), s * math.sin(a), z)))
        vs, fs = [], []
        for ps, *_ in self.tris:
            fs.append((len(vs), len(vs) + 1, len(vs) + 2))
            vs.extend(ps)
        solid = len(fs)
        if ground:
            n = len(vs)
            vs += [Vector((-20, -20, -0.01)), Vector((20, -20, -0.01)), Vector((20, 20, -0.01)), Vector((-20, 20, -0.01))]
            fs += [(n, n + 1, n + 2), (n, n + 2, n + 3)]
        bvh = BVHTree.FromPolygons(vs, fs)
        ao_cache = {}

        def ao(p, nrm):
            k = (round(p.x, 2), round(p.y, 2), round(p.z, 2), round(nrm.x, 1), round(nrm.y, 1), round(nrm.z, 1))
            if k in ao_cache:
                return ao_cache[k]
            q = Vector((0, 0, 1)).rotation_difference(nrm)
            hit = 0.0
            o = p + nrm * 0.03
            for d in dirs:
                w = q @ d
                loc, _, face, dist = bvh.ray_cast(o, w, ao_dist)
                if loc is not None:
                    # Open ground bounces light back, so it shades less.
                    hit += (1.0 - dist / ao_dist * 0.6) * (0.45 if face >= solid else 1.0)
            ao_cache[k] = v = max(0.0, 1.0 - hit / len(dirs))
            return v

        index, verts, idx = {}, [], []
        for ps, ns, mat, tint, ja, jb in self.tris:
            col, rough, metal, glow, team = MATS[mat]
            c = srgb(col)
            c = tuple(min(1.0, c[i] * tint[i]) for i in range(3))
            for p, n in zip(ps, ns):
                key = (round(p.x, 4), round(p.y, 4), round(p.z, 4), round(n.x, 2), round(n.y, 2), round(n.z, 2),
                       mat, tint, ja.key(), jb.key())
                if key not in index:
                    index[key] = len(verts)
                    # Blender's (x, y, z) is the game's (x, z, -y).
                    pa, pb = ja.pivot, jb.pivot
                    verts.append((p.x, p.z, -p.y, n.x, n.z, -n.y, *c, ao(p, n), rough, metal, glow, team,
                                  pa[0], pa[2], -pa[1], ja.kind, pb[0], pb[2], -pb[1], jb.kind,
                                  ja.amp, ja.off, jb.amp, jb.off))
                idx.append(index[key])
        with open(path, "wb") as f:
            f.write(struct.pack("<II", len(verts), len(idx)))
            for v in verts:
                f.write(struct.pack("<26f", *v))
            f.write(struct.pack("<%dI" % len(idx), *idx))
        with open(path + ".json", "w") as f:
            json.dump({k: [v[0], v[2], -v[1]] for k, v in self.marks.items()}, f)
        print("%-22s %6d verts %6d tris" % (self.name, len(verts), len(idx) // 3), flush=True)
