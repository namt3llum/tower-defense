class_name Biomes
## The place each map is set in: its light, sky, land, water, plants and
## what drifts through the air. Visual only. Map index -> ORDER[index].
## Plant and rock models are named <biome>_tree_a, <biome>_rock_b and so on.

const ORDER := ["meadow", "autumn", "winter", "desert", "volcanic"]

const DATA := {
	"meadow": {
		"title": "Green frontier",
		"sun": Color("ffe9c9"), "sun_e": 1.35, "sun_dir": Vector3(-47, -42, 0),
		"sky": Color("6f9fd0"), "horizon": Color("e6dcc6"), "ambient": 0.42, "haze": Color("b9c9c4"),
		"ground": Color(0.92, 0.8, 0.66), "road": Color(1, 1, 1), "rough": 0.92, "bank": Color("5a4a34"), "seam": Color(0, 0, 0),
		"dust": Color("a08a66"), "water": 0, "shallow": Color("3f8079"), "deep": Color("0b2f3c"),
		"grass": [Color("7f9448"), Color("93a650"), Color("a9b862"), Color("b8b26e")], "grass_n": 1.0, "grass_h": 1.0,
		"flowers": [Color("f4efe2"), Color("f2c640"), Color("c287e8")], "air": "pollen", "cloud": 0.36,
		"mix": ["tree_a", "tree_b", "pine", "pine", "tree_a", "bush", "rock_a"],
	},
	"autumn": {
		"title": "Amber valley",
		"sun": Color("ffd2a0"), "sun_e": 1.4, "sun_dir": Vector3(-36, -48, 0),
		"sky": Color("8fa3bd"), "horizon": Color("f2cfa0"), "ambient": 0.4, "haze": Color("d8b890"),
		"ground": Color(0.92, 0.84, 0.74), "road": Color(0.92, 0.92, 0.95), "rough": 0.92, "bank": Color("4a3826"), "seam": Color(0, 0, 0),
		"dust": Color("8a7050"), "water": 0, "shallow": Color("5b8a7a"), "deep": Color("143640"),
		"grass": [Color("a39a4c"), Color("b5a358"), Color("c0964f"), Color("949048")], "grass_n": 0.85, "grass_h": 1.0,
		"flowers": [Color("c4611d"), Color("d98a26"), Color("a8401c")], "air": "leaves", "cloud": 0.34,
		"mix": ["tree_a", "tree_b", "tree_a", "pine", "tree_b", "bush", "rock_a"],
	},
	"winter": {
		"title": "Frozen pass",
		"sun": Color("ffe6cf"), "sun_e": 1.05, "sun_dir": Vector3(-34, -40, 0),
		"sky": Color("7fa6d6"), "horizon": Color("d5e2f0"), "ambient": 0.42, "haze": Color("c4d6e8"),
		"ground": Color(0.6, 0.655, 0.75), "road": Color(0.62, 0.66, 0.74), "rough": 0.7, "bank": Color("7f8d9e"), "seam": Color(0, 0, 0),
		"dust": Color("dfe8f2"), "water": 1, "shallow": Color("a5d4ec"), "deep": Color("3d7fa8"),
		"grass": [Color("9aa394"), Color("b8bfae"), Color("d8e0e0")], "grass_n": 0.12, "grass_h": 0.8,
		"flowers": [], "air": "snow", "cloud": 0.22,
		"mix": ["tree_a", "pine", "tree_a", "tree_b", "pine", "bush", "rock_a", "crystal"],
	},
	"desert": {
		"title": "Red canyon",
		"sun": Color("fff0d2"), "sun_e": 1.1, "sun_dir": Vector3(-52, -38, 0),
		"sky": Color("6fa6cf"), "horizon": Color("f0d9b0"), "ambient": 0.4, "haze": Color("e8cfa6"),
		"ground": Color(0.76, 0.58, 0.44), "road": Color(0.74, 0.6, 0.48), "rough": 0.95, "bank": Color("8f6d45"), "seam": Color(0, 0, 0),
		"dust": Color("d6b07c"), "water": 0, "shallow": Color("5cc4b4"), "deep": Color("0f5f6c"),
		"grass": [Color("a59a50"), Color("b8a860"), Color("8f8a48")], "grass_n": 0.16, "grass_h": 0.9,
		"flowers": [], "air": "sand", "cloud": 0.22,
		"mix": ["tree_a", "tree_b", "pine", "bush", "bush", "rock_a", "rock_b"],
	},
	"volcanic": {
		"title": "Ember fields",
		"sun": Color("ffd2b8"), "sun_e": 1.5, "sun_dir": Vector3(-40, -44, 0),
		"sky": Color("4a4654"), "horizon": Color("9a7a72"), "ambient": 0.7, "haze": Color("6a4438"),
		"ground": Color(1.0, 1.05, 1.12), "road": Color(1.25, 1.2, 1.2), "rough": 0.85, "bank": Color("231a18"), "seam": Color(0.55, 0.1, 0.015),
		"dust": Color("6a5c54"), "water": 2, "shallow": Color("ff7a1e"), "deep": Color("3a0a04"),
		"grass": [Color("5a4a38"), Color("6e5a40")], "grass_n": 0.08, "grass_h": 0.8,
		"flowers": [], "air": "embers", "cloud": 0.3,
		"mix": ["tree_a", "tree_b", "pine", "bush", "rock_a", "rock_b"],
	},
}


static func name_for(map_index: int) -> String:
	return ORDER[map_index % ORDER.size()]
