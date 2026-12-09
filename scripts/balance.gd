class_name Balance
## All gameplay numbers in one place so they are easy to tune.

const START_GOLD := 100
const START_INCOME := 10       ## Gold per drop at the start.
const DROP_INTERVAL := 4.0     ## Seconds between gold drops.
const START_LIVES := 20

## Troops get tougher as the game goes on, so defense can't hold forever:
## a troop summoned at minute m has hp * (1 + HP_GROWTH_PER_MIN * m).
const HP_GROWTH_PER_MIN := 0.2

## Seconds between troops entering a lane when several are summoned at once.
const SPAWN_SPACING := 0.3

const TOWER_RADIUS := 16.0
const PATH_WIDTH := 40.0

## Each tower you own makes your next one cost this much more (0.15 = +15%).
## Keeps defense from scaling forever, so games end.
const TOWER_COST_GROWTH := 0.15

## Towers shoot enemy troops on their owner's lane.
## Use Balance.tower_cost(side, type) for the real price.
const TOWERS := {
	"gun": {
		"name": "Gun", "cost": 60, "range": 115.0, "damage": 7.0,
		"cooldown": 0.5, "splash": 0.0, "color": Color("6fa8dc"),
	},
	"cannon": {
		"name": "Cannon", "cost": 100, "range": 135.0, "damage": 24.0,
		"cooldown": 1.8, "splash": 40.0, "color": Color("b4a7d6"),
	},
}

## Troops march along the opponent's lane. Summoning one raises the
## summoner's income per drop by `income` for the rest of the game.
const TROOPS := {
	"runner": {
		"name": "Runner", "cost": 20, "hp": 60.0, "speed": 90.0,
		"income": 1, "bounty": 4, "damage": 1, "size": 9.0,
	},
	"brute": {
		"name": "Brute", "cost": 55, "hp": 240.0, "speed": 50.0,
		"income": 3, "bounty": 10, "damage": 3, "size": 14.0,
	},
}


static func tower_cost(owned: int, type: String) -> int:
	return int(round(TOWERS[type].cost * pow(1.0 + TOWER_COST_GROWTH, owned)))
