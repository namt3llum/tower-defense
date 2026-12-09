extends SceneTree
## Balance report: pits an AI limited to one troop (or tower) type against
## the normal AI on every map and prints win rates. Not a pass/fail test.
## Run: godot --headless --path . -s res://tests/balance_report.gd

const GAMES_PER_MAP := 10


func _init() -> void:
	print("Limited AI vs normal AI (win % of the limited side, avg length):")
	for type in Balance.TROOPS:
		_report("only %s" % type, type, "")
	for type in Balance.TOWERS:
		_report("only %s" % type, "", type)
	_report("normal (mirror)", "", "")
	quit()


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
			while sim.winner < 0 and sim.time < 900.0:
				a.update(0.05)
				b.update(0.05)
				sim.step(0.05)
			games += 1
			total_time += sim.time
			if sim.winner == limited:
				wins += 1
	print("  %-18s %3d%%  %3ds" % [label, 100 * wins / games, int(total_time / games)])
