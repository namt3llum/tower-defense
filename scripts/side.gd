class_name Side
extends RefCounted
## One player (human or AI): their field, lane, base, towers and economy.
## `troops` are the ENEMY troops currently walking on this side's lane.

var id := 0
var name := ""
var field: Rect2           ## Where this side may build.
var lane: Lane             ## Enemy troops walk this toward our base.
var gold := Balance.START_GOLD
var income := Balance.START_INCOME
var lives := Balance.START_LIVES
var towers: Array = []     ## Array of Dictionary
var troops: Array = []     ## Array of Dictionary (enemy troops on our lane)
var queue: Array = []          ## Enemy troops waiting to enter our lane.
var spawn_timer := 0.0
var wave_queue: Array = []     ## Monsters of the current wave waiting to enter.
var wave_timer := 0.0
var color := Color.WHITE
## Trees and rocks: {kind, pos, radius, angle, scale}. Nothing builds on them.
var decor: Array = []

## Stats for the end screen and tests.
var troops_sent := 0
var towers_built := 0
var sent_by_type := {}
var kills := 0
var gold_earned := 0  ## From drops and bounties.
var leaked_by_type := {}  ## Enemy troops that reached our base, by type.
var monster_kills := 0
var monsters_leaked := 0


func base_pos() -> Vector2:
	return lane.points[-1]


func spawn_pos() -> Vector2:
	return lane.points[0]


func total_dps() -> float:
	var dps := 0.0
	for t in towers:
		var spec := Balance.tower_stats(t.type, t.level)
		var d: float = spec.damage / spec.cooldown
		if spec.splash > 0.0:
			d *= 1.5  # Splash usually hits more than one troop.
		dps += d
	return dps
