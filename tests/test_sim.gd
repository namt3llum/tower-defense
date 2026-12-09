extends SceneTree
## Headless checks for the rules and a few AI-vs-AI games.
## Run: godot --headless --path . -s res://tests/test_sim.gd

var failures := 0
const GAMES := 4


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: ", msg)


func _init() -> void:
	_test_rules()
	_test_ai_games()
	print("tests done, failures: ", failures)
	quit(1 if failures > 0 else 0)


func _test_rules() -> void:
	var sim := Sim.new()
	var me := sim.sides[0]
	var on_path := me.lane.points[1]
	check(not sim.build(me, "gun", on_path), "cannot build on the path")
	check(not sim.build(me, "gun", Vector2(640, 150)), "cannot build in enemy field")
	var spot := Vector2(470, 500)
	check(sim.is_valid_spot(me, spot), "middle of player field is buildable")
	check(sim.build(me, "gun", spot), "build gun")
	check(me.gold == Balance.START_GOLD - 60, "gun costs gold")
	check(not sim.build(me, "gun", spot + Vector2(5, 0)), "no overlapping towers")

	var income := me.income
	check(sim.summon(me, "runner"), "summon runner")
	check(me.income == income + 1, "summon raises income")
	sim.step(0.01)
	check(sim.sides[1].troops.size() == 1, "troop walks the enemy lane")

	var gold := me.gold
	sim.step(Balance.DROP_INTERVAL + 0.01)
	check(me.gold >= gold + me.income, "gold drop pays income")

	# Undefended troop reaches the base and costs a life.
	var sim2 := Sim.new()
	sim2.summon(sim2.sides[1], "runner")
	for i in 2000:
		sim2.step(0.05)
	check(sim2.sides[0].lives == Balance.START_LIVES - 1, "leaked troop costs a life")

	# A tower kill pays a bounty.
	var sim3 := Sim.new()
	var me3 := sim3.sides[0]
	sim3.summon(sim3.sides[1], "runner")
	me3.gold = 1000
	var helper := AIPlayer.new(sim3, me3, 0)
	for i in 5:
		sim3.build(me3, "gun", helper._best_spot("gun"))
	check(me3.towers.size() == 5, "test towers placed (%d)" % me3.towers.size())
	var before := me3.gold
	for i in 400:
		sim3.step(0.05)
		if me3.troops.is_empty():
			break
	check(me3.lives == Balance.START_LIVES, "towers stop a runner")
	check(me3.gold >= before + Balance.TROOPS.runner.bounty, "kill pays bounty")


func _test_ai_games() -> void:
	var wins := [0, 0]
	var lengths := []
	for g in GAMES:
		var sim := Sim.new()
		var a := AIPlayer.new(sim, sim.sides[0], g * 2)
		var b := AIPlayer.new(sim, sim.sides[1], g * 2 + 1)
		while sim.winner < 0 and sim.time < 900.0:
			a.update(0.05)
			b.update(0.05)
			sim.step(0.05)
		lengths.append(int(sim.time))
		if sim.winner >= 0:
			wins[sim.winner] += 1
		var s0 := sim.sides[0]
		var s1 := sim.sides[1]
		print("game %d: winner %d at %ds | towers %d/%d troops %d/%d income %d/%d" % [
			g, sim.winner, sim.time, s0.towers.size(), s1.towers.size(),
			s0.troops_sent, s1.troops_sent, s0.income, s1.income])
	print("wins ", wins, " lengths ", lengths)
	check(wins[0] + wins[1] >= GAMES - 1, "most AI-vs-AI games finish within 15 minutes")
