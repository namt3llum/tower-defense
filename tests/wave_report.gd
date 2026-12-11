extends SceneTree
## Wave report: how much the monster waves matter in AI vs AI games.
## Prints, per matchup: win % of the first AI, average length, and lives
## lost to monsters vs to troops, plus the wave reached.
## Run: godot --headless --path . -s res://tests/wave_report.gd

const GAMES_PER_MAP := 6


func _init() -> void:
	var ks := OS.get_environment("DK").split(",", false)
	if ks.is_empty():
		ks = ["0.3", "0.6", "1.5"]
	_run("balanced mirror", {}, {})
	for k in ks:
		_run("%sx defense vs balanced" % k, {"defense_k": float(k)}, {})
	if OS.get_environment("NOWAVES") != "":
		for k in ks:
			_run("no waves: %sx defense" % k, {"defense_k": float(k)}, {}, false)
	quit()


func _run(label: String, a_cfg: Dictionary, b_cfg: Dictionary, waves := true) -> void:
	var wins := 0
	var games := 0
	var total := 0.0
	var by_monster := 0.0
	var by_troop := 0.0
	var waves_seen := 0
	for m in Maps.LIST.size():
		for g in GAMES_PER_MAP:
			var sim := Sim.new(m)
			sim.waves_enabled = waves
			var first := g % 2
			var a := AIPlayer.new(sim, sim.sides[first], 500 + g)
			var b := AIPlayer.new(sim, sim.sides[1 - first], 600 + g)
			a.style = "balanced"
			b.style = "balanced"
			for k in a_cfg:
				a.set(k, a_cfg[k])
			for k in b_cfg:
				b.set(k, b_cfg[k])
			while sim.winner < 0 and sim.time < 900.0:
				a.update(0.05)
				b.update(0.05)
				sim.step(0.05)
			games += 1
			total += sim.time
			waves_seen += sim.wave_index
			if sim.winner == first:
				wins += 1
			for s in sim.sides:
				var ml := 0
				for t in s.leaked_by_type:
					if Balance.is_monster(t):
						ml += s.leaked_by_type[t] * Balance.MONSTERS[t].damage
					else:
						by_troop += s.leaked_by_type[t] * Balance.TROOPS[t].damage
				by_monster += ml
	print("  %-36s %3d%%  %3ds  wave %4.1f  lives lost/side: monsters %4.1f troops %4.1f" % [
		label, 100 * wins / games, int(total / games), float(waves_seen) / games,
		by_monster / games / 2.0, by_troop / games / 2.0])
