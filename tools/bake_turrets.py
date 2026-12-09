"""Bake the towers: Kenney's round stone base in a team rim, and one turret
per tower type, each recolored and outlined.

The source tiles are Kenney's Tower Defense (top-down) pack, CC0, 128px
"Retina" versions. Each grey level of a turret is gradient-mapped through
dark, accent and highlight colors, so the shading of the original art is
kept, and a dark outline about 1.5 screen pixels wide (at the size the game
draws it) is added. The base is tile 181 (octagonal stone pad) set in a
team-colored rim with a dark outline: tower_base_you.png / tower_base_foe.png.
Usage: python3 tools/bake_turrets.py ~/kenney/td/PNG/Retina assets/sprites
"""
import sys
from PIL import Image, ImageChops, ImageFilter

INK = (27, 36, 48)
DRAW = 0.36  # Scale the game draws towers at (the tray is close to it).
TEAMS = {"you": "#3d8bff", "foe": "#e5484d"}


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def ramp(v, dark, mid, light, lo=114, md=159, hi=210):
    if v <= md:
        return lerp(dark, mid, max(0.0, (v - lo) / (md - lo)) if v >= lo else 0.0)
    return lerp(mid, light, min(1.0, (v - md) / (hi - md)))


def bake(src, dst, dark, mid, light, green=None, red=None):
    im = Image.open(src).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if a < 100:
                # Kenney's soft baked-in shadow: the game draws its own.
                px[x, y] = (0, 0, 0, 0)
                continue
            if red and r > g + 60:
                # Red body (tile 250), by its red level: 175 edge, 231 face.
                c = ramp(r, *(hexc(h) for h in red), lo=175, md=231, hi=255)
            elif green and g > r + 40:
                # Green body parts (tile 249) get their own colors.
                c = green[0] if g > 180 else green[1]
            else:
                v = (r + g + b) / 3
                c = ramp(v, hexc(dark), hexc(mid), hexc(light))
            px[x, y] = (*c, a)
    im.save(dst)


def recenter_tall(path, body_cy):
    """Tiles 249 and 250 have their body low with long barrels above it.
    Put the body's center (body_cy) at the center of a taller canvas, so the
    turret turns around it."""
    im = Image.open(path)
    out = Image.new("RGBA", (128, 192), (0, 0, 0, 0))
    out.paste(im, (0, round(96 - body_cy)))
    out.save(path)


def ring(mask, px):
    return mask.filter(ImageFilter.MaxFilter(px * 2 + 1))


def solid(mask, color, alpha=255):
    out = Image.new("RGBA", mask.size, (*color, 0))
    out.putalpha(mask.point(lambda a: alpha if a else 0))
    return out


def outline(path, px):
    im = Image.open(path).convert("RGBA")
    big = Image.new("RGBA", (im.width + 2 * px, im.height + 2 * px), (0, 0, 0, 0))
    big.alpha_composite(im, (px, px))
    mask = big.getchannel("A").point(lambda a: 255 if a >= 100 else 0)
    out = solid(ring(mask, px), INK, 235)
    out.alpha_composite(big)
    out.save(path)


def base(src, dst, team):
    im = Image.open(src).convert("RGBA")
    pad = 16
    big = Image.new("RGBA", (im.width + 2 * pad, im.height + 2 * pad), (0, 0, 0, 0))
    big.alpha_composite(im, (pad, pad))
    # Stone a touch darker and cooler, so the light turrets stand out.
    big.putalpha(big.getchannel("A").point(lambda v: v if v >= 100 else 0))
    r, g, b, a = big.split()
    big = Image.merge("RGBA", (r.point(lambda v: int(v * 0.84)), g.point(lambda v: int(v * 0.86)),
                               b.point(lambda v: int(v * 0.9)), a))
    mask = big.getchannel("A").point(lambda v: 255 if v >= 100 else 0)
    rim = ring(mask, round(2.6 / DRAW))
    out = solid(ring(rim, round(1.4 / DRAW)), INK)
    out.alpha_composite(solid(rim, hexc(team)))
    # A lighter top edge on the rim, like the UI chips.
    hi = ImageChops.subtract(rim, ImageChops.offset(rim, 0, 4))
    out.alpha_composite(solid(hi, lerp(hexc(team), (255, 255, 255), 0.45)))
    out.alpha_composite(big)
    out.save(dst)


def main():
    src, out = sys.argv[1], sys.argv[2]
    tile = lambda n: "%s/towerDefense_tile%03d.png" % (src, n)
    for team, color in TEAMS.items():
        base(tile(181), "%s/tower_base_%s.png" % (out, team), color)
    bake(tile(250), out + "/gun.png", "#2b313b", "#56606f", "#9aa5b4",
         red=("#4d5b70", "#a9b8cb", "#e6edf5"))
    recenter_tall(out + "/gun.png", 87)
    bake(tile(226), out + "/cannon.png", "#181b21", "#3f4653", "#7d8799")
    bake(tile(229), out + "/frost.png", "#2b78a3", "#7fd8ff", "#e6f8ff")
    bake(tile(249), out + "/sniper.png", "#23272f", "#4b5260", "#8a93a3",
         green=(hexc("#d9a441"), hexc("#a3741f")))
    recenter_tall(out + "/sniper.png", 90.5)
    for name in ["gun", "cannon", "frost", "sniper"]:
        outline("%s/%s.png" % (out, name), round(1.5 / DRAW))


if __name__ == "__main__":
    main()
