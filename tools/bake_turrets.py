"""Recolor Kenney's grey turret tiles into one accent color per tower type.

The source tiles are Kenney's Tower Defense (top-down) pack, CC0, 128px
"Retina" versions. Each grey level is gradient-mapped through dark, accent
and highlight colors, so the shading of the original art is kept.
Usage: python3 tools/bake_turrets.py ~/kenney/td/PNG/Retina assets/sprites
"""
import sys
from PIL import Image


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def ramp(v, dark, mid, light, lo=114, md=159, hi=210):
    if v <= md:
        return lerp(dark, mid, max(0.0, (v - lo) / (md - lo)) if v >= lo else 0.0)
    return lerp(mid, light, min(1.0, (v - md) / (hi - md)))


def bake(src, dst, dark, mid, light, green=None):
    im = Image.open(src).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if green and g > r + 40:
                # Green body parts (tile 249) get their own colors.
                c = green[0] if g > 180 else green[1]
            else:
                v = (r + g + b) / 3
                c = ramp(v, hexc(dark), hexc(mid), hexc(light))
            px[x, y] = (*c, a)
    im.save(dst)


def recenter_tall(path):
    """Tile 249's body sits low with a long barrel above it. Put the body at
    the image center (on a taller canvas) so the turret turns around it."""
    im = Image.open(path)
    out = Image.new("RGBA", (128, 192), (0, 0, 0, 0))
    out.paste(im, (0, 0))
    out.save(path)


def main():
    src, out = sys.argv[1], sys.argv[2]
    tile = lambda n: "%s/towerDefense_tile%03d.png" % (src, n)
    bake(tile(203), out + "/gun.png", "#7c8696", "#e8ecf2", "#ffffff")
    bake(tile(226), out + "/cannon.png", "#181b21", "#3f4653", "#7d8799")
    bake(tile(229), out + "/frost.png", "#2b78a3", "#7fd8ff", "#e6f8ff")
    bake(tile(249), out + "/sniper.png", "#23272f", "#4b5260", "#8a93a3",
         green=(hexc("#d9a441"), hexc("#a3741f")))
    recenter_tall(out + "/sniper.png")


if __name__ == "__main__":
    main()
