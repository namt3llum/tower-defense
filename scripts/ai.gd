class_name AIPlayer
extends RefCounted
## A simple computer opponent. Every so often it looks at the threat on its
## own lane and the opponent's economy, then builds or upgrades a tower or
## summons troops. Tower spots are scored by how much path they cover.
## It counters what it sees: armored troops get cannons and snipers, swarms
## get splash; lots of guns get knights, lots of splash gets brutes.

var sim: Sim
var side: Side
var think_interval := 1.0
var _timer := 0.0
var _rng := RandomNumberGenerator.new()
## Candidate tower spots per tower type, best first: [{pos, score}]
var _spots := {}
## What we are saving up for next (keeps the AI from dithering).
## A tower type, a troop type, or "upgrade".
var _plan := ""
var _upgrade_target = null
## For balance tests: limit this AI to one troop or tower type ("" = any).
var only_troop := ""
var only_tower := ""

## How well the AI plays, 0..1. Low skill places towers worse and ignores
## what the opponent is doing more often.
var skill := 0.7
## Play style, picked at random per game unless set:
##   balanced: the default mix.
##   turtle:   a bit more defense, then big waves of tough troops.
##   rusher:   light defense, saves up and sends big waves.
##   builder:  loves upgrades, attacks with knights and brutes.
const STYLES := ["balanced", "turtle", "rusher", "builder"]
var style := "balanced"
## For balance tests: scales how much defense the AI wants (1 = normal).
var defense_k := 1.0
## Rushers save for a wave this big (gold) before attacking.
var _wave_target := 0


func _init(p_sim: Sim, p_side: Side, seed_value: int = -1) -> void:
	sim = p_sim
	side = p_side
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	style = STYLES[_rng.randi_range(0, STYLES.size() - 1)]
	var samples := side.lane.samples(10.0)
	for type in Balance.TOWERS:
		var rng: float = Balance.TOWERS[type].range
		var list := []
		var f := side.field
		for x in range(int(f.position.x) + 20, int(f.end.x) - 20, 20):
			for y in range(int(f.position.y) + 20, int(f.end.y) - 20, 20):
				var p := Vector2(x, y)
				if not sim.is_valid_spot(side, p):
					continue
				var score := 0.0
				for i in samples.size():
					if samples[i].distance_to(p) <= rng:
						# Coverage near our base matters a bit more.
						score += 1.0 + float(i) / samples.size()
				if score > 0.0:
					list.append({"pos": p, "score": score})
		list.sort_custom(func(a, b): return a.score > b.score)
		_spots[type] = list


