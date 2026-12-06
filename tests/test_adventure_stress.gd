extends SceneTree


func _initialize() -> void:
	var scenario = load("res://tools/adventure_stress.tscn").instantiate()
	scenario.cycles = 2
	scenario.fixed_size = 8
	scenario.cancel_every = 1
	root.add_child.call_deferred(scenario)
