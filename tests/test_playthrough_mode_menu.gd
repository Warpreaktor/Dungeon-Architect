extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	var folder := "user://mode_menu_%d" % Time.get_ticks_usec()
	menu._maps_directory = folder.path_join("maps")
	menu._save_store = ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	root.add_child(menu)
	await menu.transition_finished
	for dimensions in [Vector2i(640, 360), Vector2i(800, 480), Vector2i(1280, 800), Vector2i(600, 900), Vector2i(1920, 1080)]:
		root.size = dimensions
		menu._back_to_home()
		await _layout_frames()
		_check_page(menu, menu._home)
		menu._open_play_menu()
		await _layout_frames()
		_check_page(menu, menu._play_actions)
		for category in [PlaythroughCategory.CAMPAIGN, PlaythroughCategory.ADVENTURE]:
			menu._open_mode_menu(category)
			await _layout_frames()
			_check_page(menu, menu._mode_actions)
			assert(menu._continue_game_button.disabled and menu._load_game_button.disabled)
			assert(menu._new_game_button.disabled == (category == PlaythroughCategory.ADVENTURE))
			assert(menu._mode_title.text == ("Кампания" if category == PlaythroughCategory.CAMPAIGN else "Случайное приключение"))
			assert(menu.get_viewport().gui_get_focus_owner() == (menu.get_node("%ModeBackButton") if category == PlaythroughCategory.ADVENTURE else menu._new_game_button))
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
	assert(menu._transitioning or menu._mode_actions.visible)
	if menu._transitioning:
		await menu.transition_finished
	assert(menu._mode_actions.visible and menu._selected_category == PlaythroughCategory.ADVENTURE)
	await _touch_tap(menu.get_node("%ModeBackButton"))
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
	print("Mode menu: five viewport sizes, focus, mouse, touch and isolated navigation OK")
	quit()


func _layout_frames() -> void:
	for frame in range(5):
		await process_frame


func _check_page(menu: MainMenu, page: VBoxContainer) -> void:
	assert(page.is_visible_in_tree())
	var viewport := Rect2(Vector2.ZERO, menu.size).grow(1.0)
	for child in page.get_children():
		if child is Control and child.is_visible_in_tree():
			assert(viewport.encloses(child.get_global_rect()), "%s at %s outside %s" % [child.name, child.get_global_rect(), viewport])
			if child is Button:
				assert(child.size.y >= StoneMenuButton.MIN_TOUCH_HEIGHT)
				assert(child.get_theme_font_size("font_size") >= 10)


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
