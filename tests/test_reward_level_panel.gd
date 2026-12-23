extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(800, 520) if "--compact" in OS.get_cmdline_user_args() else Vector2i(1280, 800)
	root.notify_mouse_entered()
	var popup: ChestContentsPopup = load("res://scenes/ui/editor/popups/chest_contents_popup.tscn").instantiate()
	root.add_child(popup)
	popup.configure("monster", [], 0, true, true, false, {}, ["skeleton"])
	popup.popup_centered_clamped(Vector2i(470, 630), 0.9)
	await _layout(popup)
	var panel := popup._reward_level
	assert(panel.visible and not popup._reward_level_dropdown.visible and not panel.disabled)
	var title: Label = popup.get_node("%RewardTitle")
	assert(panel.get_selected_id() == 1)
	var points: Array[Vector2] = []
	for index in range(3):
		points.append(panel.get_global_rect().position + panel._star_rect(index).get_center())
		assert(panel._level_at(panel._star_rect(index).get_center()) == index + 1)
	var picks: Array[int] = []
	panel.item_selected.connect(func(index: int) -> void: picks.append(index))
	_mouse_motion(popup, points[2])
	assert(panel._hover_level == 3 and panel.get_selected_id() == 1)
	_mouse_motion(popup, panel.get_global_rect().position - Vector2(0, 6))
	assert(panel._hover_level == 0 and panel.get_selected_id() == 1)
	_mouse_motion(popup, points[2])
	_mouse(popup, points[2], true)
	_mouse(popup, points[2], false)
	assert(panel.get_selected_id() == 3 and picks == [2])
	_mouse_motion(popup, panel.get_global_rect().position - Vector2(0, 6))
	_touch(popup, points[1], true)
	_mouse(popup, points[1], true, true)
	_touch(popup, points[1], false)
	_mouse(popup, points[1], false, true)
	assert(panel.get_selected_id() == 2 and picks == [2, 1])
	_touch(popup, points[0], true)
	_touch(popup, points[0], false, true)
	assert(panel.get_selected_id() == 2)
	_touch(popup, points[0], true)
	var drag := InputEventScreenDrag.new()
	drag.position = points[0] - Vector2(0, 45)
	drag.relative = Vector2(0, -45)
	popup.push_input(drag, true)
	_touch(popup, drag.position, false)
	assert(panel.get_selected_id() == 2)
	_mouse_motion(popup, points[2])
	assert(panel._hover_level == 3)
	popup._random_check.button_pressed = false
	assert(panel.disabled and panel.get_selected_id() == 2 and panel._hover_level == 0)
	assert(panel.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	_mouse_motion(popup, points[2])
	_mouse(popup, points[2], true)
	_mouse(popup, points[2], false)
	_touch(popup, points[0], true)
	_touch(popup, points[0], false)
	assert(panel._hover_level == 0 and panel.get_selected_id() == 2 and picks == [2, 1])
	popup._random_check.button_pressed = true
	assert(not panel.disabled and panel.get_selected_id() == 2)
	_touch(popup, points[0], true)
	popup._random_check.button_pressed = false
	popup._random_check.button_pressed = true
	_touch(popup, points[0], false)
	assert(panel.get_selected_id() == 2 and picks == [2, 1])
	var saved: Array[int] = []
	popup.monster_configuration_changed.connect(func(_id: String, _party: Array[String], _contents: Array[String], _gold: int, _random: bool, _hidden: bool, _quantities: Dictionary, level: int) -> void: saved.append(level))
	popup.get_node("%SaveButton").pressed.emit()
	assert(saved == [2])
	popup.configure("monster", [], 0, true, true, false, {}, ["skeleton"], {"type": "monster", "properties": {"monster_id": "skeleton", "loot_level": 2}})
	assert(panel.get_selected_id() == 2 and panel._hover_level == 0 and not panel.disabled)
	popup.configure("monster", [], 0, true, false, false, {}, ["skeleton"], {"type": "monster", "properties": {"monster_id": "skeleton", "loot_level": 3}})
	assert(panel.disabled and panel.get_selected_id() == 3)
	popup._random_check.button_pressed = true
	assert(not panel.disabled and panel.get_selected_id() == 3)
	popup.configure("chest", [], 0, false, true, false, {}, [], {"type": "chest", "properties": {"loot_level": 3}})
	assert(not panel.visible and not title.visible and popup._reward_level_dropdown.visible and popup.reward_level() == 3)
	popup.configure_exit({"id": "exit", "type": "stairs_down", "properties": {"loot_level": 2}})
	assert(not panel.visible and popup._reward_level_dropdown.visible and popup.reward_level() == 2)
	popup.queue_free()
	await process_frame
	print("Reward level panel: pointer, touch, scroll, save, reopen OK")
	quit()


func _layout(popup: ChestContentsPopup) -> void:
	await create_timer(0.1).timeout
	if DisplayServer.get_name() == "headless":
		popup.size = Vector2i(470, 630)
		await create_timer(0.1).timeout


func _mouse_motion(popup: ChestContentsPopup, point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point + Vector2(popup.position)
	event.global_position = event.position
	root.push_input(event, true)


func _mouse(popup: ChestContentsPopup, point: Vector2, pressed: bool, emulated: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point + Vector2(popup.position)
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	if emulated:
		event.device = InputEvent.DEVICE_ID_EMULATION
	root.push_input(event, true)


func _touch(popup: ChestContentsPopup, point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	popup.push_input(event, true)
