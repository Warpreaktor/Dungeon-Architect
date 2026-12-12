extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var trail = load("res://scenes/effects/battle_motion_trail.tscn").instantiate()
	root.add_child(trail)
	assert(not trail.visible)
	trail.begin(Vector2(20, 50), Vector2(240, 50), 100.0, 0.0)
	trail.advance(0.5)
	assert(trail.visible and trail.get_child_count() == 3)
	for line in trail.get_children():
		assert(line.get_point_count() == 17)
		assert(line.points[0].x < line.points[-1].x)
	trail.fade(0.5)
	assert(is_equal_approx(trail.modulate.a, 0.5))
	trail.begin(Vector2(240, 50), Vector2(20, 50), 100.0, 20.0)
	trail.advance(0.5, true)
	for line in trail.get_children():
		assert(line.points[0].x > line.points[-1].x)
	trail.advance(1.0, true)
	assert(is_zero_approx(trail.modulate.a))
	trail.clear()
	assert(not trail.visible)
	for line in trail.get_children():
		assert(line.get_point_count() == 0)
	trail.queue_free()
	await process_frame
	print("Motion trail: OK")
	quit()
