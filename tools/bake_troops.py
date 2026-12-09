"""Bake troop sprites with a dark outline from Kenney tiles.

The source tiles are Kenney's Tower Defense (top-down) pack, CC0, 128px
"Retina" versions. Ground troops stand on a team-colored disc that the game
draws, so their sprite is the same for both teams and gets its own type
color instead (gradient-mapped over Kenney's shading):
  Runner  tile 247, the tan scout soldier, kept tan
  Knight  tile 245, the green soldier, turned to steel armor
  Medic   tile 246, the grey soldier, turned white (the game adds a badge)
  Brute   tiles 268 + 291, tank hull and turret, turned to light steel
Swarm   tile 270, Kenney's slim fighter plane with its wings and tail
        swept back (so at 1x it reads as a jet, never as a "+"), baked once
        per team in the team's own color (troop_swarm_you / troop_swarm_foe)
        with a lighter team-tint nose and a dark team outline. It flies
        without a disc. A white copy (troop_swarm) sits on the team disc on
        the Send card, like every other card token.
The units are drawn well inside their disc, so the draw scales here are
small and the outline is sized for them.
A dark outline about 2 screen pixels wide (at the size the game draws the
sprite) is added so every silhouette reads on grass, dirt and the disc.
Output: troop_<type>.png, and troop_swarm_you.png / troop_swarm_foe.png.
Usage: python3 tools/bake_troops.py ~/kenney/td/PNG/Retina assets/sprites
"""
import sys
from PIL import Image, ImageChops, ImageFilter

INK = (27, 36, 48)
SIZE = 160  # Canvas, room for the outline around 128px tiles.

# Which source pixels take the new color.
COLORED = lambda r, g, b: max(r, g, b) - min(r, g, b) > 25
GREY = lambda r, g, b: max(r, g, b) - min(r, g, b) <= 25
ALL = lambda r, g, b: True

# type: (tiles, draw scale, [(pixels, (dark, mid, light))...])
# The first matching rule recolors a pixel; others are kept as they are.
TROOPS = {
    "runner": ([247], 0.36, [(COLORED, ("#7a4a14", "#f2a64a", "#ffe6b8"))]),
    "knight": ([245], 0.4, [(ALL, ("#4a5668", "#c3cedb", "#ffffff"))]),
    "medic": ([246], 0.38, [(COLORED, ("#8c99aa", "#dfe6ee", "#ffffff")),
                           (GREY, ("#a9b5c4", "#eef2f6", "#ffffff"))]),
    "brute": ([268, 291], 0.25, [(ALL, ("#3a4350", "#a7b2c1", "#eef2f6"))]),
}
# Outline width in screen pixels at the draw scale.
OUTLINE = {}
# Swarm planes: (tile, draw scale, per-team (ramp, outline, nose tint)).
SWARM = (270, 0.18, {
    "you": (("#1d56b8", "#3d8bff", "#a9cdff"), "#1B3A66", "#CFE3FF"),
    "foe": (("#9c1f28", "#f0464e", "#ffb0b4"), "#5A1A20", "#FFD3D6"),
})
SWEEP = 0.75  # Wingtips pushed back this many px per px out from the fuselage.


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def ramp(t, dark, mid, light):
    t = min(1.0, max(0.0, t))
    return lerp(dark, mid, t * 2) if t < 0.5 else lerp(mid, light, (t - 0.5) * 2)


