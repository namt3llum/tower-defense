class_name Sim
extends RefCounted
## The whole game state and rules, with no drawing or input, so it can run
## headless in tests. Side 0 is the human (bottom), side 1 the computer (top).

signal game_over(winner: int)

const WORLD := Vector2(1280, 720)
const AI_FIELD := Rect2(0, 48, 1280, 292)
const PLAYER_FIELD := Rect2(0, 348, 1280, 292)

var sides: Array[Side] = []
var time := 0.0
var drop_timer := Balance.DROP_INTERVAL
var wave_timer := Balance.WAVE_FIRST  ## Seconds to the next monster wave.
var wave_index := 0                   ## Waves sent so far.
var waves_enabled := true             ## Off in some tests.
var winner := -1
## Short-lived visual events (shots, explosions) for the renderer.
var effects: Array = []
## Things that happened this step, for sounds: {kind, side, tower?}.
## The renderer empties it after reading.
var events: Array = []


var map_index := 0


func _init(p_map: int = 0) -> void:
	# The computer's lane runs across the top field. The player's lane is
	# the same path rotated 180 degrees, so it is fair.
	map_index = p_map
	var top := PackedVector2Array(Maps.LIST[p_map].points)
	var bottom := PackedVector2Array()
	for p in top:
		bottom.append(Vector2(WORLD.x - p.x, 688.0 - p.y))

	var player := Side.new()
	player.id = 0
	player.name = "You"
	player.field = PLAYER_FIELD
	player.lane = Lane.new(bottom)
	player.color = Color("6fa8dc")

	var ai := Side.new()
	ai.id = 1
	ai.name = "Computer"
	ai.field = AI_FIELD
	ai.lane = Lane.new(top)
	ai.color = Color("e06666")

	sides = [player, ai]

	var rng := RandomNumberGenerator.new()
	rng.seed = p_map
	for d in Maps.LIST[p_map].get("decor", []):
		var top_pos := Vector2(d[1], d[2])
		var big: bool = d[0] in ["tree_big", "rock_b"]
		var item := {"kind": d[0], "radius": 26.0 if big else 18.0,
			"angle": rng.randf() * TAU, "scale": 0.8 if big else 0.75}
		var a := item.duplicate()
		a.pos = top_pos
		ai.decor.append(a)
		var b := item.duplicate()
		b.pos = Vector2(WORLD.x - top_pos.x, 688.0 - top_pos.y)
		player.decor.append(b)


func opponent(side: Side) -> Side:
	return sides[1 - side.id]


# --- Actions -------------------------------------------------------------

func tower_cost(side: Side, type: String) -> int:
	return Balance.tower_cost(defense_size(side), type)


## Towers owned, counting each upgrade level as one more tower. Every tower
## and upgrade gets pricier as this grows, so defense can't scale forever.
func defense_size(side: Side) -> int:
	var n := 0
	for t in side.towers:
		n += t.level
	return n


func hp_multiplier() -> float:
	return 1.0 + Balance.HP_GROWTH_PER_MIN * time / 60.0


func can_build(side: Side, type: String, pos: Vector2) -> bool:
	return side.gold >= tower_cost(side, type) and is_valid_spot(side, pos)


## True if a tower fits here: inside our field, off the path, not on another
## tower and not on top of either base.
func is_valid_spot(side: Side, pos: Vector2) -> bool:
	var r := Balance.TOWER_RADIUS
	if not side.field.grow(-r).has_point(pos):
		return false
	if side.lane.distance_to(pos) < Balance.PATH_WIDTH / 2.0 + r:
		return false
	if pos.distance_to(side.base_pos()) < 30.0 + r:
		return false
	for t in side.towers:
		if t.pos.distance_to(pos) < Balance.TOWER_SPACING:
			return false
	for d in side.decor:
		if d.pos.distance_to(pos) < d.radius + r:
			return false
	return true


func build(side: Side, type: String, pos: Vector2) -> bool:
	if winner >= 0 or not can_build(side, type, pos):
		return false
	var cost := tower_cost(side, type)
	side.gold -= cost
	side.towers.append({"type": type, "pos": pos, "cooldown": 0.0, "aim": Vector2.RIGHT,
		"level": 1, "spent": cost})
	effects.append({"kind": "build", "pos": pos, "ttl": 0.35, "max": 0.35})
	side.towers_built += 1
	return true


## Gold needed to take this tower to its next level, or -1 if maxed.
func upgrade_cost(tower: Dictionary) -> int:
	if tower.level >= Balance.MAX_LEVEL:
		return -1
	return Balance.upgrade_cost(tower.type, tower.level + 1, defense_size(_owner(tower)))


func _owner(tower: Dictionary) -> Side:
	return sides[0] if sides[0].towers.has(tower) else sides[1]


