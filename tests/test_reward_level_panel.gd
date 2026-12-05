extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var panel = load("res://scripts/reward_level_panel.gd").new()
	root.add_child(panel)
	panel.size = panel.get_combined_minimum_size()
	await process_frame
	assert(panel.get_selected_id() == 1)
	var picks: Array[int] = []
	panel.item_selected.connect(func(index: int) -> void: picks.append(index))
	var second_point := Vector2(panel.size.x * 0.5, panel.size.y * 0.5)
	var third_point := Vector2(panel.size.x * 0.82, panel.size.y * 0.5)
	panel._gui_input(_mouse_motion(third_point))
	assert(panel._hover_level == 3 and panel.get_selected_id() == 1)
	panel._gui_input(_mouse_button(third_point))
	assert(panel.get_selected_id() == 3 and picks == [2])
	panel._mouse_exited()
	assert(panel._hover_level == 0 and panel.get_selected_id() == 3)
	panel._gui_input(_screen_touch(second_point))
	assert(panel.get_selected_id() == 2 and picks == [2, 1])
	panel.select(0)
	assert(panel.get_selected_id() == 1 and picks == [2, 1])
	print("Reward level panel: hover preview and pointer selection OK")
	quit()


func _mouse_motion(point: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = point
	return event


func _mouse_button(point: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func _screen_touch(point: Vector2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = true
	return event
