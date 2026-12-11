"""Turn the raw painted art set into the game's battlefield sprites and
ground textures.

The raw set is 1024x1024 PNGs on white, named SUBJECT_sSEED.png (generated
with FLUX.1 schnell for this game, see CREDITS.md). It stays out of the
repo; this script reads it and writes only the processed assets.

    python3 -I tools/process_painted.py RAW_DIR [OUT_DIR] [CUT_CACHE]
        --raw2 RAW2_DIR --raw3 RAW3_DIR --raw4 RAW4_DIR [--raw5 RAW5_DIR]
        [--only NAME,NAME] [--grass FILE] [--grass-calm K]
        [--foe NAME=PICK[@FACE]]

RAW_DIR is the first painted set (td_painted: troops, keep, decor, water);
RAW2_DIR the second (td_painted2: turrets with real barrels, the tower
base, dirt); RAW3_DIR the third (td_painted3: the twin-barrelled Gun);
RAW4_DIR the fourth (td_painted4: clean lawns, no stones or spots);
RAW5_DIR the fifth (td_painted5: the Sniper domes, the crimson Brute). A
pick written "v2:NAME" ... "v5:NAME" comes from that set, a bare NAME
from RAW_DIR. The sets reuse SUBJECT_sSEED names, so each set's cut-outs
are cached apart (CUT_CACHE/v2, CUT_CACHE/v3).

OUT_DIR defaults to assets/sprites next to this script, CUT_CACHE (rembg
cut-outs, slow to make) to /tmp/painted_cut. --only remakes just the named
outputs (e.g. hq,troop_brute,ground_grass). --grass takes the lawn from any
square image instead of the raw set's pick (a calmer lawn can be dropped in
without renaming it), and --grass-calm sets how much of its contrast is
kept (default 0.72); --grass-deblotch 1 masks out blotches and refills
them with grass (needed for set 2's pebbly lawn_c; off for set 4's lawn). The game shader flattens the lawn further; its knobs
are lawn_contrast / lawn_flat in assets/shaders/ground.gdshader.

Steps:
  * Background removal with rembg ("isnet-general-use"), then the alpha is
    cleaned: faint pixels (the baked soft cast shadow) are dropped, stray
    islands removed, and the white background bled into edge pixels is
    taken back out (so no light halo on grass).
  * Each sprite is turned so it faces a fixed way (units face +x, turrets
    face up, as the game rotates them), cropped, and downscaled with
    Lanczos to PX (4) texels per world pixel (crisp on high-DPI screens).
    The game draws them at a scale of 1 / PX.
  * Team colors: units and the keep are painted with blue accents (player);
    a *_foe copy hue-shifts just the blue pixels to red, unless the unit
    has its own red painting (FOE_UNITS / --foe, e.g. a crimson Brute).
  * Ground textures: the large-scale lighting is flattened, the tile is
    made seamless (half offset, then the offset seams are covered with the
    untouched centre along a wavy, feathered cut) and softened a little so
    the field stays calmer than the units on it. Saved as JPEG (opaque).
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

PX = float(os.environ.get("PAINT_PX", "4.0"))  # Texels per world pixel for every sprite (the game draws at 1/PX: on a
# 1:1 screen that is exactly mip level 1, so sprites stay crisp).

# Picks: raw subject -> output. "face" is where the raw art points
# (degrees, 0 = up, 90 = right); units are turned to face right, turrets
# to face up. "size" is the world size of the longest side (units).
UNITS = {
    "troop_runner": ("runner_s2", 0, 38),
    "troop_knight": ("knight_s2", 0, 46),
    "troop_medic": ("medic_s3", 0, 40),
    "troop_brute": ("brute_s2", 180, 46),
    "troop_swarm": ("swarm_s2", 0, 26),
}
# Wild monsters (set 6, td_painted6: the scheduled waves): one copy each,
# no team colors (painted in greens, purples and bone, never blue or red),
# saved as monster_NAME.png facing +x like the troops.
MONSTERS = {
    "monster_slime": ("v6:slime_s6", 0, 30),
    "monster_wolf": ("v6:wolf_s3", 180, 40),
    "monster_beetle": ("v6:beetle_s3", 0, 38),
    "monster_bat": ("v6:bat_s3", 0, 38),
    "monster_ogre": ("v6:ogre_s2", 0, 52),
    "monster_troll": ("v6:ogre_alt_s3", 0, 56),
}
# Turrets (set 2: real barrels/crystals past the mount). "face" is where
# the barrel points in the raw art, or "auto": found from the pixels
# farthest from the mount centre (the barrel tip), so a slightly tilted
# painting is turned exactly upright. Each is baked centred on its mount
# (the swivel), at TURRET_REACH world px from there to the farthest pixel;
# the game fits the mount and the reach (scripts/main.gd TURRET_PLATE,
# TURRET_ART reach). Picks: one mount style per type (all seeds compared by
# mount/reach ratio: a bigger mount reads better small); the art carries
# the level:
#   Gun (steel, recoloured in game; set 3): twin short thick barrels on
#     a boxy receiver, so it never reads as the one-stick Sniper. L1 s2,
#     L2 s2 (same receiver, copper barrels, plus a big side drum: COMPOSE), L3 s2
#     (the receiver grows twin side pods: six barrels). Painted pointing
#     up, face 0. Seeds 1 and 4 have splayed V barrels or side wings, s3 L2
#     a plate too big for its barrels, s3/s5 L3 point at the camera.
#   Cannon (bronze): s3: a stubby bright mortar (L1); L2 is the same L1
#     painting with its barrel lengthened (STRETCH) and two brass hoops
#     (BANDS), drawn a step bigger in game (TURRET_ART fit), since set 2's
#     own L2 paintings are darker and thinner than L1; L3 the long barrel
#     in gold brackets. Thick barrels.
#   Frost (silver + ice): s6 at every level, a dark slate plate: one
#     crystal, then two crystals in a V, then a big crystal plus a second
#     on a glowing ring (painted pointing up; its side crystal fools
#     "auto", so face 0).
#   Sniper (gunmetal dome, long barrel; set 5): L1 s4, a dark ribbed dome
#     with brass bands and one thick light-steel barrel (BARREL_TONE; face
#     250: "axis" takes its small top stub for the barrel), so it no longer
#     reads as a plain grey disc next to the Gun; L2 s3, a raised lit
#     dome with a side scope and wide brass-edged armour plates past
#     it (stretched less, so the plates are big: a wider silhouette); L3
#     s1, the dome with twin railgun rails, their coils turned from cyan to
#     amber (REHUE: cyan is Frost's). Painted pointing down: "axis" finds
#     the barrel (see barrel_axis), the barrel is lengthened past the dome
#     (STRETCH) and the steel lifted (LIFT). Seeds 2/6 are diagonal or
#     carry a side stub; s5 is drawn in perspective (a cone, not a dome).
# Seeds 1 and 4 are mostly painted diagonal: "auto" turns them, but a
# rear stock or side part can be farther than the muzzle, so check.
TURRET_REACH = 34.0
# Turrets whose painted bronze/copper trim is turned to silver, so the
# type reads by material (Frost: silver + ice only).
SILVER = {"frost_1", "frost_2", "frost_3"}
TURRETS = {
    "gun_1": ("v3:gun_l1_s2", 0), "gun_2": ("v3:gun_l2_s2", 0), "gun_3": ("v3:gun_l3_s2", 0),
    "cannon_1": ("v2:cannon_l1_s3", "auto"), "cannon_2": ("v2:cannon_l1_s3", "auto"),
    "cannon_3": ("v2:cannon_l3_s3", "auto"),
    "frost_1": ("v2:frost_l1_s6", "auto"), "frost_2": ("v2:frost_l2_s6", "auto"),
    "frost_3": ("v2:frost_l3_s6", 0),
    "sniper_1": ("v5:sniper_l1_s4", 250), "sniper_2": ("v5:sniper_l2_s3", "axis"),
    "sniper_3": ("v5:sniper_l3_s1", "axis"),
}
# Round things: output -> (raw, world diameter of the content).
ROUND = {
    "tower_base": ("v2:tower_base_s2", 39.0),
    "hq": ("hq_s3", 84.0),
}
# Decor keeps the Kenney 128px canvas the game was laid out for: content
# diameter in texels inside a 128 canvas (= 2 x the game's FRAME_R).
DECOR = {
    "tree_big": ("tree_s2", 128), "tree_round": ("tree_s4", 124), "tree_small": ("tree_s1", 64),
    "bush": ("bush_s3", 104), "rock_a": ("rock_s3", 70), "rock_b": ("rock_s2", 100),
    "rock_c": ("rock_s4", 82),
}
# Lawn from set 4: lawn_j s3, fine even blades with no stones or spots
# (set 2's lawn_c had baked pebbles; lawn_j s1 and lawn_i s4 are close
# seconds, lawn_g/h are too coarse or too yellow). Path from set 2: dirt_b
# s2 is the most even dirt.
TEXTURES = {
    "ground_grass": ("v4:lawn_j_s3", 512),
    "ground_dirt": ("v2:dirt_b_s2", 512),
    "ground_water": ("tex_water_s2", 256),
}
# deblotch masks a lawn's baked pebbles and stains and fills them with
# grass: set 2's lawn_c needed it, set 4's lawn_j is clean, so it is off.
LAWN_DEBLOTCH = 0
# Units whose red (_foe) copy is its own painting instead of a recolor of
# the blue one: output -> (raw pick, face), processed exactly like the blue
# unit (same world size, outline and facing) and saved as NAME_foe.png
# untouched by to_foe. The Brute: set 5's crimson tank s6, full-length
# tracks and one turret, so it keeps the blue tank's footprint (s2 is as
# clean but on four wheel pods, a shorter hull; s3/s4 are diagonal, s5
# small). --foe NAME=PICK[@FACE] sets one from the command line.
FOE_UNITS = {"troop_brute": ("v5:brute_red_s6", 180)}
TEAM_ITEMS = {"troop_runner", "troop_knight", "troop_medic", "troop_brute", "troop_swarm", "hq"}
# Per-item team tuning (see to_foe / to_you). "min_sat": only pixels with
# more color than this change, so steel stays steel. "val"/"sat": how much
# the recolored pixels are lifted. "outline": a dark rim in texels, so
# overlapping copies (a tank column) separate.
TEAM_TUNE = {
    # Keep: clean red banners and roof panel, the stone stays neutral.
    "hq": {"foe": {"val": 1.3, "sat": 1.45, "min_sat": 0.18, "hue": 0.0}},
    # Tank: only the hull plates go red, and brighter, so a column of red
    # tanks reads as tanks, not a maroon mass; gun and treads stay steel.
    "troop_brute": {"foe": {"val": 1.85, "sat": 1.1, "min_sat": 0.2, "hue": 2.0}, "you": {"val": 1.2, "sat": 1.1},
                    "outline": 1.6},
    # Plane: a clean saturated blue (#3D7BFF), apart from the river's blue.
    "troop_swarm": {"you": {"hue": 220.0, "sat": 1.6, "val": 1.4}, "foe": {"val": 1.2, "sat": 1.2},
                    "outline": 1.4},
    # Runner: only the cloth (the teal cape) goes a clean red (#D63A3A),
    # not magenta; skin and the orange hair stay as painted. A dark rim
    # parts it from its team ring and the orange path.
    "troop_runner": {"foe": {"hue": 0.0, "sat": 1.1, "val": 1.55, "min_sat": 0.2, "rgb_blend": True}, "outline": 1.6},
}
# Turrets that get a thin cool rim light (#C9D2DC) down the lit side of
# the barrel, so a dark barrel still reads over the dark path.
RIM_LIGHT = {"sniper_1", "sniper_2", "sniper_3"}
# Turrets whose barrel is lengthened (see stretch_barrel): the target
# mount radius / reach, so the Sniper is the long gun at every level. L2
# less (0.45): its armour plates reach past the dome, so a shorter
# stretch keeps it about 15% bigger in area than L1 in game. Not
# L3: its twin rails splay in a V and already reach far (0.34); stretching
# rows would lengthen one rail more than the other.
STRETCH = {"sniper_1": 0.33, "sniper_2": 0.45, "cannon_2": 0.56}
# Turrets that pivot on the centre of their body, not its deepest point
# (see mount): the v5 Sniper domes.
BODY_CENTRE = {"sniper_1", "sniper_2", "sniper_3"}
# Turrets whose pivot is moved this share of the way from the dome's
# centre toward the barrel's line (see barrel_x): Sniper L1's barrel is
# painted in perspective, off the dome's middle, so it swung off-centre
# round the pad. 0.6 splits it: the barrel and the dome each sit about 3
# px off the pad centre (was 6 px for the barrel), so neither reads off.
BARREL_CENTRE = {"sniper_1": 0.6}
# Turrets whose dark steel is lifted (gain, gamma; see lift).
LIFT = {"sniper_1": (1.06, 0.94), "sniper_2": (1.06, 0.94), "sniper_3": (1.06, 0.94),
        "cannon_3": (1.06, 0.86)}
# Turrets given a warm rim highlight (#FFCC60) on their lit up-left edges,
# after LIFT (see warm_rim): Cannon L3's dark spoked wheel otherwise loses
# the bright bronze silhouette L1 and L2 have.
WARM_RIM = {"cannon_3"}
# Turrets whose fine painted detail is calmed (see calm_detail: local
# contrast kept, blur sigma in texels), before WARM_RIM: Cannon L3's
# spoked wheel and bolts read as noise at 1x; its silhouette, outline,
# gold brackets and long barrel (its L3 read) are untouched.
CALM = {"cannon_3": (0.8, 1.2)}
# Turrets built from more than one painting, so each level grows its
# silhouette (not only its rim colour): output -> parts pasted over the
# raw cut-out (and over the original, which fills the cut's holes) before
# processing. A part: (pick, box in that raw image, centre in this raw
# image, scale). Gun L2: set 3's twin copper barrels on their receiver,
# plus the big ribbed ammo drum from set 5's gun_l2_s3 (its right-hand
# drum) hung on the right past the plate, so L1 (bare receiver), L2
# (receiver + drum) and L3 (receiver + twin side pods) step up in shape.
COMPOSE = {
    "gun_2": [("v5:gun_l2_s3", (832, 382, 950, 606), (815, 590), 1.5)],
}
# Turrets whose barrel is recoloured to light steel (#9AA4B0 mids, #D6DEE6
# highlights; see barrel_tone) and given a wider muzzle brake, so a thin
# barrel reads over the grey pad and the dark path: Sniper L1.
BARREL_TONE = {"sniper_1"}
# Turrets whose cyan glow is turned to another hue (degrees; see rehue), so
# no two types share an accent: Sniper L3's railgun coils go a bright
# amber (#FFB040, value 0.95), leaving cyan to Frost.
REHUE = {"sniper_3": 38.0}
# Turrets whose COMPOSE parts stay brass in game: NAME_trim.png holds just
# those parts, repainted brass (see brass_trim); the game lays it over the
# turret after the Gun's steel recolour. Gun L2: the ammo drum, #C79A3E with
# #F0C96A ribs, so L2 differs from L1 by colour as well as shape.
BRASS_TRIM = {"gun_2"}
# Turrets given two brass reinforcing hoops round the barrel (see bands):
# Cannon L2, which is L1's bright bronze mortar with its barrel lengthened
# (STRETCH), so L2 reads as L1 grown: bigger, longer, banded.
BANDS = {"cannon_2"}
# Decor saturation, so bronze towers stand out from bushes and rocks.
DECOR_SAT = {"bush": 0.85}


RAW = {}  # "v1" / "v2" -> raw folder (set in main).


def where(name, cache=None):
    """'v2:NAME' -> (set 2 folder, NAME, cache/v2); bare NAME -> set 1."""
    tag, _, base = name.rpartition(":")
    tag = tag or "v1"
    return RAW[tag], base, (cache if tag == "v1" else os.path.join(cache, tag)) if cache else None


def original(raw_dir, name):
    raw_dir, name, _ = where(name)
    return Image.open(os.path.join(raw_dir, name + ".png")).convert("RGB")


def cut(raw_dir, cache, name):
    raw_dir, name, cache = where(name, cache)
    os.makedirs(cache, exist_ok=True)
    path = os.path.join(cache, name + ".png")
    if not os.path.exists(path):
        from rembg import new_session, remove
        if not hasattr(cut, "session"):
            cut.session = new_session("isnet-general-use")
        im = Image.open(os.path.join(raw_dir, name + ".png")).convert("RGB")
        remove(im, session=cut.session).save(path)
    return Image.open(path).convert("RGBA")


def clean(im, raw=None):
    """Drop shadow haze and islands, un-premultiply the white background.
    With `raw` (the original), holes inside the shape that rembg cut out
    (gaps in a turret plate) are filled back from it."""
    a = np.asarray(im).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3] / 255.0
    # Soft cast shadows come out of rembg as faint grey alpha: cut them.
    al = np.clip((al - 0.16) / 0.84, 0.0, 1.0)
    if raw is not None:
        solid = al > 0.5
        holes = ndimage.binary_fill_holes(solid) & ~solid
        holes = ndimage.binary_dilation(holes, iterations=1) & ~(al > 0.95)
        rgb = np.where(holes[..., None], np.asarray(raw.convert("RGB")).astype(np.float32), rgb)
        al = np.where(holes, 1.0, al)
    solid = al > 0.5
    lab, n = ndimage.label(solid)
    if n > 1:
        sizes = ndimage.sum(solid, lab, range(1, n + 1))
        keep = np.zeros(n + 1, bool)
        keep[1:] = sizes >= max(sizes.max() * 0.02, 40)
        mask = ndimage.binary_dilation(keep[lab], iterations=3)
        al = al * mask
    # Edge pixels were blended over white: take the white back out.
    safe = np.maximum(al, 0.2)[..., None]
    rgb = np.clip((rgb - 255.0 * (1.0 - safe)) / safe, 0, 255)
    # Pull edge colors toward their solid neighbours, so no pale rim stays.
    edge = (al > 0.02) & (al < 0.85)
    if edge.any():
        w = (al > 0.85).astype(np.float32)
        num = np.stack([ndimage.uniform_filter(rgb[..., i] * w, 7) for i in range(3)], -1)
        den = ndimage.uniform_filter(w, 7)[..., None]
        near = np.where(den > 1e-3, num / np.maximum(den, 1e-3), rgb)
        rgb = np.where(edge[..., None], near * 0.7 + rgb * 0.3, rgb)
    out = np.dstack([rgb, al * 255.0]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def bbox(im, thr=24):
    return im.getchannel("A").point(lambda v: 255 if v > thr else 0).getbbox()


def blue_weight(hsv, min_sat=0.12):
    """0..1 per pixel: how blue it is (full at 195-240 deg, fading out by
    170 / 265), and only where there is some color (steel greys stay grey)."""
    h, s = hsv[..., 0] * 360.0 / 255.0, hsv[..., 1] / 255.0
    wh = np.clip(1.0 - np.maximum(0.0, np.maximum(195.0 - h, h - 240.0)) / 25.0, 0.0, 1.0)
    ws = np.clip((s - min_sat) / 0.15, 0.0, 1.0)
    return h, wh * ws


def to_foe(im, val=1.12, sat=1.1, min_sat=0.12, hue=None, rgb_blend=False):
    """Blue accents to red: shift only blue-ish hues, keep value and saturation.
    `hue` (degrees) pulls the reds tighter round one clean red;
    `rgb_blend` sets exactly that hue instead (see below)."""
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.float32)
    h, w = blue_weight(hsv, min_sat)
    if hue is None:
        nh = (h + w * (358.0 - 215.0 - (h - 215.0) * 0.4)) % 360.0
    else:
        nh = (h + w * (hue + 360.0 - h + (h - 215.0) * 0.15)) % 360.0
    if rgb_blend:
        # Recolor to one red outright and blend in RGB by the weight, so
        # half-weight edge pixels go greyish, never through purple/magenta.
        red = hsv.copy()
        red[..., 0] = (hue % 360.0) * 255.0 / 360.0
        red[..., 1] = np.clip(hsv[..., 1] * sat, 0, 255)
        red[..., 2] = np.clip(hsv[..., 2] * val, 0, 255)
        src = np.asarray(im.convert("RGB")).astype(np.float32)
        dst = np.asarray(Image.fromarray(red.astype(np.uint8), "HSV").convert("RGB")).astype(np.float32)
        out = Image.fromarray((src + (dst - src) * w[..., None]).astype(np.uint8), "RGB").convert("RGBA")
        out.putalpha(im.getchannel("A"))
        return out
    hsv[..., 0] = nh * 255.0 / 360.0
    # Reds read darker than blues at the same value: lift them.
    hsv[..., 1] = np.clip(hsv[..., 1] * (1.0 + (sat - 1.0) * w), 0, 255)
    hsv[..., 2] = np.clip(hsv[..., 2] * (1.0 + (val - 1.0) * w), 0, 255)
    rgb = Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(im.getchannel("A"))
    return out


def to_you(im, hue=None, val=1.0, sat=1.0, min_sat=0.12):
    """Push the blue accents toward one clean hue, more saturated."""
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.float32)
    h, w = blue_weight(hsv, min_sat)
    if hue is not None:
        hsv[..., 0] = (h + w * (hue - h) * 0.8) * 255.0 / 360.0
    hsv[..., 1] = np.clip(hsv[..., 1] * (1.0 + (sat - 1.0) * w), 0, 255)
    hsv[..., 2] = np.clip(hsv[..., 2] * (1.0 + (val - 1.0) * w), 0, 255)
    rgb = Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(im.getchannel("A"))
    return out


def outline(im, width, color=(28, 22, 18), alpha=0.85):
    """A dark rim round the shape, `width` texels, under the art."""
    a = np.asarray(im.getchannel("A")).astype(np.float32) / 255.0
    grown = ndimage.grey_dilation(a, footprint=disk(width))
    grown = ndimage.gaussian_filter(grown, 0.6)
    base = Image.new("RGBA", im.size, color + (0,))
    base.putalpha(Image.fromarray((np.clip(grown * alpha, 0, 1) * 255).astype(np.uint8)))
    base.alpha_composite(im)
    return base


def disk(r):
    r = int(np.ceil(r))
    y, x = np.mgrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r + 0.5


def punch(im, sat=1.0, val=1.0, contrast=1.0):
    """Saturation, value and contrast tweaks that keep alpha."""
    al = im.getchannel("A")
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.float32)
    hsv[..., 1] = np.clip(hsv[..., 1] * sat, 0, 255)
    v = hsv[..., 2] * val
    v = 128 + (v - 128) * contrast
    hsv[..., 2] = np.clip(v, 0, 255)
    out = Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGBA")
    out.putalpha(al)
    return out


def fit(im, scale):
    w, h = im.size
    return im.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS)


def square(im, size=None):
    w, h = im.size
    s = size or max(w, h)
    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    out.paste(im, ((s - w) // 2, (s - h) // 2))
    return out


def unit(raw, face, world):
    im = clean(raw)
    # Turn to face right (+x): PIL rotates counter-clockwise.
    im = im.rotate(face - 90, Image.BICUBIC, expand=True)
    im = im.crop(bbox(im))
    scale = world * PX / max(im.size)
    return square(fit(im, scale))


def silver(im, amount=0.85):
    """Warm trim (hues 5-60 deg) to neutral silver, keeping its shading."""
    al = im.getchannel("A")
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.float32)
    h = hsv[..., 0] * 360.0 / 255.0
    w = np.clip(1.0 - np.maximum(0.0, np.maximum(5.0 - h, h - 60.0)) / 15.0, 0.0, 1.0)
    w *= h < 120.0
    hsv[..., 1] *= 1.0 - amount * w
    hsv[..., 2] = np.clip(hsv[..., 2] * (1.0 + 0.12 * w), 0, 255)
    out = Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGBA")
    out.putalpha(al)
    return out


def mount(im):
    """The swivel mount is the biggest round part: its centre is the point
    deepest inside the shape (that is what the turret turns around)."""
    al = np.asarray(im.getchannel("A")) > 128
    dist = ndimage.distance_transform_edt(al)
    cy, cx = np.unravel_index(np.argmax(dist), dist.shape)
    if mount.body:
        # A dome with uneven armour plates round it: the deepest point
        # drifts toward the bulkier side, off the barrel's line. Use the
        # centre of the body instead (the shape with the barrel and plates
        # opened away), which is where the painted barrel starts.
        small = al[::4, ::4]
        body = ndimage.binary_opening(small, structure=disk(dist[cy, cx] * 0.35 / 4))
        cy, cx = (int(round(v * 4 + 1.5)) for v in ndimage.center_of_mass(body))
    return cx, cy, dist[cy, cx]


mount.body = False


def barrel_angle(im):
    """Where the barrel points (degrees clockwise from up): the direction
    from the mount centre to the farthest 1.5% of the shape's pixels."""
    cx, cy, _ = mount(im)
    ys, xs = np.nonzero(np.asarray(im.getchannel("A")) > 128)
    d = np.hypot(xs - cx, ys - cy)
    far = d >= np.quantile(d, 0.985)
    vx, vy = (xs[far] - cx).mean(), (ys[far] - cy).mean()
    return float(np.degrees(np.arctan2(vx, -vy)))


