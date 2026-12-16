"""Turn the raw semi-realistic 2.5D art set (td_real2: 3/4-view renders on
white, made with FLUX.1 schnell for this game, see CREDITS.md) into the
game's sprites and ground textures.

    python3 -I tools/process_real.py RAW_DIR [CUT_CACHE]

Every standing sprite is cut out (rembg), cleaned, cropped tight and saved
with its feet on the bitmap's bottom edge: the game draws it upright
(main.gd _stand) with that edge on the ground. Sizes are in world px
times PAINT_PX texels (towers and keeps by width, units by their longest
side). Troops and keeps are made blue; their red copies are hue-shifted.
Decor keeps the old 128 texel wide canvas (the game's decor scale ladder
works on it) with the content centred and bottom-aligned.

ONLY=a,b remakes just the outputs whose name contains a or b.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import process_painted as pp  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SPR = os.path.join(HERE, "..", "assets", "sprites")
BIO = os.path.join(SPR, "biomes")
PX = 4.0

# name -> (raw pick, mirror). Mirror flips a render that faces left, so
# every unit faces right (+x) like the game expects.
TOWERS = {
    "gun_1": ("gun_1_s1", False), "gun_2": ("gun_2_s1", False), "gun_3": ("gun_3_s1", False),
    "cannon_1": ("cannon_1_s3", False), "cannon_2": ("cannon_2_s2", False), "cannon_3": ("cannon_3_s2", False),
    "frost_1": ("frost_1_s2", False), "frost_2": ("frost_2_s2", False), "frost_3": ("frost_3_s4", False),
    "sniper_1": ("sniper_1_s4", False), "sniper_2": ("sniper_2_s2", False), "sniper_3": ("sniper_3_s2", False),
}
TOWER_W = 50.0  # World px: a Lv1 tower's drawn width (main.gd LEVEL_STEP grows it)...
TOWER_H = 76.0  # ...and its most height (the tall, narrow Sniper towers).
UNITS = {
    "troop_runner": ("troop_runner_s2", False, 40.0),
    "troop_knight": ("troop_knight_s1", False, 44.0),
    "troop_medic": ("troop_medic_s2", False, 42.0),
    "troop_brute": ("troop_brute_s3", False, 52.0),
    "troop_swarm": ("troop_swarm_s3", False, 46.0),
    "monster_slime": ("monster_slime_s3", False, 32.0),
    "monster_wolf": ("monster_wolf_s3", False, 50.0),
    "monster_beetle": ("monster_beetle_s3", False, 44.0),
    "monster_bat": ("monster_bat_s3", False, 46.0),
    "monster_ogre": ("monster_ogre_s3", False, 62.0),
    "monster_troll": ("monster_troll_s2", False, 68.0),
}
HQ = {"meadow": "hq_meadow_s4", "autumn": "hq_autumn_s4", "winter": "hq_winter_s2",
      "desert": "hq_desert_s4", "volcanic": "hq_volcanic_s2"}
HQ_W = 92.0
HQ_H = 100.0
# Decor: output (relative to assets/sprites) -> (raw pick, content width in the 128 texel canvas).
CONTENT = {"tree_big": 128, "tree_round": 124, "tree_small": 64, "bush": 104, "rock": 100,
           "rock_a": 70, "rock_b": 100, "rock_c": 82, "prop": 96}
# "v3:" picks come from the second raw set (td_real3: the nature-only redo).
DECOR = {
    "tree_big": "meadow_tree_big_s1", "tree_round": "v3:meadow_tree_round_s4", "tree_small": "v3:meadow_tree_small_s2",
    "bush": "v3:meadow_bush_s3", "rock_a": "meadow_rock_a_s3", "rock_b": "meadow_rock_b_s2",
    "rock_c": "meadow_rock_c_s2",
    "biomes/meadow/flowers": "v3:meadow_flowers_s3", "biomes/meadow/mushrooms": "v3:meadow_mushrooms_s3",
    "biomes/meadow/stump": "meadow_stump_s3",
    "biomes/autumn/tree_big": "autumn_tree_big_s1", "biomes/autumn/tree_small": "v3:autumn_tree_small_s3",
    "biomes/autumn/tree_round": "v3:autumn_tree_round_s3", "biomes/autumn/bush": "v3:autumn_bush_s3",
    "biomes/autumn/rock": "autumn_rock_s3", "biomes/autumn/mushrooms": "v3:autumn_mushrooms_s3",
    "biomes/autumn/leaves": "v3:autumn_leaves_s3", "biomes/autumn/log": "autumn_log_s3",
    "biomes/winter/tree_big": "v3:winter_tree_big_s2", "biomes/winter/tree_small": "v3:winter_tree_small_s3",
    "biomes/winter/tree_round": "v3:winter_tree_round_s3", "biomes/winter/bush": "v3:winter_bush_s3",
    "biomes/winter/rock": "winter_rock_s3", "biomes/winter/drift": "v3:winter_drift_s3",
    "biomes/winter/crystals": "v3:winter_crystals_s3", "biomes/winter/berries": "v3:winter_berries_s3",
    "biomes/desert/tree_big": "desert_tree_big_s2", "biomes/desert/tree_small": "v3:desert_tree_small_s3",
    "biomes/desert/tree_round": "desert_tree_round_s1", "biomes/desert/bush": "v3:desert_bush_s3",
    "biomes/desert/rock": "desert_rock_s3", "biomes/desert/skull": "desert_skull_s3",
    "biomes/desert/cactus": "v3:desert_cactus_s3", "biomes/desert/pot": "desert_pot_s2",
    "biomes/volcanic/tree_big": "volcanic_tree_big_s2", "biomes/volcanic/tree_small": "volcanic_tree_small_s2",
    "biomes/volcanic/tree_round": "volcanic_tree_round_s2", "biomes/volcanic/bush": "volcanic_bush_s2",
    "biomes/volcanic/rock": "volcanic_rock_s2", "biomes/volcanic/vent": "v3:volcanic_vent_s3",
    "biomes/volcanic/flowers": "volcanic_flowers_s2", "biomes/volcanic/bones": "volcanic_bones_s2",
}
# Textures: output (relative to assets/sprites) -> (raw pick, size, calm).
TEXTURES = {
    "ground_grass": ("v3:meadow_grass_s2", 512, 0.55), "ground_dirt": ("meadow_dirt_s3", 512, 0.75),
    "biomes/meadow/ground_dirt": ("meadow_dirt_s3", 512, 0.75),
    "biomes/autumn/ground_grass": ("autumn_grass_s2", 512, 0.8), "biomes/autumn/ground_dirt": ("autumn_dirt_s2", 512, 0.75),
    "biomes/winter/ground_grass": ("winter_grass_s1", 512, 0.85),
    "biomes/winter/ground_water": ("winter_water_s2", 256, 0.85),
    "biomes/desert/ground_grass": ("v3:desert_grass_s3", 512, 0.8), "biomes/desert/ground_dirt": ("desert_dirt_s3", 512, 0.75),
    "biomes/volcanic/ground_grass": ("volcanic_grass_s2", 512, 0.8),
    "biomes/volcanic/ground_dirt": ("volcanic_dirt_s4", 512, 0.55),
    "biomes/volcanic/ground_water": ("volcanic_water_s2", 256, 0.95),
}
# Keep only the biggest piece of a cut-out (drops walls and rubble the render put beside it;
# always for the v3 nature renders, which scatter leaves and pebbles round the subject).
LARGEST = {"troop_medic", "desert_tree_big", "volcanic_tree_big", "winter_tree_round"}


def pick_env(table):
    """PICK_name=subject_sN overrides from the environment (quick trials)."""
    for k in list(table):
        v = os.environ.get("PICK_" + k.replace("/", "_"))
        if v:
            table[k] = (v,) + tuple(table[k][1:]) if isinstance(table[k], tuple) else v


# Thin dark branches on white, which rembg fills in: keyed off the white instead.
KEYED = {"volcanic_tree_big", "winter_tree_round"}


def keyed(raw_img):
    """Alpha from how far each pixel is from the white background (soft
    cast shadows, light grey, are dropped), colors un-blended from white."""
    a = np.asarray(raw_img.convert("RGB")).astype(np.float32)
    d = 255.0 - a.min(-1)
    al = np.clip((d - 40.0) / 60.0, 0.0, 1.0)
    safe = np.maximum(al, 0.2)[..., None]
    rgb = np.clip((a - 255.0 * (1.0 - safe)) / safe, 0, 255)
    return Image.fromarray(np.dstack([rgb, al * 255.0]).astype(np.uint8), "RGBA")


def standing(raw, cache, pick, mirror=False):
    """Cut out, clean, crop tight; mirrored if asked."""
    if pick.split(":")[-1].rsplit("_s", 1)[0] in KEYED:
        im = keyed(pp.original(raw, pick))
    else:
        im = pp.clean(pp.cut(raw, cache, pick), pp.original(raw, pick))
    if pick.startswith("v3:") or pick.split(":")[-1] in LARGEST or pick.split(":")[-1].rsplit("_s", 1)[0] in LARGEST:
        im = largest(im)
    im = im.crop(pp.bbox(im, 40))
    if mirror:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    return im


def largest(im):
    from scipy import ndimage
    a = np.asarray(im).copy()
    lab, n = ndimage.label(a[..., 3] > 60)
    if n > 1:
        sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
        keep = ndimage.binary_dilation(lab == (int(np.argmax(sizes)) + 1), iterations=2)
        a[..., 3] = (a[..., 3] * keep).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def pad_bottom(im, side=2, top=2):
    """A little clear margin round the sides and top; the feet stay on the bottom edge."""
    out = Image.new("RGBA", (im.width + side * 2, im.height + top), (0, 0, 0, 0))
    out.paste(im, (side, top))
    return out


def save(im, rel):
    path = os.path.join(SPR, rel + ".png")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)
    print("wrote", rel, im.size)


def main():
    raw = sys.argv[1]
    cache = sys.argv[2] if len(sys.argv) > 2 else "/tmp/real_cut"
    pp.RAW["v1"] = raw
    pp.RAW["v3"] = os.environ.get("RAW3", os.path.join(os.path.dirname(raw.rstrip("/")), "td_real3"))
    only = set(filter(None, os.environ.get("ONLY", "").split(",")))
    want = lambda n: not only or any(o in n for o in only)  # noqa: E731
    for t in (TOWERS, UNITS, DECOR, TEXTURES):
        pick_env(t)
    pick_env(HQ)
    for name, (pick, mirror) in TOWERS.items():
        if want(name):
            im = standing(raw, cache, pick, mirror)
            save(pad_bottom(pp.fit(im, min(TOWER_W * PX / im.width, TOWER_H * PX / im.height))), name)
    for name, (pick, mirror, world) in UNITS.items():
        if not want(name):
            continue
        im = standing(raw, cache, pick, mirror)
        im = pad_bottom(pp.fit(im, world * PX / max(im.size)))
        if name.startswith("troop_"):
            save(pp.to_you(im, hue=215.0, sat=1.15), name + "_you")
            save(pp.to_foe(im, val=1.08, sat=1.15, hue=0.0, rgb_blend=True), name + "_foe")
        else:
            save(im, name)
    for biome, pick in HQ.items():
        if not want("hq_" + biome):
            continue
        im = standing(raw, cache, pick)
        im = pad_bottom(pp.fit(im, min(HQ_W * PX / im.width, HQ_H * PX / im.height)))
        rel = "" if biome == "meadow" else f"biomes/{biome}/"
        save(pp.to_you(im, hue=215.0, sat=1.15), rel + "hq_you")
        save(pp.to_foe(im, val=1.08, sat=1.15, hue=0.0, rgb_blend=True), rel + "hq_foe")
    for name, pick in DECOR.items():
        if not want(name):
            continue
        kind = name.split("/")[-1]
        content = CONTENT.get(kind, CONTENT["prop"])
        im = standing(raw, cache, pick)
        im = pp.fit(im, content / im.width)
        if im.height > 192:  # Very tall (a palm): keep it within 1.5x the canvas.
            im = pp.fit(im, 192 / im.height)
        out = Image.new("RGBA", (128, im.height + 2), (0, 0, 0, 0))
        out.paste(im, ((128 - im.width) // 2, 2))
        save(out, name)
    means = {}
    for name, (pick, size, calm) in TEXTURES.items():
        if not want(name):
            continue
        kind = name.split("_")[-1]
        img = pp.texture(raw, pick, size, kind, calm=calm)
        path = os.path.join(SPR, name + ".jpg")
        img.save(path, quality=88, optimize=True)
        means[name] = (np.asarray(img).reshape(-1, 3).mean(0) / 255.0).round(4).tolist()
        print("texture", name, pick, means[name])
    for biome in ["meadow", "autumn", "winter", "desert", "volcanic"]:
        path = os.path.join(BIO, biome, "meta.json")
        meta = json.load(open(path)) if os.path.exists(path) else {}
        for name, m in means.items():
            b = "meadow" if not name.startswith("biomes/") else name.split("/")[1]
            if b == biome:
                meta[name.split("/")[-1] + "_mean"] = m
        json.dump(meta, open(path, "w"), indent=1)


if __name__ == "__main__":
    main()