func update(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = think_interval * _rng.randf_range(0.7, 1.3)
	_think()


func _think() -> void:
	if _plan == "":
		_plan = _choose_plan()
	var done := false
	if _plan == "upgrade":
		if _upgrade_target == null or not side.towers.has(_upgrade_target) \
				or sim.upgrade_cost(_upgrade_target) < 0:
			done = true
		elif side.gold >= sim.upgrade_cost(_upgrade_target):
			done = sim.upgrade(side, _upgrade_target)
	elif Balance.TOWERS.has(_plan):
		if side.gold < sim.tower_cost(side, _plan):
			return
		var spot = _best_spot(_plan)
		done = spot != null and sim.build(side, _plan, spot)
		if spot == null:
			done = true  # Nowhere left to build; pick something else.
	else:
		# Save up and send troops in waves: a bunch overwhelms towers better
		# than a trickle. Rushers wait for the biggest waves.
		if side.gold < _wave_target:
			return
		var wave := Vector2(4.0, 7.0) if style in ["rusher", "turtle"] else Vector2(2.0, 4.5)
		_wave_target = int(side.income * _rng.randf_range(wave.x, wave.y) * skill)
		var budget := int(side.gold * _rng.randf_range(0.6, 1.0))
		var cost: int = Balance.TROOPS[_plan].cost
		while budget >= cost and sim.summon(side, _plan):
			budget -= cost
			done = true
	if done:
		_plan = ""


func _choose_plan() -> String:
	var enemy := sim.opponent(side)
	# Hit points per second the opponent could send at us if they spent all
	# their income on runners, compared with our tower damage per second.
	var runner: Dictionary = Balance.TROOPS.runner
	var hp_per_gold: float = runner.hp / runner.cost
	var enemy_hp_rate: float = enemy.income / Balance.DROP_INTERVAL * hp_per_gold
	var incoming_hp := 0.0
	var danger := 0.0
	for t in side.troops:
		incoming_hp += t.hp
		danger = maxf(danger, t.dist / side.lane.length)
	var dps := side.total_dps()
	# The monster waves come whatever the opponent does: keep enough dps
	# to clear the next one. Weaker AIs underrate them.
	var wave_hp := 0.0
	for g in sim.next_wave():
		wave_hp += Balance.MONSTERS[g[0]].hp * g[1]
	wave_hp *= sim.hp_multiplier() * Balance.wave_hp_k(sim.wave_index)
	var wanted_dps := 8.0 + enemy_hp_rate * 0.55 + incoming_hp * 0.04 \
		+ wave_hp * WAVE_DPS
	match style:
		"turtle": wanted_dps *= 1.05
		"rusher": wanted_dps *= 0.9
	# Weaker AIs misjudge how much defense they need, usually overbuilding
	# it, which starves their attack.
	wanted_dps *= 1.0 + (1.0 - skill) * _rng.randf_range(-0.3, 0.9)
	wanted_dps *= DEFENSE_BASE * defense_k
	if danger > 0.75 and incoming_hp > dps * 3.0:
		wanted_dps *= 1.3

	# Troops enter the enemy lane one at a time. If plenty are already
	# waiting, more won't arrive any sooner, so spend on defense instead.
	var queued := enemy.queue.size()
	if queued > 12:
		return _defense_plan(true)

	if dps < wanted_dps:
		var plan := _defense_plan(false)
		if plan != "":
			return plan
	return _troop_plan(queued)


## Pick between a new tower and upgrading one, by damage gained per gold.
## Returns "" if neither is worth saving for right now.
func _defense_plan(force: bool) -> String:
	var type := _tower_type()
	var new_cost := sim.tower_cost(side, type)
	# A new tower also covers more of the path, so it counts for more.
	var new_value: float = _tower_dps(type, 1) * 1.3 / new_cost
	var best_up = null
	var best_value := 0.0
	for t in side.towers:
		var c := sim.upgrade_cost(t)
		if c < 0:
			continue
		var gain := _tower_dps(t.type, t.level + 1) - _tower_dps(t.type, t.level)
		# Range also grows, which the dps number doesn't show.
		var value := gain * 1.15 / c
		if value > best_value:
			best_value = value
			best_up = t
	if style == "builder":
		best_value *= 1.4
	if best_up != null and best_value >= new_value:
		_upgrade_target = best_up
		return "upgrade"
	# Towers get pricier the more we own. Past a point, saving up for one
	# costs more than it's worth, so put the gold into troops instead.
	if force or new_cost <= side.income * 5 + Balance.TOWERS[type].cost:
		return type
	if best_up != null:
		_upgrade_target = best_up
		return "upgrade"
	return ""


func _tower_dps(type: String, level: int) -> float:
	var s := Balance.tower_stats(type, level)
	return s.damage / s.cooldown * (1.5 if s.splash > 0.0 else 1.0)


## Which tower to build next, countering what the enemy has been sending.
func _tower_type() -> String:
	if only_tower != "":
		return only_tower
	if side.towers.size() < 2:
		return "gun"
	if _rng.randf() > skill:
		return Balance.TOWERS.keys()[_rng.randi_range(0, Balance.TOWERS.size() - 1)]
	var seen := {}
	for k in Balance.TROOPS:
		seen[k] = 0.0
	for t in side.troops:
		seen[_like(t.type)] += 1.0
	for q in side.queue:
		seen[q.type] += 1.0
	seen.swarm /= 3.0
	var counts := _tower_counts()
	var w := {
		"gun": 2.5 + seen.runner,
		"cannon": 2.0 + seen.swarm * 2.0 + seen.knight,
		"frost": 0.0 if counts.frost >= 2 else 1.2 + seen.brute * 0.5,
		"sniper": 1.5 + seen.knight * 1.2 + seen.brute + seen.medic * 1.5,
	}
	return _weighted(w)


## Which troop to send, countering the enemy's towers.
func _troop_plan(queued: int) -> String:
	if only_troop != "":
		return only_troop
	if _rng.randf() > skill:
		return Balance.TROOPS.keys()[_rng.randi_range(0, Balance.TROOPS.size() - 1)]
	var enemy := sim.opponent(side)
	var counts := {"gun": 0, "cannon": 0, "frost": 0, "sniper": 0}
	for t in enemy.towers:
		counts[t.type] += t.level
	var splash: float = counts.cannon + counts.frost
	var w := {
		"runner": 2.0 + counts.sniper * 0.3,
		"swarm": 0.6 + counts.sniper * 0.8 + counts.gun * 0.2,
		"knight": 0.6 + counts.gun * 0.5,
		"medic": 0.5 + (counts.gun + counts.cannon) * 0.25 - counts.sniper * 0.2,
		"brute": (1.0 if queued < 4 else 3.0) + splash * 0.4,
	}
	match style:
		"turtle":
			w.brute *= 1.5
			w.runner *= 0.6
		"rusher":
			w.runner *= 1.3
			w.swarm *= 1.5
		"builder":
			w.knight *= 1.6
			w.brute *= 1.4
	for type in w:
		if side.gold < Balance.TROOPS[type].cost and type != "runner":
			w[type] *= 0.3
	return _weighted(w)


## Overall scale on the defense the AI wants. Tuned with
## tests/wave_report.gd so the normal AI sits near the best defense level:
## less defense leaks too many monsters, more starves its attack.
const DEFENSE_BASE := 0.9
## Dps the AI wants per point of hp in the next monster wave.
const WAVE_DPS := 0.015
const LIKE := {"slime": "runner", "wolf": "runner", "beetle": "knight", "bat": "swarm",
	"ogre": "brute", "troll": "brute"}


## The troop type a unit counts as when choosing towers (monsters map to
## the troop they are most like).
func _like(type: String) -> String:
	return LIKE.get(type, type)


func _tower_counts() -> Dictionary:
	var counts := {"gun": 0, "cannon": 0, "frost": 0, "sniper": 0}
	for t in side.towers:
		counts[t.type] += 1
	return counts


func _weighted(w: Dictionary) -> String:
	var total := 0.0
	for k in w:
		total += w[k]
	var r := _rng.randf() * total
	for k in w:
		r -= w[k]
		if r <= 0.0:
			return k
	return w.keys()[0]


func _best_spot(type: String):
	var options := []
	for s in _spots[type]:
		if sim.is_valid_spot(side, s.pos):
			options.append(s.pos)
			# Lower skill picks from more (worse) spots.
			if options.size() >= int(lerpf(12.0, 3.0, skill)):
				break
	if options.is_empty():
		return null
	return options[_rng.randi_range(0, options.size() - 1)]
