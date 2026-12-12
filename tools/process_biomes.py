"""Turn the raw biome art set (td_painted7, made with FLUX.1 schnell for
this game, see CREDITS.md and td_overhaul.py in the art notes) into the
biome sprites and textures, plus the per-level tower bases.

    python3 -I tools/process_biomes.py RAW7_DIR [CUT_CACHE]

Writes assets/sprites/biomes/BIOME/{ground_grass,ground_dirt,ground_water}.jpg,
BIOME/{tree_big,tree_small,tree_round,bush,rock}.png, the small ground props
(BIOME/NAME.png), BIOME/meta.json (texture mean colors, read by
scripts/biomes.gd) and assets/sprites/tower_base_l1..l3.png.
Uses tools/process_painted.py for the cut-out, cleanup and seamless steps.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import process_painted as pp  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "sprites", "biomes")

# Texture picks: output -> (raw subject_seed, size, calm).
TEXTURES = {
    "meadow/ground_dirt": ("meadow_path_s1", 512, 0.55),
    "autumn/ground_grass": ("autumn_ground_s2", 512, 0.8),
    "autumn/ground_dirt": ("autumn_path_s2", 512, 0.75),
    "winter/ground_grass": ("winter_ground_s2", 512, 0.85),
    "winter/ground_dirt": ("winter_path_s2", 512, 0.4),
    "winter/ground_water": ("winter_water_s2", 256, 0.85),
    "desert/ground_grass": ("desert_ground_s2", 512, 0.8),
    "desert/ground_dirt": ("desert_path_s3", 512, 0.75),
    "volcanic/ground_grass": ("volcanic_ground_s2", 512, 0.8),
    "volcanic/ground_dirt": ("volcanic_path_s1", 512, 0.8),
    "volcanic/ground_water": ("volcanic_water_s2", 256, 0.95),
}
# Decor and props: output -> (raw subject_seed, content px in the 128px square).
DECOR = {}
_SEEDS = {
    "autumn": {"tree_big": 4, "tree_small": 4, "tree_round": 4, "bush": 3, "rock": 3},
    "winter": {"tree_big": 2, "tree_small": 3, "tree_round": 2, "bush": 3, "rock": 2},
    "desert": {"tree_big": 2, "tree_small": 3, "tree_round": 2, "bush": 3, "rock": 3},
    "volcanic": {"tree_big": 3, "tree_small": 2, "tree_round": 3, "bush": 3, "rock": 2},
}
_CONTENT = {"tree_big": 128, "tree_round": 124, "tree_small": 64, "bush": 104, "rock": 100}
for b, seeds in _SEEDS.items():
    for kind, seed in seeds.items():
        DECOR[f"{b}/{kind}"] = (f"{b}_{kind}_s{seed}", _CONTENT[kind])
PROPS = {
    "meadow": ["flowers_s3", "mushrooms_s2", "stump_s3"],
    "autumn": ["mushrooms_s3", "leaves_s3", "log_s3"],
    "winter": ["drift_s2", "crystals_s2", "berries_s3"],
    "desert": ["skull_s3", "cactus_s3", "pot_s3"],
    "volcanic": ["vent_s2", "flowers_s2", "bones_s3"],
}
BASES = {"tower_base_l1": "base_l1_s3", "tower_base_l2": "base_l2_s5", "tower_base_l3": "base_l3_s5"}
BASE_WORLD = 46.0


def pick_env(table):
    """PICK_name=subject_sN overrides from the environment (quick trials)."""
    for k in list(table):
        v = os.environ.get("PICK_" + k.replace("/", "_"))
        if v:
            table[k] = (v,) + tuple(table[k][1:]) if isinstance(table[k], tuple) else v


def main():
    raw = sys.argv[1]
    cache = sys.argv[2] if len(sys.argv) > 2 else "/tmp/biome_cut"
    pp.RAW["v1"] = raw
    only = set(filter(None, os.environ.get("ONLY", "").split(",")))
    want = lambda n: not only or any(o in n for o in only)
    pick_env(TEXTURES)
    pick_env(DECOR)
    pick_env(BASES)
    means = {}
    for name, (src, size, calm) in TEXTURES.items():
        if not want(name):
            continue
        kind = name.split("_")[-1]
        img = pp.texture(raw, src, size, {"grass": "grass", "dirt": "dirt", "water": "water"}[kind], calm=calm)
        path = os.path.join(OUT, name + ".jpg")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        img.save(path, quality=88, optimize=True)
        means[name] = (np.asarray(img).reshape(-1, 3).mean(0) / 255.0).round(4).tolist()
        print("texture", name, src, means[name])
    for name, (src, content) in DECOR.items():
        if want(name):
            img = pp.decor(pp.cut(raw, cache, src), content)
            img.save(os.path.join(OUT, name + ".png"), optimize=True)
            print("decor", name, src)
    for biome, picks in PROPS.items():
        for src in picks:
            name = f"{biome}/{src.rsplit('_s', 1)[0]}"
            if want(name):
                img = pp.decor(pp.cut(raw, cache, f"{biome}_{src}"), 96)
                img.save(os.path.join(OUT, name + ".png"), optimize=True)
                print("prop", name)
    for name, src in BASES.items():
        if want(name):
            img = pp.round_item(pp.cut(raw, cache, src), BASE_WORLD, pp.original(raw, src))
            img.save(os.path.join(HERE, "..", "assets", "sprites", name + ".png"), optimize=True)
            print("base", name, src, img.size)
    # Mean colors for the ground shader (merged into each biome's meta.json).
    for biome in PROPS:
        path = os.path.join(OUT, biome, "meta.json")
        meta = json.load(open(path)) if os.path.exists(path) else {}
        for name, m in means.items():
            if name.startswith(biome + "/"):
                meta[name.split("/")[1] + "_mean"] = m
        os.makedirs(os.path.dirname(path), exist_ok=True)
        json.dump(meta, open(path, "w"), indent=1)


if __name__ == "__main__":
    main()


def hq_variants():
    """Each biome's keeps: the painted grass skirt round the keep recolored
    to that biome's ground (green-dominant pixels only, shading kept)."""
    ground = {"autumn": (0.40, 0.36, 0.17), "winter": (0.86, 0.9, 0.95), "desert": (0.86, 0.72, 0.48),
              "volcanic": (0.30, 0.27, 0.26)}
    for team in ["you", "foe"]:
        src = Image.open(os.path.join(HERE, "..", "assets", "sprites", f"hq_{team}.png")).convert("RGBA")
        a = np.asarray(src).astype(np.float32) / 255.0
        rgb = a[..., :3]
        r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        hsv = np.asarray(src.convert("RGB").convert("HSV")).astype(np.float32)
        hue = hsv[..., 0] * 360.0 / 255.0
        sat = hsv[..., 1] / 255.0
        # Grass and moss: yellow-green to green hues (the blue flag and the
        # red banner stay as they are).
        green = np.clip((hue - 45.0) / 12.0, 0, 1) * np.clip((165.0 - hue) / 12.0, 0, 1) * np.clip((sat - 0.12) / 0.1, 0, 1)
        lum = rgb @ np.array([0.299, 0.587, 0.114])
        for biome, col in ground.items():
            target = np.array(col)[None, None, :] * (lum / 0.45)[..., None]
            out = rgb * (1 - green[..., None]) + np.clip(target, 0, 1) * green[..., None]
            img = np.dstack([out, a[..., 3:]]) * 255
            Image.fromarray(img.astype(np.uint8), "RGBA").save(os.path.join(OUT, biome, f"hq_{team}.png"),
                                                                optimize=True)
            print("keep", biome, team)


if __name__ == "__main__" and os.environ.get("HQ"):
    hq_variants()