func upgrade(side: Side, tower: Dictionary) -> bool:
	var cost := upgrade_cost(tower)
	if winner >= 0 or cost < 0 or side.gold < cost or not side.towers.has(tower):
		return false
	side.gold -= cost
	tower.level += 1
	tower.spent += cost
	effects.append({"kind": "upgrade", "pos": tower.pos, "ttl": 0.5, "max": 0.5})
	return true


func sell_value(tower: Dictionary) -> int:
	return int(tower.spent * Balance.SELL_REFUND)


func sell(side: Side, tower: Dictionary) -> bool:
	if winner >= 0 or not side.towers.has(tower):
		return false
	side.gold += sell_value(tower)
	side.towers.erase(tower)
	return true


## Sends a troop down the opponent's lane and raises our income for good.
func summon(side: Side, type: String) -> bool:
	var spec: Dictionary = Balance.TROOPS[type]
	if winner >= 0 or side.gold < spec.cost:
		return false
	side.gold -= spec.cost
	side.income += spec.income
	side.troops_sent += 1
	side.sent_by_type[type] = side.sent_by_type.get(type, 0) + 1
	# Troops wait at the spawn and enter the lane one at a time, so a big
	# burst doesn't stack on one spot (which made splash towers too strong).
	for i in spec.count:
		opponent(side).queue.append({"type": type, "hp": spec.hp * hp_multiplier()})
	return true


## The next wave of monsters, the same down both lanes.
func _send_wave() -> void:
	var hp_k := hp_multiplier() * Balance.wave_hp_k(wave_index)
	for s in sides:
		for g in Balance.wave(wave_index):
			for i in g[1]:
				s.wave_queue.append({"type": g[0], "hp": Balance.MONSTERS[g[0]].hp * hp_k})
	events.append({"kind": "wave", "side": -1, "index": wave_index})
	wave_index += 1


## The monsters in the wave that comes next (for the HUD).
func next_wave() -> Array:
	return Balance.wave(wave_index)


# --- Simulation ----------------------------------------------------------

func step(delta: float) -> void:
	if winner >= 0:
		return
	time += delta
	if events.size() > 500:
		events.clear()  # Nobody is listening (headless tests).

	drop_timer -= delta
	if drop_timer <= 0.0:
		drop_timer += Balance.DROP_INTERVAL
		for s in sides:
			s.gold += s.income
			s.gold_earned += s.income
			events.append({"kind": "drop", "side": s.id, "amount": s.income})

	if waves_enabled:
		wave_timer -= delta
		if wave_timer <= 0.0:
			wave_timer += Balance.WAVE_INTERVAL
			_send_wave()

	for s in sides:
		_move_troops(s, delta)
	for s in sides:
		_fire_towers(s, delta)
	for s in sides:
		_remove_dead(s)

	for e in effects:
		e.ttl -= delta
	effects = effects.filter(func(e): return e.ttl > 0.0)

	for s in sides:
		if s.lives <= 0:
			winner = opponent(s).id
			game_over.emit(winner)
			return


func _move_troops(side: Side, delta: float) -> void:
	side.spawn_timer -= delta
	if side.spawn_timer <= 0.0 and not side.queue.is_empty():
		var q: Dictionary = side.queue.pop_front()
		# Swarms come out in a tight bunch; everything else spaced out.
		var next_same: bool = not side.queue.is_empty() and side.queue[0].type == q.type
		side.spawn_timer = Balance.SPAWN_SPACING * (0.35 if q.type == "swarm" and next_same else 1.0)
		side.troops.append(_new_unit(side, q))
	side.wave_timer -= delta
	if side.wave_timer <= 0.0 and not side.wave_queue.is_empty():
		var w: Dictionary = side.wave_queue.pop_front()
		var bats: bool = w.type == "bat" and not side.wave_queue.is_empty() \
			and side.wave_queue[0].type == "bat"
		side.wave_timer = Balance.WAVE_SPACING * (0.4 if bats else 1.0)
		side.troops.append(_new_unit(side, w))
	_heal(side, delta)
	var arrived := []
	for t in side.troops:
		t.flash -= delta
		var speed: float = Balance.unit(t.type).speed
		if t.slow_time > 0.0:
			t.slow_time -= delta
			speed *= 1.0 - t.slow
		t.dist += speed * delta
		if t.dist >= side.lane.length:
			arrived.append(t)
		else:
			t.pos = side.lane.position_at(t.dist)
	for t in arrived:
		side.troops.erase(t)
		side.lives = maxi(0, side.lives - Balance.unit(t.type).damage)
		if t.wild:
			side.monsters_leaked += 1
		side.leaked_by_type[t.type] = side.leaked_by_type.get(t.type, 0) + 1
		events.append({"kind": "base_hit", "side": side.id})
		effects.append({"kind": "hit_base", "pos": side.base_pos(), "ttl": 0.4, "max": 0.4})
		effects.append({"kind": "breach", "pos": t.pos, "type": t.type, "side": side.id,
			"vis": t.get("vis", {}), "ttl": 0.45, "max": 0.45})


