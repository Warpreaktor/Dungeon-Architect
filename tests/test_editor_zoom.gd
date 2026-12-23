extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(1280, 800)
	root.size = Vector2i(1280, 800)
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	editor.call("_set_map", DungeonMap.create_blank(24, 24))
	await process_frame
	await process_frame
	var canvas: DungeonCanvas = editor.get("_canvas")
	var before: Dictionary = canvas.map_data.to_dict().duplicate(true)
	var undo: Array = editor.get("_undo_stack").duplicate(true)
	var redo: Array = editor.get("_redo_stack").duplicate(true)
	var point := canvas.size * Vector2(0.35, 0.6)
	canvas.zoom = 1.0
	canvas.camera_offset = Vector2(40, 30)
	canvas.set_selected_tool("wall")
	var world := (point - canvas.camera_offset) / canvas.zoom
	_push_magnify(canvas, point, 1.25)
	assert(is_equal_approx(canvas.zoom, 1.25), "Trackpad magnification must reach the map canvas")
	assert(((point - canvas.camera_offset) / canvas.zoom).is_equal_approx(world))
	_push_magnify(canvas, point, 0.8)
	assert(is_equal_approx(canvas.zoom, 1.0))
	assert(canvas.camera_offset.is_equal_approx(Vector2(40, 30)))
	var center := canvas.size * 0.5
	world = (center - canvas.camera_offset) / canvas.zoom
	for meta in [false, true]:
		for key in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
			_push_key(key, meta, not meta, key == KEY_EQUAL)
			assert(is_equal_approx(canvas.zoom, DungeonCanvas.ZOOM_STEP), str([key, meta, canvas.zoom]))
			assert(((center - canvas.camera_offset) / canvas.zoom).is_equal_approx(world))
			_push_key(KEY_KP_SUBTRACT if key == KEY_KP_ADD else KEY_MINUS, meta, not meta)
			assert(is_equal_approx(canvas.zoom, 1.0))
	_push_key(KEY_PLUS, false, false)
	assert(is_equal_approx(canvas.zoom, 1.0))
	canvas._begin_edit_stroke()
	_push_magnify(canvas, point, 1.25)
	_push_key(KEY_EQUAL, true, false)
	assert(is_equal_approx(canvas.zoom, 1.0))
	canvas.finish_edit_stroke()
	_push_key(KEY_EQUAL, true, false, true, true)
	assert(is_equal_approx(canvas.zoom, DungeonCanvas.ZOOM_STEP))
	_push_key(KEY_MINUS, true, false)
	assert(is_equal_approx(canvas.zoom, 1.0))
	var field := LineEdit.new()
	root.add_child(field)
	field.grab_focus()
	_push_key(KEY_EQUAL, true, false)
	assert(is_equal_approx(canvas.zoom, 1.0))
	field.queue_free()
	await process_frame
	canvas.zoom = 1.0
	canvas.camera_offset = Vector2(40, 30)
	point = canvas.size * Vector2(0.35, 0.6)
	var motion := InputEventMouseMotion.new()
	motion.position = canvas.get_global_transform() * point
	root.push_input(motion, true)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.factor = 1.0
	wheel.position = canvas.get_global_transform() * point
	root.push_input(wheel, true)
	assert(is_equal_approx(canvas.zoom, DungeonCanvas.ZOOM_STEP), str(canvas.zoom))
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	root.push_input(wheel, true)
	assert(is_equal_approx(canvas.zoom, 1.0))
	_push_magnify(canvas, point, 100.0)
	assert(is_equal_approx(canvas.zoom, 3.5))
	_push_magnify(canvas, point, 0.001)
	assert(is_equal_approx(canvas.zoom, 0.2))
	_push_magnify(canvas, point, 0.0)
	assert(is_equal_approx(canvas.zoom, 0.2))
	assert(canvas.map_data.to_dict() == before and not canvas.has_edit_stroke())
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	editor.queue_free()
	await process_frame
	storage.cleanup()
	var preview := DungeonCanvas.new()
	preview.size = Vector2(600, 400)
	root.add_child(preview)
	preview.set_preview_map(DungeonMap.create_blank(24, 24))
	await process_frame
	preview.zoom = 1.0
	preview.camera_offset = Vector2.ZERO
	_push_magnify(preview, Vector2(200, 150), 1.2)
	assert(is_equal_approx(preview.zoom, 1.2))
	preview.grab_focus()
	_push_key(KEY_MINUS, true, false)
	assert(is_equal_approx(preview.zoom, 1.2 / DungeonCanvas.ZOOM_STEP))
	preview.queue_free()
	await process_frame
	print("Editor zoom gestures and shortcuts passed")
	quit()


func _push_magnify(canvas: DungeonCanvas, point: Vector2, factor: float) -> void:
	var event := InputEventMagnifyGesture.new()
	event.position = canvas.get_global_transform() * point
	event.factor = factor
	root.push_input(event, true)


func _push_key(key: Key, meta: bool, ctrl: bool, shift: bool = false, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	event.meta_pressed = meta
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.echo = echo
	root.push_input(event, true)
