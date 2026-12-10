"""Turn the raw painted art set into the game's battlefield sprites and
ground textures.

The raw set is 1024x1024 PNGs on white, named SUBJECT_sSEED.png (generated
with FLUX.1 schnell for this game, see CREDITS.md). It stays out of the
repo; this script reads it and writes only the processed assets.

    python3 -I tools/process_painted.py RAW_DIR [OUT_DIR] [CUT_CACHE]
        [--only NAME,NAME] [--grass FILE] [--grass-calm K]

OUT_DIR defaults to assets/sprites next to this script, CUT_CACHE (rembg
cut-outs, slow to make) to /tmp/painted_cut. --only remakes just the named
outputs (e.g. hq,troop_brute,ground_grass). --grass takes the lawn from any
square image instead of the raw set's pick (a calmer lawn can be dropped in
without renaming it), and --grass-calm sets how much of its contrast is
kept (default 0.72). The game shader flattens the lawn further; its knobs
are lawn_contrast / lawn_flat in assets/shaders/ground.gdshader.

Steps:
  * Background removal with rembg ("isnet-general-use"), then the alpha is
    cleaned: faint pixels (the baked soft cast shadow) are dropped, stray
    islands removed, and the white background bled into edge pixels is
    taken back out (so no light halo on grass).
  * Each sprite is turned so it faces a fixed way (units face +x, turrets
    face up, as the game rotates them), cropped, and downscaled with
    Lanczos to 2 texels per world pixel (crisp on high-DPI screens).
    The game draws them at a scale of 1 / PX.
  * Team colors: units and the keep are painted with blue accents (player);
    a *_foe copy hue-shifts just the blue pixels to red.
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

PX = 2.0  # Texels per world pixel for every sprite (the game draws at 1/PX: on a
# 1:1 screen that is exactly mip level 1, so sprites stay crisp).

# Picks: raw subject -> output. "face" is where the raw art points
# (degrees, 0 = up, 90 = right); units are turned to face right, turrets
# to face up. "size" is the world size of the longest side (units) or the
# radius of the round swivel plate (turrets).
UNITS = {
    "troop_runner": ("runner_s2", 0, 38),
    "troop_knight": ("knight_s2", 0, 46),
    "troop_medic": ("medic_s3", 0, 40),
    "troop_brute": ("brute_s2", 180, 46),
    "troop_swarm": ("swarm_s2", 0, 26),
}
# Turret: plate radius in world px grows a little per level.
TURRETS = {
    "gun_1": ("gun_l1_s2", 0, 17.0), "gun_2": ("gun_l2_s2", 0, 17.5), "gun_3": ("gun_l3_s2", 0, 17.5),
    "cannon_1": ("cannon_l1_s1", 0, 16.5), "cannon_2": ("cannon_l2_s1", 45, 13.0),
    "cannon_3": ("cannon_l3_s1", 45, 13.5),
    "frost_1": ("frost_l1_s2", 0, 17.0), "frost_2": ("frost_l2_s2", 0, 17.5), "frost_3": ("frost_l3_s2", 0, 18.0),
    "sniper_1": ("sniper_l1_s3", 180, 15.0), "sniper_2": ("sniper_l2_s3", 180, 16.0),
    "sniper_3": ("sniper_l3_s3", 180, 16.5),
}
# Round things: output -> (raw, world diameter of the content).
ROUND = {
    "tower_base": ("tower_base_s3", 39.0),
    "hq": ("hq_s3", 84.0),
}
# Decor keeps the Kenney 128px canvas the game was laid out for: content
# diameter in texels inside a 128 canvas (= 2 x the game's FRAME_R).
DECOR = {
    "tree_big": ("tree_s2", 128), "tree_round": ("tree_s4", 124), "tree_small": ("tree_s1", 64),
    "bush": ("bush_s3", 104), "rock_a": ("rock_s3", 70), "rock_b": ("rock_s2", 100),
    "rock_c": ("rock_s4", 82),
}
TEXTURES = {
    "ground_grass": ("tex_grass_s2", 512),
    "ground_dirt": ("tex_dirt_s2", 512),
    "ground_water": ("tex_water_s2", 256),
}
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
}
# Decor saturation, so bronze towers stand out from bushes and rocks.
DECOR_SAT = {"bush": 0.85}


def original(raw_dir, name):
    return Image.open(os.path.join(raw_dir, name + ".png")).convert("RGB")


def cut(raw_dir, cache, name):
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


def to_foe(im, val=1.12, sat=1.1, min_sat=0.12, hue=None):
    """Blue accents to red: shift only blue-ish hues, keep value and saturation.
    `hue` (degrees) pulls the reds tighter round one clean red."""
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.float32)
    h, w = blue_weight(hsv, min_sat)
    if hue is None:
        nh = (h + w * (358.0 - 215.0 - (h - 215.0) * 0.4)) % 360.0
    else:
        nh = (h + w * (hue + 360.0 - h + (h - 215.0) * 0.15)) % 360.0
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


def turret(raw, face, plate, orig):
    im = clean(raw, orig)
    if face:
        im = im.rotate(face, Image.BICUBIC, expand=False)
    al = np.asarray(im.getchannel("A")) > 128
    # The swivel plate is the biggest round part: its centre is the point
    # deepest inside the shape, and that is what the turret turns around.
    dist = ndimage.distance_transform_edt(al)
    cy, cx = np.unravel_index(np.argmax(dist), dist.shape)
    r_in = dist[cy, cx]
    ys, xs = np.nonzero(np.asarray(im.getchannel("A")) > 16)
    reach = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2).max() + 2
    box = (int(cx - reach), int(cy - reach), int(cx + reach), int(cy + reach))
    im = im.crop(box)
    scale = plate * PX / r_in
    # Pad so the outline has room, then a crisp dark rim round the turret:
    # it lifts it off the stone pad, which is close in color.
    out = fit(im, scale)
    pad = 4
    big = Image.new("RGBA", (out.width + pad * 2, out.height + pad * 2), (0, 0, 0, 0))
    big.paste(out, (pad, pad))
    out = outline(punch(big, 1.12, 1.08, 1.12), 2.2)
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


def texture(raw_dir, name, size, kind, src=None, calm=None):
    im = Image.open(src or os.path.join(raw_dir, name + ".png")).convert("RGB")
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
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def main():
    import argparse
    ap = argparse.ArgumentParser(description="Process the raw painted art set.")
    ap.add_argument("raw")
    ap.add_argument("out", nargs="?")
    ap.add_argument("cache", nargs="?", default="/tmp/painted_cut")
    ap.add_argument("--only", default="", help="comma list of outputs to remake")
    ap.add_argument("--grass", default=None, help="lawn image to use instead of the raw pick")
    ap.add_argument("--grass-calm", type=float, default=None, help="lawn contrast kept (0..1)")
    args = ap.parse_args()
    raw, cache = args.raw, args.cache
    here = os.path.dirname(os.path.abspath(__file__))
    out = args.out or os.path.join(here, "..", "assets", "sprites")
    only = set(filter(None, args.only.split(",")))
    want = lambda name: not only or name in only
    os.makedirs(out, exist_ok=True)
    report = []

    def save(img, name, team):
        tune = TEAM_TUNE.get(name, {})
        if tune.get("outline"):
            pad = int(np.ceil(tune["outline"])) + 1
            img = outline(square(img, max(img.size) + pad * 2), tune["outline"], (20, 22, 28), 0.8)
        if team:
            you = to_you(img, **tune["you"]) if "you" in tune else img
            you.save(os.path.join(out, name + "_you.png"), optimize=True)
            to_foe(img, **tune.get("foe", {})).save(os.path.join(out, name + "_foe.png"), optimize=True)
        else:
            img.save(os.path.join(out, name + ".png"), optimize=True)
        report.append("%-14s %dx%d" % (name, img.width, img.height))

    for name, (src, face, world) in UNITS.items():
        if want(name):
            save(unit(cut(raw, cache, src), face, world), name, True)
    for name, (src, face, plate) in TURRETS.items():
        if want(name):
            img, reach = turret(cut(raw, cache, src), face, plate, original(raw, src))
            save(img, name, False)
            report[-1] += "  reach %.1f" % reach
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
                      args.grass_calm if kind == "grass" else None)
        img.save(os.path.join(out, name + ".jpg"), quality=88, optimize=True)
        report.append("%-14s %dx%d" % (name, size, size))
    print("\n".join(report))


if __name__ == "__main__":
    main()
