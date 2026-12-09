class_name Maps
## Lane layouts. Each map gives the computer's lane across the top field
## (y between 48 and 340). The player's lane is the same path rotated 180
## degrees, so both sides always face the same challenge.
## decor: trees and rocks [kind, x, y] that block building, mirrored too.

const LIST := [
	{
		"name": "Switchback",
		"points": [
			Vector2(40, 290), Vector2(300, 290), Vector2(300, 100),
			Vector2(640, 100), Vector2(640, 290), Vector2(980, 290),
			Vector2(980, 110), Vector2(1190, 110),
		],
		"decor": [
			["tree_big", 470, 200], ["rock_b", 140, 150], ["tree_small", 820, 180],
			["bush", 1100, 240], ["rock_a", 1220, 300],
		],
	},
	{
		"name": "Zigzag",
		"points": [
			Vector2(40, 110), Vector2(250, 110), Vector2(250, 290),
			Vector2(470, 290), Vector2(470, 110), Vector2(690, 110),
			Vector2(690, 290), Vector2(910, 290), Vector2(910, 110),
			Vector2(1190, 110),
		],
	},
	{
		"name": "Hairpin",
		"points": [
			Vector2(40, 95), Vector2(1110, 95), Vector2(1110, 295),
			Vector2(220, 295),
		],
		"decor": [
			["tree_big", 330, 195], ["tree_small", 700, 180], ["rock_b", 960, 210],
			["bush", 80, 230], ["rock_a", 520, 215],
		],
	},
]


static func names() -> Array:
	return LIST.map(func(m): return m.name)