def barrel_axis(im):
    """For "axis" turrets (the v5 Sniper domes, painted pointing down or
    diagonally): a first guess from the thin parts (the alpha mask opened
    by a fifth of the mount radius leaves barrels, rails and plates; each
    pixel past the mount weighs by its distance squared), then refined to
    the angle within 20 deg about which the silhouette is most nearly
    mirror-symmetric (a twin-rail V pulls the first guess off; the mount
    body is symmetric about its barrel). A best at the edge of that window
    means there is no clear mirror axis (a big side scope): the first
    guess stands."""
    cx, cy, r = mount(im)
    a = np.asarray(im.getchannel("A")) > 128
    small = a[::2, ::2]
    op = ndimage.binary_opening(small, structure=disk(max(2, r * 0.11)))
    ys, xs = np.nonzero(small & ~op)
    xs, ys = xs * 2 - cx, ys * 2 - cy
    w = np.clip(np.hypot(xs, ys) - r, 0, None) ** 2
    guess = float(np.degrees(np.arctan2((w * xs).sum(), -(w * ys).sum())))
    # Symmetry search on a quarter-size mask centred on the mount.
    q = Image.fromarray((a * 255).astype(np.uint8)).resize((im.width // 4, im.height // 4), Image.BILINEAR)
    c = (cx / 4.0, cy / 4.0)
    best, best_s = guess, -1.0
    span = np.arange(guess - 20, guess + 20.1, 1.0)
    for ang in span:
        m = np.asarray(q.rotate(ang, Image.BILINEAR, center=c)).astype(np.float32) / 255.0
        x0 = int(round(c[0]))
        half = min(x0, m.shape[1] - x0 - 1)
        left = m[:, x0 - half:x0][:, ::-1]
        right = m[:, x0 + 1:x0 + 1 + half]
        sc = np.minimum(left, right).sum() / max(np.maximum(left, right).sum(), 1.0)
        if sc > best_s:
            best, best_s = ang, sc
    if abs(best - guess) >= 19.5:
        return guess
    return float(best)


def rim_light(im, r_mount, color=(201, 210, 220)):
    """A cool light down the left edge of the barrel (2 texels = 1 world
    px), fainter down the right: only above the mount (the art points up,
    centred on the mount)."""
    a = np.asarray(im).astype(np.float32)
    solid = a[..., 3] > 128
    cy = im.height / 2.0
    rows = np.arange(im.height)[:, None] < cy - r_mount * 1.1
    left = solid & ~np.roll(solid, 1, 1)
    left2 = left | (solid & ~np.roll(solid, 2, 1))
    right = solid & ~np.roll(solid, -1, 1)
    w = np.where(left2 & rows, 0.75, 0.0)
    w = np.maximum(w, np.where(right & rows, 0.3, 0.0))
    a[..., :3] = a[..., :3] * (1 - w[..., None]) + np.array(color, np.float32) * w[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def stretch_barrel(im, ratio):
    """Lengthen the barrel past the mount (the art points up, centred on
    the mount) until mount radius / reach is `ratio`: the rows where only
    the barrel shows are stretched, the muzzle (the top third of them) is
    kept as painted, so a short-barrelled dome gets a long rifle."""
    cx, cy, r_in = mount(im)
    a = np.asarray(im.getchannel("A")) > 128
    rows = np.nonzero(a.any(1))[0]
    top = int(rows[0])
    count = a.sum(1)
    edge = int(cy)
    while edge > top and count[edge] > r_in * 0.55:
        edge -= 1
    out_len = edge - top
    want = r_in / ratio - (cy - edge)
    if out_len < 4 or want <= out_len:
        return im
    tip = top + int(out_len * 0.35)
    mid = int(round(want - (tip - top)))
    d = mid - (edge - tip)
    w, h = im.size
    new = Image.new("RGBA", (w, h + d), (0, 0, 0, 0))
    new.paste(im.crop((0, 0, w, tip)), (0, 0))
    new.paste(im.crop((0, tip, w, edge)).resize((w, mid), Image.BICUBIC), (0, tip))
    new.paste(im.crop((0, edge, w, h)), (0, edge + d))
    return new


def barrel_x(im, cy):
    """The x of the barrel's line (the art points up): the mean column of
    the rows above the mount narrower than a third of the widest row
    (the barrel and its muzzle brake, not the dome)."""
    a = np.asarray(im.getchannel("A")) > 128
    count = a.sum(1)
    rows = (np.arange(a.shape[0]) < cy) & (count > 0) & (count < count.max() * 0.35)
    ys, xs = np.nonzero(a & rows[:, None])
    return float(xs.mean()) if len(xs) else None


def lift(im, gain, gamma):
    """Brighten the dark steel (value * gain, mids lifted by gamma), so a
    gunmetal dome reads raised and lit, not as a hole in the pad."""
    al = im.getchannel("A")
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.float32)
    v = hsv[..., 2] / 255.0
    hsv[..., 2] = np.clip((v ** gamma) * gain * 255.0, 0, 255)
    out = Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGBA")
    out.putalpha(al)
    return out


def calm_detail(im, keep, sigma):
    """Soften small detail: inside the shape (3 texels in from its edge,
    so the dark outline stays crisp) the colour is pulled toward an
    alpha-weighted blur, keeping `keep` of the local contrast, and the
    tones are pulled 6% toward the mean, so the parts read as one."""
    a = np.asarray(im).astype(np.float32)
    al = a[..., 3] / 255.0
    w = ndimage.gaussian_filter(al, sigma)
    blur = np.stack([ndimage.gaussian_filter(a[..., i] * al, sigma) for i in range(3)], -1) / np.maximum(w, 1e-4)[..., None]
    inner = ndimage.distance_transform_edt(al > 0.5) > 3.0
    soft = blur + (a[..., :3] - blur) * keep
    mean = a[..., :3][inner].mean(0)
    soft = soft + (mean - soft) * 0.06
    a[..., :3] = np.where(inner[..., None], soft, a[..., :3])
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def warm_rim(im, color=(255, 204, 96), sat=1.05):
    """A warm highlight round the art's lit (up-left) edges, 2 texels (1
    world px) wide, fainter on the other edges, inside the dark outline;
    plus a little more saturation, so a dark turret keeps a bright
    bronze silhouette."""
    im = punch(im, sat)
    a = np.asarray(im).astype(np.float32)
    solid = a[..., 3] > 240
    def edge(dy, dx):
        return solid & ~np.roll(np.roll(solid, dy, 0), dx, 1)
    lit = edge(1, 1) | edge(2, 2) | edge(2, 0) | edge(0, 2)
    other = edge(-1, -1) | edge(-1, 0) | edge(0, -1)
    w = np.where(lit, 0.6, np.where(other, 0.2, 0.0))
    a[..., :3] = a[..., :3] * (1 - w[..., None]) + np.array(color, np.float32) * w[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def compose(name, raw, orig, cache, marker=False):
    """Paste COMPOSE parts over a turret's raw cut-out and its original.
    With `marker`, the parts are pasted solid magenta (to find them in the
    processed sprite, see brass_trim)."""
    raw, orig = raw.copy(), orig.copy()
    for pick, box, (cx, cy), sc in COMPOSE.get(name, []):
        part = cut(None, cache, pick).crop(box)
        rgb = original(None, pick).crop(box)
        if marker:
            mag = Image.new("RGB", part.size, (255, 0, 255))
            rgb = mag
            part = Image.merge("RGBA", (*mag.split(), part.getchannel("A")))
        if sc != 1.0:
            size = (round(part.width * sc), round(part.height * sc))
            part, rgb = part.resize(size, Image.LANCZOS), rgb.resize(size, Image.LANCZOS)
        at = (int(cx - part.width / 2), int(cy - part.height / 2))
        raw.alpha_composite(part, at)
        # The original has no alpha: only the part's solid pixels go in.
        orig.paste(rgb, at, part.getchannel("A").point(lambda v: 255 if v > 128 else 0))
    return raw, orig


def brass_trim(img, marked, dark=(70, 44, 14), mid=(199, 154, 62), hi=(240, 201, 106)):
    """The COMPOSE parts of a processed turret (found where the magenta
    `marked` run differs), repainted brass by their value: #C79A3E body,
    #F0C96A lit ribs, a dark brown in the grooves. Everything else is
    clear. The game lays this over the turret after its steel recolour,
    so the part keeps its brass (the Gun L2 ammo drum)."""
    a = np.asarray(img).astype(np.float32)
    b = np.asarray(marked).astype(np.float32)
    m = (b[..., 0] - b[..., 1] > 120) & (b[..., 2] - b[..., 1] > 120)
    m = ndimage.binary_opening(m, iterations=1)
    v = a[..., :3].max(-1) / 255.0
    lo, hi_v = np.percentile(v[m], 5), np.percentile(v[m], 95)
    t = np.clip((v - lo) / max(hi_v - lo, 1e-3), 0, 1)[..., None]
    d, md, h = (np.array(c, np.float32) for c in (dark, mid, hi))
    col = np.where(t < 0.5, d + (md - d) * (t / 0.5), md + (h - md) * ((t - 0.5) / 0.5))
    out = np.zeros_like(a)
    out[..., :3] = col
    out[..., 3] = np.where(m, a[..., 3], 0)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def barrel_tone(im, dark=(27, 34, 48), mid=(154, 164, 176), hi=(214, 222, 230), brake=4):
    """Repaint the barrel (the art points up, centred on its mount) as a
    light steel rod: #9AA4B0 body, a #D6DEE6 highlight down its lit
    (left) side, its right side shaded and a #1B2230 edge each side, from
    the muzzle down over the dome to the breech; the muzzle (its top
    tenth) is then widened by `brake` texels each side, a brake block."""
    cx, cy, r_in = mount(im)
    a = np.asarray(im).astype(np.float32)
    solid = a[..., 3] > 128
    count = solid.sum(1)
    edge = int(cy)
    while edge > 0 and count[edge] > r_in * 0.55:
        edge -= 1
    top = int(np.nonzero(solid.any(1))[0][0])
    if edge - top < 6:
        return im
    # The barrel's columns, from its thin middle.
    mid_row = (top + edge) // 2
    cols = np.nonzero(solid[mid_row - 2:mid_row + 3].all(0))[0]
    x0, x1 = int(cols[0]), int(cols[-1]) + 1
    bottom = int(cy - r_in * 0.35)
    d, m, h = (np.array(c, np.float32) for c in (dark, mid, hi))
    width = x1 - x0
    for i, x in enumerate(range(x0, x1)):
        u = (i + 0.5) / width
        if i == 0 or i == width - 1:
            col = d
        elif u < 0.4:
            col = h
        elif u < 0.75:
            col = m
        else:
            col = m * 0.72 + d * 0.28
        rows = slice(top, bottom)
        sel = solid[rows, x]
        a[rows, x, :3] = np.where(sel[:, None], col, a[rows, x, :3])
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    n = max(4, int((edge - top) * 0.1))
    cols = np.nonzero(solid[top:top + n].any(0))[0]
    m0, m1 = int(cols[0]), int(cols[-1]) + 1
    block = out.crop((m0, top, m1, top + n)).resize((m1 - m0 + brake * 2, n), Image.BICUBIC)
    out.alpha_composite(block, (m0 - brake, top))
    return out


def bands(im, at=(0.52, 0.9), dark=(48, 24, 8), mid=(206, 126, 34), hi=(255, 204, 96), grow=2):
    """Two reinforcing hoops round the barrel (the art points up, centred
    on its mount): at each fraction of the barrel's length from the muzzle,
    a 5-texel brass band (#CE7E22 body, #FFCC60 lit left side, shaded
    right, like a cylinder) with a dark edge above and below, `grow` texels wider than the barrel each side."""
    cx, cy, r_in = mount(im)
    a = np.asarray(im).astype(np.float32)
    solid = a[..., 3] > 128
    count = solid.sum(1)
    top = int(np.nonzero(solid.any(1))[0][0])
    # The barrel ends where the rows grow past 1.4x its width (the plate).
    w0 = np.median(count[top + 6:top + 20])
    edge = top + 6
    while edge < cy and count[edge] <= w0 * 1.4:
        edge += 1
    if edge - top < 12:
        return im
    d, m, h = (np.array(c, np.float32) for c in (dark, mid, hi))
    for f in at:
        y = int(top + (edge - top) * f)
        cols = np.nonzero(solid[y])[0]
        x0, x1 = int(cols[0]) - grow, int(cols[-1]) + 1 + grow
        for dy in range(-3, 4):
            for i, x in enumerate(range(x0, x1)):
                u = (i + 0.5) / (x1 - x0)
                if abs(dy) == 3 or i == 0 or i == x1 - x0 - 1:
                    col = d
                else:
                    # Lit up-left: bright at u 0.3, down to shade at the right.
                    lit = np.clip(1.0 - abs(u - 0.3) / 0.45, 0.0, 1.0)
                    col = m * (0.72 + 0.28 * lit) + (h - m) * lit
                    if dy == -2:
                        col = col * 1.08
                a[y + dy, x, :3] = col
                a[y + dy, x, 3] = 255.0
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def rehue(im, hue, lo=165.0, hi=215.0):
    """Turn the cyan glow (hues lo..hi with colour in them) to `hue`: the
    lit parts (value over about 0.5) become a clean, brighter amber; the
    dark teal steel round them goes neutral gunmetal, not brown."""
    al = im.getchannel("A")
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.float32)
    h, s, v = hsv[..., 0] * 360.0 / 255.0, hsv[..., 1] / 255.0, hsv[..., 2] / 255.0
    w = np.clip(1.0 - np.maximum(0.0, np.maximum(lo - h, h - hi)) / 15.0, 0, 1) * np.clip((s - 0.12) / 0.15, 0, 1)
    lit = np.clip((v - 0.42) / 0.2, 0, 1)
    out = hsv.copy()
    out[..., 0] = np.where(w > 0, hue * 255.0 / 360.0, hsv[..., 0])
    # Lit: saturation at least 0.75 and a brighter value. Dark: grey steel.
    sat_lit = np.maximum(hsv[..., 1], 255.0 * 0.75)
    sat_dark = hsv[..., 1] * 0.2
    out[..., 1] = sat_lit * lit + sat_dark * (1 - lit)
    # Lit: lifted toward value 0.95 (a bright #FFB040 amber, not copper).
    out[..., 2] = np.clip(np.maximum(hsv[..., 2] * (1.0 + 0.25 * lit), 255.0 * 0.95 * lit ** 0.7), 0, 255)
    src = np.asarray(im.convert("RGB")).astype(np.float32)
    dst = np.asarray(Image.fromarray(out.astype(np.uint8), "HSV").convert("RGB")).astype(np.float32)
    res = Image.fromarray((src + (dst - src) * w[..., None]).astype(np.uint8), "RGB").convert("RGBA")
    res.putalpha(al)
    return res


def turret(raw, face, orig, rim=False, stretch=None, body=False, tone=False, centre=0.0):
    mount.body = body
    turret.tone = tone
    turret.centre = centre
    try:
        return _turret(raw, face, orig, rim, stretch)
    finally:
        mount.body = False


def _turret(raw, face, orig, rim, stretch):
    im = clean(raw, orig)
    # Rotate about the mount centre (pad first so nothing is clipped).
    side = int(max(im.size) * 1.5)
    big = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    big.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    im = big
    if face == "auto":
        face = barrel_angle(im)
    elif face == "axis":
        face = barrel_axis(im)
    turn = face
    if face:
        cx, cy, _ = mount(im)
        im = im.rotate(face, Image.BICUBIC, expand=False, center=(cx, cy))
    if stretch:
        im = stretch_barrel(im, stretch)
    cx, cy, r_in = mount(im)
    shift = 0.0
    if turret.centre:
        bx = barrel_x(im, cy)
        shift = (bx - cx) * turret.centre if bx is not None else 0.0
        cx = int(round(cx + shift))
    ys, xs = np.nonzero(np.asarray(im.getchannel("A")) > 16)
    reach = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2).max() + 2
    box = (int(cx - reach), int(cy - reach), int(cx + reach), int(cy + reach))
    im = im.crop(box)
    # Bake at TURRET_REACH world px (the most the game draws it), at PX.
    scale = TURRET_REACH * PX / reach
    turret.info = "turn %.0f  mount/reach %.2f" % (turn, r_in / reach)
    if shift:
        turret.info += "  pivot to barrel %+.1f px" % (shift * scale / PX)
    # Pad so the outline has room, then a crisp dark rim round the turret:
    # it lifts it off the stone pad, which is close in color.
    out = fit(im, scale)
    pad = 4
    big = Image.new("RGBA", (out.width + pad * 2, out.height + pad * 2), (0, 0, 0, 0))
    big.paste(out, (pad, pad))
    big = punch(big, 1.12, 1.08, 1.12)
    if turret.tone:
        big = barrel_tone(big)
    if rim:
        big = rim_light(big, r_in * scale)
    out = outline(big, 2.2)
    return out, (reach * scale + pad) / PX


def round_item(raw, world, orig):
    im = clean(raw, orig)
    im = im.crop(bbox(im))
    scale = world * PX / max(im.size)
    return square(fit(im, scale))


def decor(raw, content):
    im = clean(raw)
    im = im.crop(bbox(im))
    t = fit(im, content / max(im.size))
    return square(t, 128)


def flatten(a, sigma):
    """Remove large-scale lighting: divide by a blurred copy, keep the mean."""
    low = np.stack([ndimage.gaussian_filter(a[..., i], sigma, mode="wrap") for i in range(3)], -1)
    mean = a.reshape(-1, 3).mean(0)
    return np.clip(a / np.maximum(low, 1.0) * mean, 0, 255)


def seamless(a, rng):
    """Half-offset the tile, then cover the offset's seam cross with the
    untouched centre of the original along a wavy, feathered cut."""
    n = a.shape[0]
    rolled = np.roll(a, (n // 2, n // 2), (0, 1))
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    noise = ndimage.gaussian_filter(rng.standard_normal((n, n)), n / 24, mode="wrap")
    noise = noise / np.abs(noise).max()
    band = n * 0.16
    dx = np.abs(xx - n / 2) + noise * band * 0.6
    dy = np.abs(yy - n / 2) + np.roll(noise, n // 3, 1) * band * 0.6
    d = np.minimum(dx, dy)
    m = np.clip((band - d) / (n * 0.04), 0.0, 1.0)
    # Near the tile borders the original itself doesn't tile: fade the
    # cover out there (the crossing points of the two seams).
    border = np.minimum(np.minimum(xx, n - 1 - xx), np.minimum(yy, n - 1 - yy))
    m *= np.clip((border - n * 0.06) / (n * 0.08), 0.0, 1.0)
    return rolled * (1 - m[..., None]) + a * m[..., None]


def deblotch(a, thr=12.0, grain=1.0):
    """Take the lawn's low-frequency layer out: every blotch (pebbles,
    tufts, stains: anything off the local median by more than `thr`) is
    masked and filled from the grass round it, the broad mid tones that are
    left are flattened, and a fine wrap-around grain is laid on top so it
    still reads as grass. Tileable (everything wraps)."""
    def blur(x, s):
        return np.stack([ndimage.gaussian_filter(x[..., i], s, mode="wrap") for i in range(3)], -1)
    bg = np.stack([ndimage.median_filter(a[..., i], size=101, mode="wrap") for i in range(3)], -1)
    hole = ndimage.binary_dilation(np.abs(a - bg).sum(-1) > thr, iterations=4)
    a = a.copy()
    # Fill the holes from ever wider rings of grass (normalised convolution).
    for s in [3, 6, 12, 24, 48]:
        if not hole.any():
            break
        keep = (~hole).astype(np.float32)
        den = ndimage.gaussian_filter(keep, s, mode="wrap")
        fill = blur(a * keep[..., None], s) / np.maximum(den, 1e-4)[..., None]
        done = hole & (den > 0.05)
        a[done] = fill[done]
        hole &= ~done
    lo, mid = blur(a, 40), blur(a, 3)
    a = lo + (mid - lo) * 0.35 + (a - mid)
    rng = np.random.default_rng(3)
    for sigma, amp in [(0.8, 1.0), (2.2, 0.6)]:
        n = ndimage.gaussian_filter(rng.standard_normal(a.shape[:2]), sigma, mode="wrap")
        a += (n / n.std())[..., None] * np.array([3.0, 4.0, 2.0]) * amp * grain
    return a


def texture(raw_dir, name, size, kind, src=None, calm=None, deblot=False):
    if src is None:
        raw_dir, name, _ = where(name)
        src = os.path.join(raw_dir, name + ".png")
    im = Image.open(src).convert("RGB")
    # The art has a painted vignette/border of rocks: use the calmer centre.
    w = im.width
    c = int(w * 0.07)
    im = im.crop((c, c, w - c, w - c)).resize((size, size), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32)
    a = flatten(a, size / 6)
    a = seamless(a, np.random.default_rng(7))
    mean = a.reshape(-1, 3).mean(0)
    # Calm it a little so towers and troops stay the most contrasty thing.
    if calm is None:
        calm = {"grass": 0.72, "dirt": 0.7, "water": 0.8}[kind]
    a = mean + (a - mean) * calm
    if deblot:
        a = deblotch(a)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def main():
    import argparse
    ap = argparse.ArgumentParser(description="Process the raw painted art set.")
    ap.add_argument("raw")
    ap.add_argument("out", nargs="?")
    ap.add_argument("cache", nargs="?", default="/tmp/painted_cut")
    ap.add_argument("--raw2", default="/root/painted2/td_painted2", help="second painted set (v2: picks)")
    ap.add_argument("--raw3", default="/root/painted3/td_painted3", help="third painted set (v3: picks, the Gun)")
    ap.add_argument("--raw4", default="/root/painted4/td_painted4", help="fourth painted set (v4: picks, the lawn)")
    ap.add_argument("--raw5", default="/root/painted5/td_painted5", help="fifth painted set (v5: picks)")
    ap.add_argument("--raw6", default="/root/painted6/td_painted6", help="sixth painted set (v6: monsters)")
    ap.add_argument("--foe", action="append", default=[],
                    help="NAME=PICK[@FACE]: a unit's red copy from its own painting (see FOE_UNITS)")
    ap.add_argument("--only", default="", help="comma list of outputs to remake")
    ap.add_argument("--grass", default=None, help="lawn image to use instead of the raw pick")
    ap.add_argument("--grass-calm", type=float, default=None, help="lawn contrast kept (0..1)")
    ap.add_argument("--grass-deblotch", type=int, default=LAWN_DEBLOTCH,
                    help="1: take the lawn's blotches / low-frequency layer out (see deblotch), 0: keep the paint")
    args = ap.parse_args()
    raw, cache = args.raw, args.cache
    RAW["v1"], RAW["v2"], RAW["v3"], RAW["v4"] = raw, args.raw2, args.raw3, args.raw4
    RAW["v5"] = args.raw5
    RAW["v6"] = args.raw6
    foe_units = dict(FOE_UNITS)
    for spec in args.foe:
        name, _, pick = spec.partition("=")
        pick, _, face = pick.partition("@")
        foe_units[name] = (pick, float(face) if face else UNITS[name][1])
    here = os.path.dirname(os.path.abspath(__file__))
    out = args.out or os.path.join(here, "..", "assets", "sprites")
    only = set(filter(None, args.only.split(",")))
    want = lambda name: not only or name in only
    os.makedirs(out, exist_ok=True)
    report = []

    def rim(img, tune):
        if tune.get("outline"):
            pad = int(np.ceil(tune["outline"])) + 1
            img = outline(square(img, max(img.size) + pad * 2), tune["outline"], (20, 22, 28), 0.8)
        return img

    def save(img, name, team, foe_img=None):
        tune = TEAM_TUNE.get(name, {})
        img = rim(img, tune)
        if team:
            you = to_you(img, **tune["you"]) if "you" in tune else img
            you.save(os.path.join(out, name + "_you.png"), optimize=True)
            # A unit with its own red painting keeps it as painted.
            foe = rim(foe_img, tune) if foe_img is not None else to_foe(img, **tune.get("foe", {}))
            foe.save(os.path.join(out, name + "_foe.png"), optimize=True)
        else:
            img.save(os.path.join(out, name + ".png"), optimize=True)
        report.append("%-14s %dx%d" % (name, img.width, img.height))

    for name, (src, face, world) in UNITS.items():
        if want(name):
            foe = None
            if name in foe_units:
                fsrc, fface = foe_units[name]
                foe = unit(cut(raw, cache, fsrc), fface, world)
            save(unit(cut(raw, cache, src), face, world), name, True, foe)
            if foe is not None:
                report[-1] += "  foe: own painting %s" % foe_units[name][0]
    for name, (src, face, world) in MONSTERS.items():
        if want(name) and os.path.isdir(RAW["v6"]):
            save(unit(cut(raw, cache, src), face, world), name, False)
    for name, (src, face) in TURRETS.items():
        if want(name):
            craw, corig = compose(name, cut(raw, cache, src), original(raw, src), cache)
            img, reach = turret(craw, face, corig, name in RIM_LIGHT,
                                STRETCH.get(name), name in BODY_CENTRE, name in BARREL_TONE,
                                BARREL_CENTRE.get(name, 0.0))
            if name in LIFT:
                img = lift(img, *LIFT[name])
            if name in CALM:
                img = calm_detail(img, *CALM[name])
            if name in WARM_RIM:
                img = warm_rim(img)
            if name in REHUE:
                img = rehue(img, REHUE[name])
            if name in BANDS:
                img = bands(img)
            if name in SILVER:
                img = silver(img)
            save(img, name, False)
            if name in BRASS_TRIM:
                mraw, morig = compose(name, cut(raw, cache, src), original(raw, src), cache, True)
                marked, _ = turret(mraw, face, morig, name in RIM_LIGHT,
                                   STRETCH.get(name), name in BODY_CENTRE, name in BARREL_TONE,
                                   BARREL_CENTRE.get(name, 0.0))
                brass_trim(img, marked).save(os.path.join(out, name + "_trim.png"), optimize=True)
            report[-1] += "  reach %.1f  %s" % (reach, turret.info)
    for name, (src, world) in ROUND.items():
        if not want(name):
            continue
        img = round_item(cut(raw, cache, src), world, original(raw, src))
        if name == "tower_base":
            # A paler, cooler stone than the bronze turrets that sit on it.
            img = punch(img, 0.55, 1.12, 0.9)
        save(img, name, name in TEAM_ITEMS)
    for name, (src, content) in DECOR.items():
        if want(name):
            img = decor(cut(raw, cache, src), content)
            if name in DECOR_SAT:
                img = punch(img, DECOR_SAT[name])
            save(img, name, False)
    for name, (src, size) in TEXTURES.items():
        if not want(name):
            continue
        kind = name.split("_")[1]
        img = texture(raw, src, size, kind, args.grass if kind == "grass" else None,
                      args.grass_calm if kind == "grass" else None,
                      kind == "grass" and bool(args.grass_deblotch))
        img.save(os.path.join(out, name + ".jpg"), quality=88, optimize=True)
        report.append("%-14s %dx%d" % (name, size, size))
    print("\n".join(report))


if __name__ == "__main__":
    main()
