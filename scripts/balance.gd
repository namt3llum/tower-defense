class_name Balance
## All gameplay numbers in one place so they are easy to tune.

const START_GOLD := 100
const START_INCOME := 10       ## Gold per drop at the start.
const DROP_INTERVAL := 4.0     ## Seconds between gold drops.
const START_LIVES := 25

## Troops get tougher as the game goes on, so defense can't hold forever:
## a troop summoned at minute m has hp * (1 + HP_GROWTH_PER_MIN * m).
const HP_GROWTH_PER_MIN := 0.2

## Seconds between troops entering a lane when several are summoned at once.
const SPAWN_SPACING := 0.3
## Minimum distance between two tower centers, matching the tower art (~44px) so towers never overlap.
const TOWER_SPACING := 44.0

const TOWER_RADIUS := 16.0
const PATH_WIDTH := 40.0

## Each tower you own makes your next one cost this much more (0.10 = +10%).
## Keeps defense from scaling forever, so games end. Each upgrade level
## counts as a tower, and upgrades get pricier the same way.
const TOWER_COST_GROWTH := 0.10

## Selling a tower refunds this share of everything spent on it.
const SELL_REFUND := 0.6

## Towers go from level 1 to MAX_LEVEL. Upgrading to level n costs
## UPGRADE_COST[n] times the tower's base cost. Each level adds
## UPGRADE_DAMAGE of the base damage and UPGRADE_RANGE of the base range.
const MAX_LEVEL := 3
const UPGRADE_COST := {2: 0.7, 3: 0.9}
const UPGRADE_DAMAGE := 0.6
const UPGRADE_RANGE := 0.12

## Armor is subtracted from every hit, but a hit always does at least this
## share of its damage. Fast weak shots (Gun) suffer most.
const ARMOR_MIN_SHARE := 0.25

## Towers shoot enemy troops on their owner's lane.
## Use Sim.tower_cost(side, type) for the real price.
## slow: speed cut (0.45 = 45% slower) for slow_time seconds.
const TOWERS := {
	"gun": {
		"name": "Gun", "cost": 60, "range": 115.0, "damage": 7.0,
		"cooldown": 0.5, "splash": 0.0, "color": Color("6fa8dc"),
		"blurb": "fast shots, weak vs armor",
	},
	"cannon": {
		"name": "Cannon", "cost": 95, "range": 130.0, "damage": 20.0,
		"cooldown": 1.7, "splash": 36.0, "color": Color("b4a7d6"),
		"blurb": "splash, great vs groups",
	},
	"frost": {
		"name": "Frost", "cost": 80, "range": 110.0, "damage": 4.0,
		"cooldown": 1.0, "splash": 45.0, "slow": 0.45, "slow_time": 1.6,
		"color": Color("9fe3f0"), "blurb": "slows troops in an area",
	},
	"sniper": {
		"name": "Sniper", "cost": 120, "range": 200.0, "damage": 48.0,
		"cooldown": 2.5, "splash": 0.0, "color": Color("e6c27a"),
		"blurb": "long range, beats armor",
	},
}

## Troops march along the opponent's lane. Summoning one raises the
## summoner's income per drop by `income` for the rest of the game.
## count: how many come per summon (all for one price).
const TROOPS := {
	"runner": {
		"name": "Runner", "cost": 20, "hp": 70.0, "speed": 90.0, "armor": 0.0,
		"income": 1, "bounty": 8, "damage": 1, "size": 9.0, "count": 1,
		"blurb": "cheap and fast",
	},
	"swarm": {
		"name": "Swarm", "cost": 35, "hp": 38.0, "speed": 100.0, "armor": 0.0,
		"income": 2, "bounty": 4, "damage": 1, "size": 7.0, "count": 3,
		"blurb": "3 small planes, weak to splash",
	},
	"knight": {
		"name": "Knight", "cost": 42, "hp": 108.0, "speed": 65.0, "armor": 4.0,
		"income": 2, "bounty": 16, "damage": 2, "size": 11.0, "count": 1,
		"blurb": "armored, shrugs off Gun shots",
	},
	"medic": {
		"name": "Medic", "cost": 40, "hp": 70.0, "speed": 70.0, "armor": 0.0,
		"income": 2, "bounty": 12, "damage": 1, "size": 9.0, "count": 1,
		"heal": 9.0, "heal_radius": 60.0,
		"blurb": "heals nearby troops, Snipers hunt it",
	},
	"brute": {
		"name": "Brute", "cost": 60, "hp": 170.0, "speed": 50.0, "armor": 0.0,
		"income": 3, "bounty": 20, "damage": 3, "size": 14.0, "count": 1,
		"blurb": "tough and slow",
	},
}


