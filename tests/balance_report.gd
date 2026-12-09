extends SceneTree
## Balance report: pits an AI limited to one troop (or tower) type against
## the normal AI on every map and prints win rates, then compares play
## styles and difficulty levels. Not a pass/fail test (about 3 minutes).
## Run: godot --headless --path . -s res://tests/balance_report.gd

const GAMES_PER_MAP := 8


func _init() -> void:
	# QUICK=1 skips the one-type section.
	if OS.get_environment("QUICK") == "":
		print("Limited AI vs normal AI (win % of the limited side, avg length):")
		for type in Balance.TROOPS:
			_report("only %s" % type, type, "")
		for type in Balance.TOWERS:
			_report("only %s" % type, "", type)
		_report("normal (mirror)", "", "")
	print("Styles vs balanced (win % of the style):")
	for st in AIPlayer.STYLES:
		_match("style " + st, {"style": st}, {"style": "balanced"})
	print("Skill matchups (win % of the first):")
	_match("hard vs easy", {"skill": 1.0}, {"skill": 0.3})
	_match("hard vs normal", {"skill": 1.0}, {"skill": 0.7})
	_match("normal vs easy", {"skill": 0.7}, {"skill": 0.3})
	quit()


func _match(label: String, a_cfg: Dictionary, b_cfg: Dictionary) -> void:
	var wins := 0
	var games := 0
	var total_time := 0.0
	for m in Maps.LIST.size():
		for g in GAMES_PER_MAP:
			var sim := Sim.new(m)
			var first := g % 2
			var a := AIPlayer.new(sim, sim.sides[first], 300 + g)
			var b := AIPlayer.new(sim, sim.sides[1 - first], 400 + g)
			for k in a_cfg:
				a.set(k, a_cfg[k])
			for k in b_cfg:
				b.set(k, b_cfg[k])
			if not a_cfg.has("style"):
				a.style = "balanced"
			if not b_cfg.has("style"):
				b.style = "balanced"
			while sim.winner < 0 and sim.time < 900.0:
				a.update(0.05)
				b.update(0.05)
				sim.step(0.05)
			games += 1
			total_time += sim.time
			if sim.winner == first:
				wins += 1
	print("  %-18s %3d%%  %3ds" % [label, 100 * wins / games, int(total_time / games)])


func _report(label: String, troop: String, tower: String) -> void:
	var wins := 0
	var games := 0
	var total_time := 0.0
	for m in Maps.LIST.size():
		for g in GAMES_PER_MAP:
			var sim := Sim.new(m)
			# Alternate which side is limited so lane direction doesn't matter.
			var limited := g % 2
			var a := AIPlayer.new(sim, sim.sides[limited], 100 + g)
			a.only_troop = troop
			a.only_tower = tower
			var b := AIPlayer.new(sim, sim.sides[1 - limited], 200 + g)
			a.style = "balanced"
			b.style = "balanced"
			while sim.winner < 0 and sim.time < 900.0:
				a.update(0.05)
				b.update(0.05)
				sim.step(0.05)
			games += 1
			total_time += sim.time
			if sim.winner == limited:
				wins += 1
	print("  %-18s %3d%%  %3ds" % [label, 100 * wins / games, int(total_time / games)])
