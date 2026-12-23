extends SceneTree

const INDICATOR_SCENE := preload("res://scenes/active_turn_indicator.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(portrait)
	var profile := HeroCatalog.get_hero("varg").combat_visual_profile
	portrait.texture = BattleFigureLayout.idle_texture(profile)
	portrait.set_meta(&"combat_figure", true)
	portrait.set_meta(&"combat_profile", profile)
	var panel := Panel.new()
	portrait.add_child(panel)
	BattleFigureLayout.configure_marker(panel, true, true, profile)
	var indicator := panel.get_node("ActiveTurnIndicator") as ActiveTurnIndicator
	assert(indicator.scene_file_path == INDICATOR_SCENE.resource_path)
	assert(indicator.texture != null and indicator.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(panel.show_behind_parent and panel.z_index == 0)
	indicator.width_factor *= 1.15
	indicator.depth_ratio *= 0.8
	indicator.vertical_offset = 0.03
	indicator.self_modulate = Color(0.7, 0.8, 0.9, 0.5)
	var packed := PackedScene.new()
	assert(packed.pack(indicator) == OK)
	var edited := packed.instantiate() as ActiveTurnIndicator
	assert(is_equal_approx(edited.width_factor, indicator.width_factor))
	assert(is_equal_approx(edited.depth_ratio, indicator.depth_ratio))
	assert(is_equal_approx(edited.vertical_offset, indicator.vertical_offset))
	assert(edited.self_modulate == indicator.self_modulate)
	edited.free()

	for flipped in [false, true]:
		portrait.flip_h = flipped
		BattleFigureLayout.configure_marker(panel, true, true, profile)
		for side in [200.0, 380.0, 600.0]:
			portrait.size = BattleFigureLayout.portrait_size(portrait, side)
			await process_frame
			var rect := BattleFigureLayout.marker_rect(portrait, profile, indicator)
			rect.position += BattleFigureLayout.ground_point(portrait)
			assert(indicator.position.is_equal_approx(rect.position))
			assert(indicator.size.is_equal_approx(rect.size))
			assert(indicator.self_modulate == Color(0.7, 0.8, 0.9, 0.5))

	var duplicate := panel.duplicate() as Panel
	portrait.add_child(duplicate)
	await process_frame
	var copied := duplicate.get_node("ActiveTurnIndicator") as ActiveTurnIndicator
	assert(copied.size.is_equal_approx(indicator.size))
	assert(copied.position.is_equal_approx(indicator.position))
	assert(copied.self_modulate == indicator.self_modulate)
	duplicate.free()

	BattleFigureLayout.configure_marker(panel, false, true)
	assert(not indicator.visible and not panel.show_behind_parent)
	BattleFigureLayout.configure_marker(panel, true, true, profile)
	assert(indicator.visible and panel.show_behind_parent)
	assert(panel.get_node("ActiveTurnIndicator") == indicator)
	portrait.free()
	print("Active turn indicator scene, edit persistence, responsive geometry and duplication OK")
	quit()
