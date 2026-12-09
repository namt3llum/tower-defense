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
var winner := -1
## Short-lived visual events (shots, explosions) for the renderer.
var effects: Array = []


func _init() -> void:
	# The computer's lane runs left to right across the top field. The
	# player's lane is the same path rotated 180 degrees, so it is fair.
	var top := PackedVector2Array([
		Vector2(40, 290), Vector2(300, 290), Vector2(300, 100),
		Vector2(640, 100), Vector2(640, 290), Vector2(980, 290),
		Vector2(980, 110), Vector2(1190, 110),
	])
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


func opponent(side: Side) -> Side:
	return sides[1 - side.id]


# --- Actions -------------------------------------------------------------

func tower_cost(side: Side, type: String) -> int:
	return Balance.tower_cost(side.towers.size(), type)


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
		if t.pos.distance_to(pos) < r * 2.0:
			return false
	return true


func build(side: Side, type: String, pos: Vector2) -> bool:
	if winner >= 0 or not can_build(side, type, pos):
		return false
	side.gold -= tower_cost(side, type)
	side.towers.append({"type": type, "pos": pos, "cooldown": 0.0, "aim": Vector2.RIGHT})
	side.towers_built += 1
	return true


## Sends a troop down the opponent's lane and raises our income for good.
func summon(side: Side, type: String) -> bool:
	var spec: Dictionary = Balance.TROOPS[type]
	if winner >= 0 or side.gold < spec.cost:
		return false
	side.gold -= spec.cost
	side.income += spec.income
	side.troops_sent += 1
	# Troops wait at the spawn and enter the lane one at a time, so a big
	# burst doesn't stack on one spot (which made splash towers too strong).
	opponent(side).queue.append({"type": type, "hp": spec.hp * hp_multiplier()})
	return true


# --- Simulation ----------------------------------------------------------

func step(delta: float) -> void:
	if winner >= 0:
		return
	time += delta

	drop_timer -= delta
	if drop_timer <= 0.0:
		drop_timer += Balance.DROP_INTERVAL
		for s in sides:
			s.gold += s.income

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
		side.spawn_timer = Balance.SPAWN_SPACING
		var q: Dictionary = side.queue.pop_front()
		side.troops.append({
			"type": q.type, "hp": q.hp, "max_hp": q.hp,
			"dist": 0.0, "pos": side.lane.position_at(0.0),
		})
	var arrived := []
	for t in side.troops:
		t.dist += Balance.TROOPS[t.type].speed * delta
		if t.dist >= side.lane.length:
			arrived.append(t)
		else:
			t.pos = side.lane.position_at(t.dist)
	for t in arrived:
		side.troops.erase(t)
		side.lives = maxi(0, side.lives - Balance.TROOPS[t.type].damage)
		effects.append({"kind": "hit_base", "pos": side.base_pos(), "ttl": 0.4, "max": 0.4})


func _fire_towers(side: Side, delta: float) -> void:
	for tower in side.towers:
		tower.cooldown -= delta
		if tower.cooldown > 0.0:
			continue
		var spec: Dictionary = Balance.TOWERS[tower.type]
		var target = _pick_target(side, tower.pos, spec.range)
		if target == null:
			continue
		tower.cooldown = spec.cooldown
		tower.aim = (target.pos - tower.pos).normalized()
		if spec.splash > 0.0:
			for t in side.troops:
				if t.hp > 0.0 and t.pos.distance_to(target.pos) <= spec.splash:
					t.hp -= spec.damage
			effects.append({"kind": "boom", "from": tower.pos, "pos": target.pos,
				"radius": spec.splash, "ttl": 0.3, "max": 0.3})
		else:
			target.hp -= spec.damage
			effects.append({"kind": "shot", "from": tower.pos, "pos": target.pos,
				"ttl": 0.08, "max": 0.08})


## The living troop in range that is furthest along the path.
func _pick_target(side: Side, pos: Vector2, rng: float):
	var best = null
	for t in side.troops:
		if t.hp > 0.0 and t.pos.distance_to(pos) <= rng:
			if best == null or t.dist > best.dist:
				best = t
	return best


func _remove_dead(side: Side) -> void:
	var alive := []
	for t in side.troops:
		if t.hp > 0.0:
			alive.append(t)
		else:
			var bounty: int = Balance.TROOPS[t.type].bounty
			side.gold += bounty
			effects.append({"kind": "bounty", "pos": t.pos, "amount": bounty,
				"ttl": 0.8, "max": 0.8, "side": side.id})
	side.troops = alive
