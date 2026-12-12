extends SceneTree
## Prints how long the main scene takes to load and get ready (startup cost).
## Run: xvfb-run -a godot --path . --audio-driver Dummy -s res://tests/startup_time.gd
var main
var t0 := 0
var f := 0
func _initialize() -> void:
	t0 = Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	print("STARTUP load %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))

func _process(_d: float) -> bool:
	f += 1
	if f == 1:
		var t1 := Time.get_ticks_usec()
		root.add_child(main)
		print("STARTUP ready %.0f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))
	if f == 3:
		print("STARTUP total to frame 3 %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
		return true
	return false
