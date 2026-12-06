extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _settle() -> void:
	for frame in range(8):
		await process_frame


func _check_buttons(view: VictoryView, dimensions: Vector2i) -> void:
	root.size = dimensions
	await _settle()
	var bounds := root.get_visible_rect().grow(1.0)
	for button in [view._retry_button, view._editor_button]:
		if button.is_visible_in_tree():
			assert(bounds.encloses(button.get_global_rect()), "%s outside %s at %s" % [button.text, bounds, button.get_global_rect()])
			assert(button.size.y >= 48)


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var dimensions := [Vector2i(640, 360), Vector2i(360, 640), Vector2i(600, 900), Vector2i(1280, 800), Vector2i(1920, 1080)]
	var fallen: Array[HeroState] = [HeroState.new(HeroCatalog.get_hero("luma")), HeroState.new(HeroCatalog.get_hero("burolom")), HeroState.new(HeroCatalog.get_hero("petushan"))]
	var survivor := HeroState.new(HeroCatalog.get_hero("volcha"))
	for mode in ["exit", "credit", "casualties", "transition", "game_over"]:
		var view: VictoryView = load("res://scenes/victory_view.tscn").instantiate()
		root.add_child(view)
		match mode:
			"exit": view.show_adventure_exit_confirmation()
			"credit": view.show_adventure_credited(123)
			"casualties": view.show_party_defeat(123, fallen, survivor)
			"transition": view.show_floor_transition(123, "Заброшенный лабиринт под древним замком")
			"game_over": view.show_game_over(123, fallen)
		for size in dimensions:
			await _check_buttons(view, size)
		view.queue_free()
		await process_frame
	print("Result view: five states and five viewport sizes, visible actions and touch targets OK")
	quit()
