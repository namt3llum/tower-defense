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
	var spot := Vector2(560, 500)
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
	sim2.waves_enabled = false
	sim2.summon(sim2.sides[1], "runner")
	for i in 2000:
		sim2.step(0.05)
	check(sim2.sides[0].lives == Balance.START_LIVES - 1, "leaked troop costs a life")

	# Monster waves come down both lanes on the clock, the same for both,
	# without anyone summoning, and don't change income.
	var sw := Sim.new()
	var inc0 := sw.sides[0].income
	for i in int((Balance.WAVE_FIRST + 0.2) / 0.05):
		sw.step(0.05)
	check(sw.wave_index == 1, "first wave sent on time")
	var w0 := sw.sides[0].troops.size() + sw.sides[0].wave_queue.size()
	var w1 := sw.sides[1].troops.size() + sw.sides[1].wave_queue.size()
	var want := 0
	for g in Balance.WAVES[0]:
		want += g[1]
	check(w0 == want and w1 == want, "wave is the same on both lanes")
	check(sw.sides[0].troops.all(func(t): return t.wild), "wave units are monsters")
	check(sw.sides[0].income == inc0, "waves don't raise income")
	for i in int(Balance.WAVE_INTERVAL / 0.05):
		sw.step(0.05)
	check(sw.wave_index == 2, "second wave after the interval")
	# Undefended, monsters leak and cost lives.
	var lives := sw.sides[0].lives
	for i in 2000:
		sw.step(0.05)
	check(sw.sides[0].lives < lives and sw.sides[0].monsters_leaked > 0, "leaked monsters cost lives")

	# A tower kill pays a bounty.
	var sim3 := Sim.new()
	sim3.waves_enabled = false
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

	# Upgrades and selling.
	var sim4 := Sim.new()
	sim4.waves_enabled = false
	var me4 := sim4.sides[0]
	me4.gold = 1000
	sim4.build(me4, "gun", spot)
	var tw: Dictionary = me4.towers[0]
	var up := sim4.upgrade_cost(tw)
	check(up == Balance.upgrade_cost("gun", 2, 1), "upgrade price")
	check(sim4.upgrade(me4, tw) and tw.level == 2, "upgrade to level 2")
	check(sim4.upgrade(me4, tw) and tw.level == 3, "upgrade to level 3")
	check(not sim4.upgrade(me4, tw), "no upgrade past max level")
	check(Balance.tower_stats("gun", 3).damage > Balance.TOWERS.gun.damage, "upgrade adds damage")
	var g := me4.gold
	var value := sim4.sell_value(tw)
	check(sim4.sell(me4, tw) and me4.towers.is_empty() and me4.gold == g + value, "sell refunds")

	# Swarm sends several troops; armor blunts weak hits; frost slows.
	var sim5 := Sim.new()
	sim5.waves_enabled = false
	sim5.summon(sim5.sides[1], "swarm")
	check(sim5.sides[0].queue.size() == Balance.TROOPS.swarm.count, "swarm queues several troops")
	check(Balance.hit_damage(7.0, 5.0) < 3.0 and Balance.hit_damage(48.0, 4.0) == 44.0, "armor")
	var troop := {"type": "brute", "hp": 100.0, "slow": 0.0, "slow_time": 0.0}
	sim5._hit(troop, Balance.tower_stats("frost", 1))
	check(troop.slow_time > 0.0 and troop.slow > 0.0, "frost slows")

	# Medics heal hurt troops nearby; snipers shoot medics first.
	var sim6 := Sim.new()
	sim6.waves_enabled = false
	var lane6 := sim6.sides[0]
	sim6.summon(sim6.sides[1], "brute")
	sim6.summon(sim6.sides[1], "medic")
	for i in 30:
		sim6.step(0.05)
	check(lane6.troops.size() == 2, "brute and medic on the lane")
	var brute6: Dictionary = lane6.troops[0]
	brute6.hp = brute6.max_hp * 0.5
	var before6: float = brute6.hp
	for i in 10:
		sim6.step(0.05)
	check(brute6.hp > before6, "medic heals")
	var tgt = sim6._pick_target(lane6, lane6.troops[0].pos, 500.0, false, "medic")
	check(tgt != null and tgt.type == "medic", "sniper prefers medic")

	# Every map builds valid, non-overlapping lanes.
	for m in Maps.LIST.size():
		var sm := Sim.new(m)
		check(sm.sides[0].lane.length > 1000.0, "map %d lane length" % m)
		check(AIPlayer.new(sm, sm.sides[0], 1)._spots.gun.size() > 20, "map %d has tower spots" % m)
		for d in sm.sides[1].decor:
			check(sm.sides[1].lane.distance_to(d.pos) > Balance.PATH_WIDTH / 2.0 + 8.0,
				"map %d decor %s is off the path" % [m, d.kind])


func _test_ai_games() -> void:
	var wins := [0, 0]
	var lengths := []
	var used := {}
	for g in GAMES * Maps.LIST.size():
		var sim := Sim.new(g % Maps.LIST.size())
		var a := AIPlayer.new(sim, sim.sides[0], g * 2)
		var b := AIPlayer.new(sim, sim.sides[1], g * 2 + 1)
		while sim.winner < 0 and sim.time < 900.0:
			a.update(0.05)
			b.update(0.05)
			sim.step(0.05)
		lengths.append(int(sim.time))
		for side in sim.sides:
			for t in side.towers:
				var k: String = "%s L%d" % [t.type, t.level]
				used[k] = used.get(k, 0) + 1
		if sim.winner >= 0:
			wins[sim.winner] += 1
		var s0 := sim.sides[0]
		var s1 := sim.sides[1]
		print("game %d: winner %d at %ds | towers %d/%d troops %d/%d income %d/%d" % [
			g, sim.winner, sim.time, s0.towers.size(), s1.towers.size(),
			s0.troops_sent, s1.troops_sent, s0.income, s1.income])
		print("   sent ", s0.sent_by_type, " / ", s1.sent_by_type)
		print("   leaked ", s0.leaked_by_type, " / ", s1.leaked_by_type)
	print("wins ", wins, " lengths ", lengths)
	print("towers standing at the end: ", used)
	check(wins[0] + wins[1] >= lengths.size() - 1, "most AI-vs-AI games finish within 15 minutes")
