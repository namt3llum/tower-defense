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


def bake(src, dst, dark, mid, light, green=None, red=None, keep_red=False):
    im = src.copy() if isinstance(src, Image.Image) else Image.open(src).convert("RGBA")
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
            if keep_red and r > g + 60:
                # Kenney's red rocket tips stay red.
                c = (r, g, b)
            elif red and r > g + 60:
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


def add_pods(path, pod, dx, dy):
    """Upgrade tiers of Gun and Sniper: a Kenney rocket (tile 251, or the
    bigger 252) in its own grey and red, mounted on each flank behind the
    already baked body."""
    b = Image.open(path).convert("RGBA")
    p = Image.open(pod).convert("RGBA")
    p.putalpha(p.getchannel("A").point(lambda v: v if v >= 100 else 0))
    out = Image.new("RGBA", b.size, (0, 0, 0, 0))
    for sx in (-dx, dx):
        out.alpha_composite(p, (sx, dy))
    out.alpha_composite(b)
    out.save(path)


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
    # Upgrade tiers (Lv2, Lv3), so an upgrade reads at a glance: Gun and
    # Sniper gain a rocket pod on each flank (small, then big); Cannon goes
    # from one stub barrel (226) to twin (203) to twin with rockets (204);
    # Frost from the narrow cap (229) to the wide one (228) to the wide one
    # with two ice shards (205).
    for lv, pod, dx in ((2, 251, 44), (3, 252, 46)):
        bake(tile(250), "%s/gun_%d.png" % (out, lv), "#2b313b", "#56606f", "#9aa5b4",
             red=("#4d5b70", "#a9b8cb", "#e6edf5"))
        add_pods("%s/gun_%d.png" % (out, lv), tile(pod), dx, 2)
        recenter_tall("%s/gun_%d.png" % (out, lv), 87)
        bake(tile(249), "%s/sniper_%d.png" % (out, lv), "#23272f", "#4b5260", "#8a93a3",
             green=(hexc("#d9a441"), hexc("#a3741f")))
        add_pods("%s/sniper_%d.png" % (out, lv), tile(pod), dx, 8)
        recenter_tall("%s/sniper_%d.png" % (out, lv), 90.5)
    bake(tile(203), out + "/cannon_2.png", "#181b21", "#3f4653", "#7d8799")
    bake(tile(204), out + "/cannon_3.png", "#181b21", "#3f4653", "#7d8799", keep_red=True)
    bake(tile(228), out + "/frost_2.png", "#2b78a3", "#7fd8ff", "#e6f8ff")
    bake(tile(205), out + "/frost_3.png", "#2b78a3", "#7fd8ff", "#e6f8ff")
    for name in ["gun", "cannon", "frost", "sniper"]:
        for suffix in ["", "_2", "_3"]:
            outline("%s/%s%s.png" % (out, name, suffix), round(1.5 / DRAW))


if __name__ == "__main__":
    main()
