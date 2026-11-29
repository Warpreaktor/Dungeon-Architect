extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := DungeonMap.create_blank(20, 20)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("monster", 5, 2, {"monster_id": "lost_spirit"}))
	assert(map.set_terrain(4, 2, "wall"))
	var spirit_id := str(map.entities_at(5, 2)[0]["id"])
	var session := GameSession.start_for(map, "volcha")
	var canvas := DungeonCanvas.new()
	root.add_child(canvas)
	canvas.size = Vector2(800, 600)
	canvas.set_game_session(session)
	canvas._update_lost_spirit_presence()
	assert(canvas._spirit_layer.visible)
	await process_frame
	await process_frame
	assert(canvas._spirit_layer.size == canvas.size)
	assert(canvas._spirit_layer.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(is_equal_approx(float(canvas._spirit_material.get_shader_parameter("intensity")), float(canvas._lost_spirit_presence()["intensity"])))
	assert((canvas._spirit_material.get_shader_parameter("direction") as Vector2).x > 0.9)
	var state := session.monster_movement_state(spirit_id)
	state.current_cell = Vector2i(19, 19)
	state.target_cell = state.current_cell
	canvas._update_lost_spirit_presence()
	assert(not canvas._spirit_layer.visible)
	state.current_cell = Vector2i(3, 2)
	state.target_cell = state.current_cell
	canvas._update_lost_spirit_presence()
	assert(canvas._spirit_layer.visible)
	session.removed_entities[spirit_id] = true
	canvas._update_lost_spirit_presence()
	assert(not canvas._spirit_layer.visible)
	canvas.set_map(map)
	assert(not canvas._spirit_layer.visible)
	canvas.queue_free()
	await process_frame
	print("Lost spirit presence: proximity, direction, removal and editor cleanup OK")
	quit()
