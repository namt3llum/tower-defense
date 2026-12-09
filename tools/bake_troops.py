"""Bake team-colored troop sprites with a dark outline from Kenney tiles.

The source tiles are Kenney's Tower Defense (top-down) pack, CC0, 128px
"Retina" versions. The colored parts of each tile (green, tan or red) are
gradient-mapped onto the team's dark/mid/light colors, greys are kept, and
a dark outline about 2 screen pixels wide (at the size the game draws the
sprite) is added so the silhouette reads on grass and on the dirt path.
One file per troop and team: troop_<type>_you.png / troop_<type>_foe.png.
Usage: python3 tools/bake_troops.py ~/kenney/td/PNG/Retina assets/sprites
"""
import sys
from PIL import Image, ImageChops, ImageFilter

TEAMS = {
    "you": ("#16427f", "#3d8bff", "#a9d0ff"),
    "foe": ("#7a1820", "#e5484d", "#ffb0a8"),
}
INK = (27, 36, 48)
SIZE = 160  # Canvas, room for the outline around 128px tiles.

# Which source pixels take the team color.
GREEN = lambda r, g, b: g > r + 30 and g > b + 10
RED = lambda r, g, b: r > g + 60
ANY = lambda r, g, b: max(r, g, b) - min(r, g, b) > 25

# type: (tiles, scale the game draws it at, pixels to recolor, how to treat greys)
TROOPS = {
    "runner": ([292], 0.27, ANY, None),
    "swarm": ([270], 0.21, GREEN, None),
    "knight": ([245], 0.7, GREEN, None),
    "medic": ([246], 0.66, RED, "white"),
    "brute": ([268, 291], 0.37, GREEN, None),
}


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def ramp(t, dark, mid, light):
    t = min(1.0, max(0.0, t))
    return lerp(dark, mid, t * 2) if t < 0.5 else lerp(mid, light, (t - 0.5) * 2)


def recolor(im, team, pick, greys):
    dark, mid, light = (hexc(c) for c in TEAMS[team])
    px = im.load()
    lum = []
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a >= 128 and pick(r, g, b):
                lum.append((r + g + b) / 3)
    lo, hi = min(lum), max(lum)
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a < 100:
                # Kenney's soft baked-in shadow: the game draws its own.
                px[x, y] = (0, 0, 0, 0)
                continue
            v = (r + g + b) / 3
            if pick(r, g, b):
                t = 0.15 + 0.75 * (v - lo) / max(1.0, hi - lo)
                px[x, y] = (*ramp(t, dark, mid, light), a)
            elif greys == "white":
                # Medic: grey uniform becomes white, so it reads as a medic.
                k = min(1.0, max(0.0, (v - 110) / 60))
                px[x, y] = (*lerp((196, 206, 218), (255, 255, 255), k), a)
    return im


def outline(im, width):
    mask = im.getchannel("A").point(lambda a: 255 if a >= 100 else 0)
    grown = mask.filter(ImageFilter.MaxFilter(width * 2 + 1))
    ring = ImageChops.subtract(grown, mask)
    out = Image.new("RGBA", im.size, (*INK, 0))
    out.putalpha(ring.point(lambda a: 235 if a else 0))
    out.alpha_composite(im)
    return out


def main():
    src, dst = sys.argv[1], sys.argv[2]
    tile = lambda n: Image.open("%s/towerDefense_tile%03d.png" % (src, n)).convert("RGBA")
    for kind, (tiles, scale, pick, greys) in TROOPS.items():
        for team in TEAMS:
            im = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
            off = (SIZE - 128) // 2
            for i, n in enumerate(tiles):
                part = recolor(tile(n), team, pick, greys)
                if i > 0:
                    # Brute: the turret sits on the middle of the hull, a bit
                    # darker so it stands out from it.
                    r, g, b, a = part.split()
                    part = Image.merge("RGBA", [c.point(lambda v: int(v * 0.8)) for c in (r, g, b)] + [a])
                    im.alpha_composite(part, (off - 6, off))
                else:
                    im.alpha_composite(part, (off, off))
            w = max(2, round(2.2 / scale))
            outline(im, w).save("%s/troop_%s_%s.png" % (dst, kind, team))


if __name__ == "__main__":
    main()