def recolor(im, rules):
    px = im.load()
    src = {(x, y): px[x, y] for y in range(im.height) for x in range(im.width)}
    # Each opaque pixel goes to the first rule that picks it.
    owner = {}
    for xy, (r, g, b, a) in src.items():
        if a >= 100:
            for i, (pick, _) in enumerate(rules):
                if pick(r, g, b):
                    owner[xy] = i
                    break
    for i, (_, cols) in enumerate(rules):
        dark, mid, light = (hexc(c) for c in cols)
        lum = [sum(src[xy][:3]) / 3 for xy, o in owner.items() if o == i]
        if not lum:
            continue
        lo, hi = min(lum), max(lum)
        for xy, o in owner.items():
            if o == i:
                t = 0.12 + 0.8 * (sum(src[xy][:3]) / 3 - lo) / max(1.0, hi - lo)
                px[xy] = (*ramp(t, dark, mid, light), src[xy][3])
    for xy, (r, g, b, a) in src.items():
        if a < 100:
            # Kenney's soft baked-in shadow: the game draws its own.
            px[xy] = (0, 0, 0, 0)
    return im


def outline(im, width, color=INK, alpha=235):
    mask = im.getchannel("A").point(lambda a: 255 if a >= 100 else 0)
    grown = mask.filter(ImageFilter.MaxFilter(width * 2 + 1))
    ring = ImageChops.subtract(grown, mask)
    out = Image.new("RGBA", im.size, (*color, 0))
    out.putalpha(ring.point(lambda a: alpha if a else 0))
    out.alpha_composite(im)
    return out


def canvas(parts):
    im = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    off = (SIZE - 128) // 2
    for i, part in enumerate(parts):
        if i > 0:
            # Brute: the turret sits on the middle of the hull, a bit
            # darker so it stands out from it.
            r, g, b, a = part.split()
            part = Image.merge("RGBA", [c.point(lambda v: int(v * 0.72)) for c in (r, g, b)] + [a])
            im.alpha_composite(part, (off - 6, off))
        else:
            im.alpha_composite(part, (off, off))
    return im


def sweep(im, s):
    """Sweep wings and tail back: rows further from the fuselage (the
    horizontal center line; the plane faces right) sample further forward."""
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    sp, op = im.load(), out.load()
    cy = im.height / 2
    for y in range(im.height):
        shift = s * max(0.0, abs(y + 0.5 - cy) - 6)
        for x in range(im.width):
            ix = int(round(x + shift))
            if 0 <= ix < im.width:
                op[x, y] = sp[ix, y]
    return out


def light_nose(im, col, frac=0.22):
    """Tint the front `frac` of the fuselage toward `col`."""
    x0, _, x1, _ = im.getchannel("A").getbbox()
    start = int(x1 - (x1 - x0) * frac)
    px, c = im.load(), hexc(col)
    for y in range(im.height):
        if abs(y - im.height / 2) < 14:
            for x in range(start, im.width):
                r, g, b, a = px[x, y]
                if a > 100:
                    px[x, y] = (*lerp((r, g, b), c, 0.85), a)
    return im


def main():
    src, dst = sys.argv[1], sys.argv[2]
    tile = lambda n: Image.open("%s/towerDefense_tile%03d.png" % (src, n)).convert("RGBA")
    for kind, (tiles, scale, rules) in TROOPS.items():
        im = canvas([recolor(tile(n), rules) for n in tiles])
        width = max(2, round(OUTLINE.get(kind, 2.0) / scale))
        outline(im, width).save("%s/troop_%s.png" % (dst, kind))
    n, scale, teams = SWARM
    for team, (ramp_cols, edge, nose) in teams.items():
        im = canvas([recolor(tile(n), [(COLORED, ramp_cols),
                                       (GREY, ("#5a6372", "#c3cedb", "#ffffff"))])])
        im = light_nose(sweep(im, SWEEP), nose)
        # A 1.5 screen px outline in the team's dark shade.
        outline(im, max(2, round(1.5 / scale)), hexc(edge), 255).save(
            "%s/troop_swarm_%s.png" % (dst, team))
    # Card token: a light plane on the team disc, like the other cards.
    im = sweep(canvas([recolor(tile(n), [(ALL, ("#8c99aa", "#eef2f6", "#ffffff"))])]), SWEEP)
    outline(im, max(2, round(2.0 / 0.2))).save("%s/troop_swarm.png" % dst)


if __name__ == "__main__":
    main()
