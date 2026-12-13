extends SceneTree
## Bakes the art main.gd derives from the sprites (outlined planes, steel
## turrets, grey Build-card copies, turret metrics) into assets/baked/, so
## the game loads it instead of making it at startup. Re-run after changing
## any sprite in assets/sprites/ or the derive code in main.gd:
##   godot --headless --path . -s res://tests/bake_assets.gd
var main
func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.bake_now = true

func _process(_d: float) -> bool:
	root.add_child(main)
	main.save_baked(ProjectSettings.globalize_path("res://assets/baked"))
	print("baked to assets/baked")
	return true
