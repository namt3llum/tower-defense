class_name Biomes
## Each map has its own biome: lawn, road and river textures, the trees and
## rocks it grows, ground detail, ambient particles and a color grade.
## Visual only. Map index -> ORDER[index % size].
## Texture means (grass_mean, water_mean) are the textures' mean colors
## after the shader's desaturation, measured by tools/process_biomes.py.

const ORDER := ["meadow", "autumn", "winter", "desert", "volcanic"]
const DIR := "res://assets/sprites/biomes/"

const DATA := {
	"meadow": {
		"grass": "res://assets/sprites/ground_grass.jpg", "dirt": "res://assets/sprites/biomes/meadow/ground_dirt.jpg",
		"water": "res://assets/sprites/ground_water.jpg", "water_mode": 0,
		"me_grass": Color(0.31, 0.54, 0.29), "foe_grass": Color(0.455, 0.633, 0.28),
		"grass_mean": Vector3(0.31, 0.667, 0.278), "lawn": [0.42, 0.3, 0.78],
		"water_col": Color(0.24, 0.50, 0.66), "water_mean": Vector3(0.256, 0.721, 0.787),
		"bank": Color(0.42, 0.36, 0.25), "wet_bank": Color(0.184, 0.369, 0.165),
		"dirt_tint": Color(0.86, 1.0, 1.7), "edge": [Color("5e3a1c"), Color("7a5028")], "trodden": Color("3a4f1e"), "scuff": Color("7a5a32"),
		"tuft": [Color("4a7f2a"), Color("5e9a34"), Color("a8d45a")], "flowers": true,
		"decor": "", "props": ["meadow_flowers", "meadow_mushrooms", "meadow_stump"],
		"ground_col": Color("8a6a48"), "grade": Color(1, 1, 1), "frame": Color(1, 1, 1),
	},
	"autumn": {
		"water_mode": 0,
		"me_grass": Color(0.38, 0.39, 0.17), "foe_grass": Color(0.45, 0.41, 0.17),
		"lawn": [0.5, 0.22, 0.8],
		"water_col": Color(0.2, 0.42, 0.5),
		"bank": Color(0.36, 0.27, 0.17), "wet_bank": Color(0.25, 0.25, 0.12),
		"edge": [Color("4a2e16"), Color("63401f")], "trodden": Color("3a2a12"), "scuff": Color("6a4422"),
		"tuft": [Color("5e6a24"), Color("7a7e2c"), Color("d0a640")], "flowers": false,
		"hedge_bed": Color("4a3a1a"), "decor": "autumn", "props": ["autumn_mushrooms", "autumn_leaves", "autumn_log"],
		"ground_col": Color("6b4a2c"), "grade": Color(1.04, 0.98, 0.9), "frame": Color(1, 1, 1),
	},
	"winter": {
		"water_mode": 1,
		"me_grass": Color(0.84, 0.88, 0.94), "foe_grass": Color(0.88, 0.9, 0.93),
		"lawn": [0.75, 0.2, 0.7],
		"water_col": Color(0.62, 0.8, 0.92),
		"bank": Color(0.55, 0.6, 0.68), "wet_bank": Color(0.68, 0.75, 0.85),
		"dirt_tint": Color(0.78, 0.8, 0.86), "edge": [Color("5d6876"), Color("8792a0")], "trodden": Color("8aa0b8"), "scuff": Color("9aa8bc"),
		"tuft": [Color("7d8a7a"), Color("9aa898"), Color("e8f0f4")], "flowers": false,
		"hedge_bed": Color("b8c4d4"), "decor": "winter", "props": ["winter_drift", "winter_crystals", "winter_berries"],
		"ground_col": Color("c9d4e0"), "grade": Color(0.93, 0.97, 1.05), "frame": Color(1, 1, 1),
	},
	"desert": {
		"water_mode": 0,
		"me_grass": Color(0.88, 0.76, 0.54), "foe_grass": Color(0.91, 0.77, 0.52),
		"lawn": [0.6, 0.2, 0.6],
		"water_col": Color(0.2, 0.62, 0.66),
		"bank": Color(0.6, 0.5, 0.32), "wet_bank": Color(0.45, 0.5, 0.25),
		"dirt_tint": Color(0.9, 0.78, 0.68), "edge": [Color("6e4426"), Color("8a5a34")], "trodden": Color("8a6a3a"), "scuff": Color("a07a48"),
		"tuft": [Color("8a8a3a"), Color("a8a050"), Color("e0d080")], "flowers": false,
		"hedge_bed": Color("b08a50"), "decor": "desert", "props": ["desert_skull", "desert_cactus", "desert_pot"],
		"ground_col": Color("c8a46a"), "grade": Color(1.04, 1.0, 0.94), "frame": Color(1, 1, 1),
	},
	"volcanic": {
		"water_mode": 2,
		"me_grass": Color(0.27, 0.25, 0.25), "foe_grass": Color(0.31, 0.27, 0.25),
		"lawn": [0.75, 0.15, 0.6],
		"water_col": Color(1.0, 0.5, 0.15),
		"bank": Color(0.16, 0.13, 0.12), "wet_bank": Color(0.4, 0.16, 0.08),
		"edge": [Color("151214"), Color("2a2426")], "trodden": Color("1a1414"), "scuff": Color("4a2a1a"),
		"tuft": [Color("4a3a2a"), Color("5e4a32"), Color("a08050")], "flowers": false,
		"hedge_bed": Color("1c1818"), "decor": "volcanic", "props": ["volcanic_vent", "volcanic_flowers", "volcanic_bones"],
		"ground_col": Color("4a4242"), "grade": Color(1.05, 0.96, 0.92), "frame": Color(1, 1, 1),
	},
}


static func name_for(map_index: int) -> String:
	return ORDER[map_index % ORDER.size()]


## The biome's settings, with its texture paths filled in.
static func get_biome(name: String) -> Dictionary:
	var b: Dictionary = DATA[name].duplicate()
	if b.decor != "":
		for key in ["grass", "dirt", "water"]:
			if not b.has(key):
				var p := DIR + "%s/ground_%s.jpg" % [name, key]
				b[key] = p if ResourceLoader.exists(p) else DATA.meadow[key]
	var mp := DIR + name + "/meta.json"
	if FileAccess.file_exists(mp):
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(mp))
		if meta.has("ground_grass_mean") and b.decor != "":
			var m: Array = meta.ground_grass_mean
			var lum: float = m[0] * 0.299 + m[1] * 0.587 + m[2] * 0.114
			var sat: float = b.lawn[2]
			b.grass_mean = Vector3(lerpf(lum, m[0], sat), lerpf(lum, m[1], sat), lerpf(lum, m[2], sat))
		if meta.has("ground_water_mean"):
			var w: Array = meta.ground_water_mean
			b.water_mean = Vector3(w[0], w[1], w[2])
	if not b.has("grass_mean"):
		b.grass_mean = DATA.meadow.grass_mean
	if not b.has("water_mean"):
		b.water_mean = DATA.meadow.water_mean
	return b