func _fire_towers(side: Side, delta: float) -> void:
	for tower in side.towers:
		tower.cooldown -= delta
		if tower.cooldown > 0.0:
			continue
		var spec := Balance.tower_stats(tower.type, tower.level)
		var target = _pick_target(side, tower.pos, spec.range, tower.type == "frost",
			"medic" if tower.type == "sniper" else "")
		if target == null:
			continue
		tower.cooldown = spec.cooldown
		tower.aim = (target.pos - tower.pos).normalized()
		events.append({"kind": "shot", "side": side.id, "tower": tower.type})
		if spec.splash > 0.0:
			for t in side.troops:
				if t.hp > 0.0 and t.pos.distance_to(target.pos) <= spec.splash:
					_hit(t, spec)
			var kind := "frost" if spec.has("slow") else "boom"
			effects.append({"kind": kind, "from": tower.pos, "pos": target.pos,
				"radius": spec.splash, "ttl": 0.3, "max": 0.3, "tower": tower.type})
		else:
			_hit(target, spec)
			effects.append({"kind": "shot", "from": tower.pos, "pos": target.pos,
				"ttl": 0.12 if tower.type == "sniper" else 0.08, "max": 0.1,
				"tower": tower.type})


func _new_unit(side: Side, q: Dictionary) -> Dictionary:
	return {
		"type": q.type, "hp": q.hp, "max_hp": q.hp, "wild": Balance.is_monster(q.type),
		"dist": 0.0, "pos": side.lane.position_at(0.0), "slow": 0.0, "slow_time": 0.0,
		"flash": 0.0,
	}


## Medics heal the other troops near them, a little every step.
func _heal(side: Side, delta: float) -> void:
	for m in side.troops:
		if m.type != "medic" or m.hp <= 0.0:
			continue
		var spec: Dictionary = Balance.TROOPS.medic
		var healed := false
		for t in side.troops:
			if t != m and t.hp > 0.0 and t.hp < t.max_hp \
					and t.pos.distance_to(m.pos) <= spec.heal_radius:
				t.hp = minf(t.max_hp, t.hp + spec.heal * delta)
				healed = true
		m.heal_fx = m.get("heal_fx", 0.0) - delta
		if healed and m.heal_fx <= 0.0:
			m.heal_fx = 0.6
			effects.append({"kind": "heal", "pos": m.pos, "radius": spec.heal_radius,
				"ttl": 0.5, "max": 0.5})


func _hit(t: Dictionary, spec: Dictionary) -> void:
	t.hp -= Balance.hit_damage(spec.damage, Balance.unit(t.type).armor)
	t.flash = 0.1  # Renderer flashes the troop white briefly.
	if spec.has("slow"):
		t.slow = maxf(t.slow if t.slow_time > 0.0 else 0.0, spec.slow)
		t.slow_time = maxf(t.slow_time, spec.slow_time)


## The living troop in range that is furthest along the path. Frost towers
## prefer troops that aren't slowed yet, so two frosts don't waste shots.
## Snipers go for medics first.
func _pick_target(side: Side, pos: Vector2, rng: float, prefer_unslowed := false,
		prefer_type := ""):
	var best = null
	for t in side.troops:
		if t.hp > 0.0 and t.pos.distance_to(pos) <= rng:
			if best == null:
				best = t
				continue
			if prefer_type != "" and (t.type == prefer_type) != (best.type == prefer_type):
				if t.type == prefer_type:
					best = t
				continue
			if prefer_unslowed and (t.slow_time > 0.3) != (best.slow_time > 0.3):
				if best.slow_time > 0.3:
					best = t
				continue
			if t.dist > best.dist:
				best = t
	return best


func _remove_dead(side: Side) -> void:
	var alive := []
	for t in side.troops:
		if t.hp > 0.0:
			alive.append(t)
		else:
			var bounty: int = Balance.unit(t.type).bounty
			side.gold += bounty
			side.gold_earned += bounty
			side.kills += 1
			if t.wild:
				side.monster_kills += 1
			events.append({"kind": "kill", "side": side.id})
			effects.append({"kind": "death", "pos": t.pos, "ttl": 0.7, "max": 0.7,
				"size": Balance.unit(t.type).size, "type": t.type, "side": side.id,
				"vis": t.get("vis", {})})
			effects.append({"kind": "bounty", "pos": t.pos, "amount": bounty,
				"ttl": 0.8, "max": 0.8, "side": side.id})
	side.troops = alive