## Wild monster waves: they come down BOTH lanes on a fixed clock, the
## same monsters for both players, whatever anyone summons. They don't
## raise anyone's income, so every gold spent on troops is gold not spent
## holding them off. A monster that gets through costs `damage` lives.
## Monster hp grows with the clock like troops (HP_GROWTH_PER_MIN) and
## again with every wave (WAVE_GROWTH).
const WAVE_FIRST := 20.0       ## Seconds until the first wave.
const WAVE_INTERVAL := 30.0    ## Seconds between waves.
const WAVE_SPACING := 0.55     ## Seconds between monsters of a wave entering.
const WAVE_GROWTH := 0.05      ## Extra hp share per wave already sent.
## Each wave: [monster type, count] groups, entering in this order.
const WAVES := [
	[["slime", 4]],
	[["slime", 6]],
	[["wolf", 4], ["slime", 3]],
	[["beetle", 3], ["slime", 3]],
	[["ogre", 1], ["slime", 4]],
	[["bat", 7]],
	[["wolf", 5], ["beetle", 3]],
	[["slime", 6], ["bat", 6]],
	[["ogre", 1], ["beetle", 4], ["wolf", 4]],
	[["troll", 1], ["ogre", 1], ["bat", 6]],
]
## The monsters. Same fields as TROOPS (bounty: gold for the defender).
const MONSTERS := {
	"slime": {
		"name": "Slime", "hp": 54.0, "speed": 52.0, "armor": 0.0,
		"bounty": 5, "damage": 1, "size": 9.0, "blurb": "slow blob",
	},
	"wolf": {
		"name": "Wolf", "hp": 46.0, "speed": 105.0, "armor": 0.0,
		"bounty": 5, "damage": 1, "size": 10.0, "blurb": "fast pack hunter",
	},
	"beetle": {
		"name": "Beetle", "hp": 80.0, "speed": 48.0, "armor": 4.0,
		"bounty": 8, "damage": 1, "size": 11.0, "blurb": "hard shell",
	},
	"bat": {
		"name": "Bat", "hp": 28.0, "speed": 92.0, "armor": 0.0,
		"bounty": 3, "damage": 1, "size": 8.0, "blurb": "flies in a flock",
	},
	"ogre": {
		"name": "Ogre", "hp": 380.0, "speed": 36.0, "armor": 1.0,
		"bounty": 30, "damage": 3, "size": 15.0, "blurb": "huge and slow",
	},
	"troll": {
		"name": "Troll Chief", "hp": 600.0, "speed": 34.0, "armor": 3.0,
		"bounty": 40, "damage": 4, "size": 16.0, "blurb": "boss",
	},
}


## The stats of anything walking a lane: a summoned troop or a monster.
static func unit(type: String) -> Dictionary:
	return TROOPS[type] if TROOPS.has(type) else MONSTERS[type]


static func is_monster(type: String) -> bool:
	return MONSTERS.has(type)


## The groups of wave n (0-based), and its extra hp multiplier.
static func wave(n: int) -> Array:
	return WAVES[n % WAVES.size()]


static func wave_hp_k(n: int) -> float:
	return 1.0 + WAVE_GROWTH * n


static func tower_cost(owned: int, type: String) -> int:
	return int(round(TOWERS[type].cost * pow(1.0 + TOWER_COST_GROWTH, owned)))


static func upgrade_cost(type: String, to_level: int, owned: int) -> int:
	return int(round(TOWERS[type].cost * UPGRADE_COST[to_level] * pow(1.0 + TOWER_COST_GROWTH, owned)))


## A tower's stats at a level: the TOWERS entry with damage and range raised.
static func tower_stats(type: String, level: int) -> Dictionary:
	var s: Dictionary = TOWERS[type].duplicate()
	s.damage = s.damage * (1.0 + UPGRADE_DAMAGE * (level - 1))
	s.range = s.range * (1.0 + UPGRADE_RANGE * (level - 1))
	return s


static func hit_damage(damage: float, armor: float) -> float:
	return maxf(damage - armor, damage * ARMOR_MIN_SHARE)
