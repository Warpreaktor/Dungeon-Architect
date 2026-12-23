extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var menu: MainMenu = load("res://scenes/ui/menu/main_menu.tscn").instantiate()
	var folder := "user://mode_menu_%d" % Time.get_ticks_usec()
	menu._maps_directory = folder.path_join("maps")
	menu._save_store = ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	root.add_child(menu)
	await menu.transition_finished
	root.size = Vector2i(1280, 800)
	menu._back_to_home()
	await _layout_frames()
	await _mouse_click(menu.get_node("%PlayButton"))
	assert(menu._transitioning or menu._play_actions.visible)
	if menu._transitioning:
		await menu.transition_finished
	assert(menu._play_actions.visible)
	Input.emulate_mouse_from_touch = true
	await _touch_tap(menu.get_node("%AdventureButton"))
	assert(menu._transitioning or menu._slots.visible)
	if menu._transitioning:
		await menu.transition_finished
	assert(menu._slots.visible and menu._selected_category == PlaythroughCategory.ADVENTURE)
	await _touch_tap(menu._slots._back)
	if menu._transitioning:
		await menu.transition_finished
	assert(menu._play_actions.visible)
	await _mouse_click(menu.get_node("%PlayBackButton"))
	if menu._transitioning:
		await menu.transition_finished
	assert(menu._home.visible)
	assert(not DirAccess.dir_exists_absolute(folder.path_join("saves")))
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await create_timer(0.25).timeout
	print("Mode menu: mouse, touch and isolated navigation OK")
	quit()


func _layout_frames() -> void:
	for frame in range(5):
		await process_frame


func _mouse_click(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func _touch_tap(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = button.get_global_rect().get_center()
		event.index = 0
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
