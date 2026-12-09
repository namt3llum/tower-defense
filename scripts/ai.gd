class_name AIPlayer
extends RefCounted
## A simple computer opponent. Every so often it looks at the threat on its
## own lane and the opponent's economy, then either builds a tower or
## summons troops. Tower spots are scored by how much path they cover.

var sim: Sim
var side: Side
var think_interval := 1.0
var _timer := 0.0
var _rng := RandomNumberGenerator.new()
## Candidate tower spots per tower type, best first: [{pos, score}]
var _spots := {}
## What we are saving up for next (keeps the AI from dithering).
var _plan := ""


func _init(p_sim: Sim, p_side: Side, seed_value: int = -1) -> void:
	sim = p_sim
	side = p_side
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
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
	match _plan:
		"gun", "cannon":
			if side.gold < sim.tower_cost(side, _plan):
				return
			var spot = _best_spot(_plan)
			done = spot != null and sim.build(side, _plan, spot)
			if spot == null:
				done = true  # Nowhere left to build; pick something else.
		_:
			# Send troops in a burst: bunched troops overwhelm towers better
			# than a trickle, and it keeps the AI spending its income.
			var budget := int(side.gold * _rng.randf_range(0.6, 1.0))
			while budget >= Balance.TROOPS[_plan].cost and sim.summon(side, _plan):
				budget -= Balance.TROOPS[_plan].cost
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
	var wanted_dps := 8.0 + enemy_hp_rate * 0.55 + incoming_hp * 0.04
	if danger > 0.75 and incoming_hp > dps * 3.0:
		wanted_dps *= 1.3

	# Troops enter the enemy lane one at a time. If plenty are already
	# waiting, more won't arrive any sooner, so spend on defense instead.
	var queued := enemy.queue.size()
	if queued > 12:
		return "cannon" if _rng.randf() < 0.5 else "gun"

	if dps < wanted_dps:
		var type := "gun"
		if side.towers.size() >= 2 and _rng.randf() < 0.4:
			type = "cannon"
		# Towers get pricier the more we own. Past a point, saving up for one
		# costs more than it's worth, so put the gold into troops instead.
		if sim.tower_cost(side, type) <= side.income * 5 + 60:
			return type
	var brute_odds := 0.45 if queued < 4 else 0.9
	if side.gold >= Balance.TROOPS.brute.cost and _rng.randf() < brute_odds:
		return "brute"
	return "runner"


func _best_spot(type: String):
	var options := []
	for s in _spots[type]:
		if sim.is_valid_spot(side, s.pos):
			options.append(s.pos)
			if options.size() >= 4:
				break
	if options.is_empty():
		return null
	return options[_rng.randi_range(0, options.size() - 1)]
