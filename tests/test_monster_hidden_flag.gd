extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1280, 800)
	root.notify_mouse_entered()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var entity_id: String = str(dungeon.entities_at(3, 2)[0]["id"])
	assert(dungeon.set_monster_loot(entity_id, ["key_red"], 5, true, false, {"key_red": 1}))
	assert(dungeon.set_loot_level(entity_id, 3))
	editor.call("_set_map", dungeon)
	await process_frame
	var before: Dictionary = dungeon.to_dict().duplicate(true)
	assert(editor.get("_monster_loot_popup") == null)
	editor.call("_on_monster_tapped", entity_id)
	var popup: ChestContentsPopup = editor.get("_monster_loot_popup")
	popup.hide()
	await _open(editor, popup, entity_id)
	var check: CheckBox = popup._hidden_check
	assert(check.text.is_empty() and check.icon == DungeonCanvas.HIDDEN_MARKER)
	assert(check.tooltip_text == "Скрывает монстра от героя")
	assert(check.size.x >= 44.0 and check.size.y >= 44.0 and check.size.x < popup._reward_level.size.x)
	assert(popup._scroll.get_global_rect().encloses(check.get_global_rect()))
	var changes: Array[bool] = []
	check.toggled.connect(func(value: bool) -> void: changes.append(value))
	var points: Array[Vector2] = _points(check)
	for point in points:
		_mouse_motion(popup, point)
		assert(popup.gui_get_hovered_control() == check)
		assert(check.get_tooltip(point - check.global_position) == ChestContentsPopup.HIDDEN_MONSTER_TOOLTIP)
		_mouse(popup, point, true)
		_mouse(popup, point, false)
	assert(changes == [true, false])
	for point in points:
		_touch(popup, point, true)
		_mouse(popup, point, true, true)
		assert(not check.button_pressed)
		await create_timer(TouchInfoOverlay.TOUCH_HOLD_SECONDS + 0.1).timeout
		assert(popup._hidden_info_open())
		assert(popup._hidden_info._heading.text == check.tooltip_text)
		_touch(popup, point, false)
		_mouse(popup, point, false, true)
		assert(not check.button_pressed and changes.size() == 2)
		assert(popup._hidden_info_open())
		_mouse(popup, point, true, true)
		_touch(popup, point, true)
		_touch(popup, point, false)
		_mouse(popup, point, false, true)
		assert(not popup._hidden_info_open() and changes.size() == 2)
	for point in points:
		_mouse(popup, point, true, true)
		_touch(popup, point, true)
		_mouse(popup, point, false, true)
		_touch(popup, point, false)
	assert(changes == [true, false, true, false])
	var point: Vector2 = points[0]
	_touch(popup, point, true)
	var drag := InputEventScreenDrag.new()
	drag.position = point - Vector2(0, 40)
	drag.relative = Vector2(0, -40)
	popup.push_input(drag, true)
	assert(popup._scroll.scroll_vertical > 0)
	await create_timer(TouchInfoOverlay.TOUCH_HOLD_SECONDS + 0.1).timeout
	assert(not popup._hidden_info_open())
	_touch(popup, drag.position, false)
	assert(changes.size() == 4)
	popup._scroll.scroll_vertical = 0
	await create_timer(0.1).timeout
	point = _points(check)[0]
	_touch(popup, point, true)
	_touch(popup, point, false, true)
	assert(changes.size() == 4 and popup._hidden_hold_timer.is_stopped())
	_touch(popup, point, true)
	await create_timer(TouchInfoOverlay.TOUCH_HOLD_SECONDS + 0.1).timeout
	assert(popup._hidden_info_open())
	popup.hide()
	assert(not popup._hidden_info_open() and popup._hidden_touch_index == -1)
	_touch(popup, point, false)
	assert(dungeon.to_dict() == before)
	await _open(editor, popup, entity_id)
	assert(not check.button_pressed and not popup._hidden_info_open())
	point = _points(check)[1]
	_touch(popup, point, true)
	_touch(popup, point, false)
	assert(check.button_pressed and dungeon.to_dict() == before)
	popup.get_node("%SaveButton").pressed.emit()
	var entity: Dictionary = dungeon.entities_at(3, 2)[0]
	assert(DungeonMap.is_entity_hidden(entity))
	assert(DungeonMap.monster_loot_is_random(entity) and DungeonMap.loot_level(entity) == 3)
	assert(DungeonMap.monster_item_quantities(entity) == {"key_red": 1})
	assert(DungeonMap.monster_party_ids(entity) == ["skeleton"])
	var path: String = storage.directory.path_join(dungeon.map_id + ".json")
	var restored: DungeonMap = DungeonMap.from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))
	assert(DungeonMap.is_entity_hidden(restored.entities_at(3, 2)[0]))
	await _open(editor, popup, entity_id)
	assert(check.button_pressed)
	point = _points(check)[0]
	_mouse_motion(popup, point)
	_mouse(popup, point, true)
	_mouse(popup, point, false)
	assert(not check.button_pressed)
	popup.get_node("%SaveButton").pressed.emit()
	assert(not DungeonMap.is_entity_hidden(dungeon.entities_at(3, 2)[0]))
	assert(dungeon.to_dict() == before)
	restored = DungeonMap.from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))
	assert(not DungeonMap.is_entity_hidden(restored.entities_at(3, 2)[0]))
	root.size = Vector2i(800, 520)
	await _open(editor, popup, entity_id)
	assert(not check.button_pressed)
	assert(popup._scroll.get_global_rect().encloses(check.get_global_rect()))
	assert(check.size.x < popup._reward_level.size.x)
	point = _points(check)[1]
	_touch(popup, point, true)
	await create_timer(TouchInfoOverlay.TOUCH_HOLD_SECONDS + 0.1).timeout
	assert(popup._hidden_info_open())
	_touch(popup, point, false)
	assert(not check.button_pressed)
	popup.hide()
	popup.configure("chest", [], 5, false, true, true)
	assert(check.text == "Скрытый объект" and check.icon == null and check.button_pressed)
	assert(check.tooltip_text.is_empty())
	popup.configure_exit({"id": "exit", "type": "stairs_down", "properties": {}})
	assert(not check.visible)
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Hidden monster flag: mouse, touch, hold, scroll, cancellation, save, JSON and reopen OK")
	quit()


func _open(editor: Node, popup: ChestContentsPopup, entity_id: String) -> void:
	await create_timer(0.1).timeout
	editor.call("_on_monster_tapped", entity_id)
	await create_timer(0.1).timeout
	if DisplayServer.get_name() == "headless":
		popup.size = Vector2i(470, 630)
		await create_timer(0.1).timeout


func _points(check: CheckBox) -> Array[Vector2]:
	var bounds: Rect2 = check.get_global_rect()
	return [bounds.position + Vector2(10, bounds.size.y * 0.5), bounds.position + Vector2(40, bounds.size.y * 0.5)]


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
