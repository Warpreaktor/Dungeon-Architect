extends SceneTree

var _requested: DungeonGenerationDraft
var _popup: DungeonGenerationPopup


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(800, 520)
	root.size = Vector2i(800, 520)
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := DungeonMap.create_blank(16, 16)
	assert(source.place_entity("player_spawn", 1, 1))
	editor.call("_set_map", source)
	editor.call("_on_message_saved", Vector2i(2, 2), "Авторская карта")
	editor.call("_on_message_saved", Vector2i(3, 3), "Правка")
	editor.call("_undo_edit")
	var path: String = editor.call("_current_map_save_path")
	var saved := FileAccess.get_file_as_string(path)
	var source_state := source.to_dict().duplicate(true)
	var undo: Array = editor.get("_undo_stack").duplicate(true)
	var redo: Array = editor.get("_redo_stack").duplicate(true)
	var files := DirAccess.get_files_at(storage.directory)
	var menu: MenuButton = editor.get("_file_menu")
	var commands := menu.get_popup()
	var command := -1
	for index in range(commands.item_count):
		if commands.get_item_text(index) == "Создать случайный лабиринт":
			command = commands.get_item_id(index)
	assert(command >= 0)
	commands.id_pressed.emit(command)
	var popup: DungeonGenerationPopup = editor.get("_generation_popup")
	_popup = popup
	assert(popup.visible)
	assert(popup._draft == null and popup._create.disabled)
	assert(popup._status.text == "Генерация…" and popup._status_overlay.visible)
	assert(popup._preview_area.is_ancestor_of(popup._status))
	assert(popup._thread != null or popup._pending != null)
	popup.creation_requested.disconnect(editor._on_generated_map_requested)
	popup.creation_requested.connect(_on_creation_requested)
	await process_frame
	await process_frame
	print("Root: ", root.size, " viewport: ", root.get_visible_rect().size, " embedded: ", root.gui_embed_subwindows, " Popup position: ", popup.position, " Popup size: ", popup.size, " preview: ", popup._preview.size)
	assert(Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1).encloses(Rect2(Vector2(popup.position), Vector2(popup.size))))
	assert(popup._preview.size.y >= 200)
	assert(popup._create.get_global_rect().end.y <= popup.size.y + 1)
	assert(popup._profile_cards.keys() == DungeonGenerationCatalog.list_ids())
	assert(popup._profile_cards[DungeonGenerationCatalog.DEFAULT_PROFILE_ID].button_pressed)
	var thumbnails := {}
	for id in popup._profile_cards:
		var card: Button = popup._profile_cards[id]
		var definition := DungeonGenerationCatalog.definition(id)
		assert(card.text == definition.display_name and card.icon != null)
		assert(card.size.y >= 64)
		var image := card.icon.get_image()
		var prepared := DungeonGenerationParameters.prepare(Vector2i(image.get_width(), image.get_height()), id, DungeonGenerationPopup.PROFILE_SAMPLE_SEED)
		var result := DungeonGenerationService.generate(prepared["parameters"])
		assert(result["ok"])
		var map: DungeonMap = result["draft"].map_data
		for y in range(map.height):
			for x in range(map.width):
				assert((image.get_pixel(x, y).r > 0.5) == (map.get_terrain(x, y) == "floor"))
		thumbnails[image.get_data().hex_encode()] = true
	assert(thumbnails.size() == popup._profile_cards.size())
	await _wait_for_result(popup)
	var default_profile := DungeonGenerationCatalog.definition(DungeonGenerationCatalog.DEFAULT_PROFILE_ID)
	assert(popup._draft != null and not popup._create.disabled)
	assert(popup._preview.map_data == popup._draft.map_data and not popup._status_overlay.visible)
	assert(popup._draft.parameters.to_dict()["profile_id"] == DungeonGenerationCatalog.DEFAULT_PROFILE_ID)
	assert(Vector2i(popup._draft.map_data.width, popup._draft.map_data.height) == default_profile.default_size, str([popup._draft.map_data.width, popup._draft.map_data.height, default_profile.default_size, popup._width.value, popup._width.get_line_edit().text]))
	assert(popup._draft.map_data.find_entity_position("player_spawn").x >= 0)
	assert(popup._draft.map_data.find_entity_position("stairs_down").x >= 0)
	assert(popup._actual_seed.text.is_valid_int() and popup._seed.text.is_empty())
	assert(editor.get("map_data") == source and source.to_dict() == source_state)
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(editor.call("_current_map_save_path") == path and FileAccess.get_file_as_string(path) == saved)
	assert(DirAccess.get_files_at(storage.directory) == files)
	assert(not popup._exact_dimensions.is_visible_in_tree() and popup._size_cards["medium"].button_pressed)
	assert(not popup._advanced_toggle.button_pressed and popup._advanced_toggle.icon != null)
	for control: Control in [popup._width, popup._height, popup._dense, popup._seed, popup._actual_seed, popup._copy_seed, popup._repeat_seed]:
		assert(not control.is_visible_in_tree())
	var initial_draft := popup._draft
	var initial_request := popup._request_id
	var gear_touch := InputEventScreenTouch.new()
	gear_touch.position = Vector2(popup.position) + popup._advanced_toggle.get_global_rect().get_center()
	gear_touch.pressed = true
	Input.parse_input_event(gear_touch)
	await process_frame
	gear_touch.pressed = false
	Input.parse_input_event(gear_touch)
	await process_frame
	assert(popup._advanced.visible and popup._advanced_toggle.button_pressed)
	for control: Control in [popup._width, popup._height, popup._dense, popup._seed, popup._actual_seed, popup._copy_seed, popup._repeat_seed]:
		assert(control.is_visible_in_tree())
	assert(not popup._copy_seed.disabled)
	if DisplayServer.get_name() != "headless":
		popup._copy_seed.pressed.emit()
		assert(DisplayServer.clipboard_get() == popup._actual_seed.text)
	popup._advanced_toggle.button_pressed = false
	popup._advanced_toggle.pressed.emit()
	await process_frame
	assert(not popup._advanced.visible and popup._draft == initial_draft and popup._request_id == initial_request)
	assert(not popup._create.disabled)
	var presets := default_profile.size_presets()
	for id in popup._size_cards:
		var card: Button = popup._size_cards[id]
		assert(card.icon != null and card.size.y >= 44)
		assert(popup._fields_scroll.get_global_rect().grow(1).encloses(card.get_global_rect()))
	var small_card: Button = popup._size_cards["small"]
	var large_card: Button = popup._size_cards["large"]
	var size_click := InputEventMouseButton.new()
	size_click.button_index = MOUSE_BUTTON_LEFT
	size_click.position = Vector2(popup.position) + small_card.get_global_rect().get_center()
	var size_motion := InputEventMouseMotion.new()
	size_motion.position = size_click.position
	Input.parse_input_event(size_motion)
	await process_frame
	size_click.pressed = true
	Input.parse_input_event(size_click)
	await process_frame
	size_click.pressed = false
	Input.parse_input_event(size_click)
	await process_frame
	await _wait_for_result(popup)
	assert(small_card.button_pressed and Vector2i(popup._draft.map_data.width, popup._draft.map_data.height) == presets["small"])
	var size_touch := InputEventScreenTouch.new()
	size_touch.position = Vector2(popup.position) + large_card.get_global_rect().get_center()
	size_touch.pressed = true
	Input.parse_input_event(size_touch)
	await process_frame
	size_touch.pressed = false
	Input.parse_input_event(size_touch)
	await process_frame
	await _wait_for_result(popup)
	assert(large_card.button_pressed and Vector2i(popup._draft.map_data.width, popup._draft.map_data.height) == presets["large"])
	popup._seed.text = "42"
	popup._dense.button_pressed = true
	for id in ["small", "large", "medium"]:
		popup._size_cards[id].pressed.emit()
	await _wait_for_result(popup)
	assert(popup._size_cards["medium"].button_pressed)
	assert(popup._draft.parameters.to_dict().has("density") and popup._actual_seed.text == "42")
	assert(Vector2i(popup._draft.map_data.width, popup._draft.map_data.height) == presets["medium"])
	popup._advanced_toggle.button_pressed = true
	popup._advanced_toggle.pressed.emit()
	assert(popup._exact_dimensions.is_visible_in_tree())
	popup._width.value = 28
	popup._height.value = 36
	await process_frame
	popup._repeat_seed.pressed.emit()
	await _wait_for_result(popup)
	assert(Vector2i(popup._draft.map_data.width, popup._draft.map_data.height) == Vector2i(28, 36))
	for card: Button in popup._size_cards.values():
		assert(not card.button_pressed)
	popup._advanced_toggle.button_pressed = false
	popup._advanced_toggle.pressed.emit()
	assert(not popup._exact_dimensions.is_visible_in_tree())
	popup._advanced_toggle.button_pressed = true
	popup._advanced_toggle.pressed.emit()
	popup._dense.button_pressed = false
	popup._seed.text = "42"
	popup._seed.text_changed.emit("42")
	assert(popup._draft == null and popup._copy_seed.disabled)
	popup._advanced_toggle.button_pressed = false
	popup._advanced_toggle.pressed.emit()
	await _wait_for_result(popup)
	assert(not popup._advanced.visible and popup._draft != null)
	assert(popup._draft.parameters.to_dict()["seed"] == "42" and not popup._draft.parameters.to_dict().has("density"))
	assert(Vector2i(popup._draft.map_data.width, popup._draft.map_data.height) == Vector2i(28, 36))
	popup._seed.text = ""
	popup._size_cards["medium"].pressed.emit()
	await _wait_for_result(popup)
	popup._fields_scroll.scroll_vertical = 0
	await process_frame
	var first_other_id: String = ""
	for id in popup._profile_cards:
		if id != popup._profile_id:
			first_other_id = id
			break
	assert(not first_other_id.is_empty())
	var selected_card: Button = popup._profile_cards[first_other_id]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(popup.position) + selected_card.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = click.position
	Input.parse_input_event(motion)
	await process_frame
	click.pressed = true
	Input.parse_input_event(click)
	await process_frame
	click.pressed = false
	Input.parse_input_event(click)
	await process_frame
	await _wait_for_result(popup)
	assert(popup._draft.parameters.to_dict()["profile_id"] == first_other_id)
	var default_card: Button = popup._profile_cards[DungeonGenerationCatalog.DEFAULT_PROFILE_ID]
	var touch := InputEventScreenTouch.new()
	touch.position = Vector2(popup.position) + default_card.get_global_rect().get_center()
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	touch.pressed = false
	Input.parse_input_event(touch)
	await process_frame
	await _wait_for_result(popup)
	assert(popup._draft.parameters.to_dict()["profile_id"] == DungeonGenerationCatalog.DEFAULT_PROFILE_ID)
	popup._seed.text = "not_a_seed"
	popup._repeat_seed.pressed.emit()
	assert(popup._thread == null and popup._draft == null and not popup._status.text.is_empty())
	assert(popup._status_overlay.visible and not popup._generate.disabled and popup._generate.text == "Другой вариант")
	popup._seed.text = "9223372036854775807"
	popup._repeat_seed.pressed.emit()
	assert(popup._thread != null and popup._create.disabled)
	await _wait_for_result(popup)
	assert(popup._draft != null and popup._actual_seed.text == "9223372036854775807")
	var first := popup._draft.map_data.to_dict().duplicate(true)
	assert(popup._preview.map_data == popup._draft.map_data and popup._preview.mode == "preview")
	assert(not popup._create.disabled)
	popup._create.pressed.emit()
	assert(_requested == popup._draft and _requested.map_data.map_id.is_empty())
	_requested = null
	_test_preview_input(popup._preview)
	await _test_preview_routing(popup)
	assert(popup._draft.map_data.to_dict() == first)
	root.content_scale_size = Vector2i(520, 800)
	root.size = Vector2i(520, 800)
	await process_frame
	await process_frame
	assert(popup.visible and popup._main.vertical)
	assert(not popup._advanced.visible and popup._advanced_toggle.get_global_rect().end.x <= popup.size.x + 1)
	popup._advanced_toggle.button_pressed = true
	popup._advanced_toggle.pressed.emit()
	await process_frame
	await process_frame
	assert(popup._advanced.visible and popup._copy_seed.get_global_rect().end.x <= popup.size.x + 1)
	popup._fields_scroll.ensure_control_visible(popup._copy_seed)
	await process_frame
	assert(popup._fields_scroll.get_global_rect().grow(1).encloses(popup._copy_seed.get_global_rect()))
	if DisplayServer.get_name() != "headless":
		popup._copy_seed.pressed.emit()
		assert(DisplayServer.clipboard_get() == "9223372036854775807")
	popup._advanced_toggle.button_pressed = false
	popup._advanced_toggle.pressed.emit()
	await process_frame
	assert(Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1).encloses(Rect2(Vector2(popup.position), Vector2(popup.size))))
	assert(popup._create.get_global_rect().end.y <= popup.size.y + 1)
	for card: Button in popup._size_cards.values():
		assert(popup._fields_scroll.get_global_rect().grow(1).encloses(card.get_global_rect()))
	print("Portrait preview: ", popup._preview.size)
	await _test_adaptive_layout(popup)
	root.content_scale_size = Vector2i(800, 520)
	root.size = Vector2i(800, 520)
	await process_frame
	await process_frame
	popup._repeat_seed.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft.map_data.to_dict() == first)
	assert(popup._generate.text == "Другой вариант" and popup._create.text == "Создать карту")
	var previous_draft := popup._draft
	var previous_parameters := previous_draft.parameters.to_dict()
	var variant_touch := InputEventScreenTouch.new()
	variant_touch.position = Vector2(popup.position) + popup._generate.get_global_rect().get_center()
	variant_touch.pressed = true
	Input.parse_input_event(variant_touch)
	await process_frame
	variant_touch.pressed = false
	Input.parse_input_event(variant_touch)
	await process_frame
	assert(popup._seed.text.is_empty() and popup._last_requested_seed != previous_parameters["seed"])
	var requested_seed := popup._last_requested_seed
	assert(requested_seed != previous_parameters["seed"])
	popup._generate.pressed.emit()
	assert(popup._last_requested_seed != requested_seed)
	await _wait_for_result(popup)
	assert(popup._draft != previous_draft and popup._actual_seed.text == popup._last_requested_seed)
	var new_parameters := popup._draft.parameters.to_dict()
	new_parameters.erase("seed")
	previous_parameters.erase("seed")
	assert(new_parameters == previous_parameters)
	popup._seed.text = "9223372036854775807"
	popup._seed.text_submitted.emit(popup._seed.text)
	await _wait_for_result(popup)
	assert(popup._draft.map_data.to_dict() == first)
	assert(not popup._dense.button_pressed)
	popup._dense.button_pressed = true
	assert(popup._draft == null and popup._create.disabled)
	popup._repeat_seed.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft != null and popup._draft.parameters.to_dict().has("density"))
	assert(popup._draft.map_data.to_dict() != first)
	var dense_parameters := popup._draft.parameters.to_dict()
	popup._generate.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft.parameters.to_dict()["seed"] != dense_parameters["seed"])
	var dense_variant := popup._draft.parameters.to_dict()
	dense_parameters.erase("seed")
	dense_variant.erase("seed")
	assert(dense_variant == dense_parameters and popup._dense.button_pressed)
	popup._seed.text = "9223372036854775807"
	popup._dense.button_pressed = false
	assert(popup._draft == null and popup._create.disabled)
	popup._repeat_seed.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft.map_data.to_dict() == first)
	for id in popup._profile_cards:
		var card: Button = popup._profile_cards[id]
		var changed: bool = id != popup._profile_id
		card.pressed.emit()
		if changed:
			assert(popup._draft == null and popup._create.disabled)
		await _wait_for_result(popup)
		assert(popup._draft != null and popup._draft.parameters.to_dict()["profile_id"] == id)
		for other_id in popup._profile_cards:
			assert(popup._profile_cards[other_id].button_pressed == (id == other_id))
	var request_before := popup._request_id
	popup._profile_cards[popup._profile_id].pressed.emit()
	assert(popup._request_id == request_before)
	for id in popup._profile_cards:
		popup._profile_cards[id].pressed.emit()
	popup._profile_cards[DungeonGenerationCatalog.DEFAULT_PROFILE_ID].pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft.parameters.to_dict()["profile_id"] == DungeonGenerationCatalog.DEFAULT_PROFILE_ID)
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var old_count := profile.secret_area_count
	profile.secret_area_count = 2
	popup._width.value = 12
	popup._height.value = 12
	await process_frame
	popup._repeat_seed.pressed.emit()
	profile.secret_area_count = old_count
	await _wait_for_result(popup)
	assert(popup._draft == null and popup._create.disabled and not popup._status.text.is_empty())
	assert(popup._actual_seed.text == "9223372036854775807")
	popup._width.value = 32
	popup._height.value = 32
	await process_frame
	popup._seed.text = ""
	popup._seed.text_changed.emit("")
	assert(popup._draft == null and popup._create.disabled)
	popup._generate.pressed.emit()
	await _wait_for_result(popup)
	var seed_a := popup._actual_seed.text
	popup._generate.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._actual_seed.text != seed_a)
	popup._width.value = 256
	popup._height.value = 256
	await process_frame
	popup._seed.text = "42"
	popup._repeat_seed.pressed.emit()
	assert(popup._thread != null)
	popup._width.value = 32
	popup._height.value = 24
	await process_frame
	popup._seed.text = "43"
	popup._repeat_seed.pressed.emit()
	popup._seed.text = "44"
	popup._repeat_seed.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft != null and popup._actual_seed.text == "44")
	assert(popup._draft.map_data.width == 32 and popup._draft.map_data.height == 24, str(popup._draft.parameters.to_dict()))
	popup._width.value = 256
	popup._height.value = 256
	await process_frame
	popup._seed.text = "42"
	var start := Time.get_ticks_msec()
	popup._repeat_seed.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft != null and popup._draft.map_data.width == 256 and popup._draft.map_data.height == 256)
	var extent := Vector2(popup._draft.map_data.width, popup._draft.map_data.height) * DungeonCanvas.TILE_SIZE * popup._preview.zoom
	assert(extent.x <= popup._preview.size.x and extent.y <= popup._preview.size.y)
	print("Large preview: ", Time.get_ticks_msec() - start, " ms")
	popup._generate.pressed.emit()
	(popup._actions.get_node("CancelGeneration") as Button).pressed.emit()
	await _wait_for_result(popup)
	assert(not popup.visible and popup._draft == null and popup._preview.map_data == null and popup._create.disabled)
	var editor_canvas: DungeonCanvas = editor.get("_canvas")
	var previous_tool := editor_canvas.selected_tool
	var late_taps: Array[Vector2i] = []
	editor_canvas.message_cell_tapped.connect(func(cell: Vector2i): late_taps.append(cell))
	editor_canvas.set_selected_tool("message")
	var late_release := InputEventScreenTouch.new()
	late_release.index = 9
	late_release.position = editor_canvas.camera_offset + Vector2(2.5, 2.5) * DungeonCanvas.TILE_SIZE * editor_canvas.zoom
	late_release.pressed = false
	editor_canvas._gui_input(late_release)
	assert(late_taps.is_empty())
	editor_canvas.set_selected_tool(previous_tool)
	assert(editor.get("map_data") == source and source.to_dict() == source_state)
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(editor.call("_current_map_save_path") == path and FileAccess.get_file_as_string(path) == saved)
	assert(DirAccess.get_files_at(storage.directory) == files)
	var original_default := default_profile.default_size
	var original_secret_count := default_profile.secret_area_count
	default_profile.default_size = Vector2i(12, 12)
	default_profile.secret_area_count = 2
	commands.id_pressed.emit(command)
	while popup._reopen_pending:
		await process_frame
	assert(popup._status_overlay.visible and popup._create.disabled)
	assert(not popup._advanced.visible and not popup._advanced_toggle.button_pressed)
	default_profile.default_size = original_default
	default_profile.secret_area_count = original_secret_count
	await _wait_for_result(popup)
	assert(popup.visible and popup._draft == null and popup._create.disabled)
	assert(popup._status_overlay.visible and not popup._status.text.is_empty())
	assert(not popup._generate.disabled and popup._generate.text == "Другой вариант")
	popup._generate.pressed.emit()
	await _wait_for_result(popup)
	assert(popup._draft != null and not popup._create.disabled and not popup._status_overlay.visible)
	popup.hide()
	assert(editor.get("map_data") == source and source.to_dict() == source_state)
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(editor.call("_current_map_save_path") == path and FileAccess.get_file_as_string(path) == saved)
	assert(DirAccess.get_files_at(storage.directory) == files)
	editor.call("_on_name_changed", "Новое авторское имя")
	var timer: Timer = editor.get("_name_autosave_timer")
	assert(not timer.is_stopped())
	commands.id_pressed.emit(command)
	while popup._reopen_pending:
		await process_frame
	assert(popup._thread != null and popup._create.disabled)
	popup.hide()
	await timer.timeout
	await _wait_for_result(popup)
	assert(JSON.parse_string(FileAccess.get_file_as_string(path))["name"] == "Новое авторское имя")
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(DirAccess.get_files_at(storage.directory) == files)
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon generation popup: OK")
	quit()


func _wait_for_result(popup: DungeonGenerationPopup) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while popup._thread != null or popup._pending != null:
		assert(Time.get_ticks_msec() < deadline, "Generation timed out")
		await create_timer(0.01).timeout
	await process_frame
	await process_frame


func _on_creation_requested(draft: DungeonGenerationDraft) -> void:
	assert(_requested == null)
	_requested = draft
	assert(_popup._create.disabled)
	_popup._create.pressed.emit()




func _test_preview_routing(popup: DungeonGenerationPopup) -> void:
	var canvas := popup._preview
	var observed: Array = []
	canvas.hover_changed.connect(func(_cell: Vector2i): observed.append("hover"))
	canvas.map_edited.connect(func(): observed.append("edit"))
	canvas.configurable_entity_tapped.connect(func(_kind: String, _id: String): observed.append("object"))
	canvas.edit_action_committed.connect(func(_before: Dictionary, _after: Dictionary): observed.append("history"))
	var origin := Vector2(popup.position) + canvas.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = origin
	Input.parse_input_event(motion)
	await process_frame
	var mouse := InputEventMouseButton.new()
	mouse.position = origin
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	Input.parse_input_event(mouse)
	await process_frame
	var before := canvas.camera_offset
	motion.relative = Vector2(23, 17)
	motion.position += motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(motion)
	await process_frame
	assert(canvas.camera_offset.is_equal_approx(before + motion.relative), str([canvas.camera_offset, before]))
	mouse.position = motion.position
	mouse.pressed = false
	Input.parse_input_event(mouse)
	await process_frame
	var local_anchor := canvas.size * 0.5
	var world_anchor := (local_anchor - canvas.camera_offset) / canvas.zoom
	var zoom_before := canvas.zoom
	mouse.position = origin
	mouse.button_index = MOUSE_BUTTON_WHEEL_UP
	mouse.pressed = true
	Input.parse_input_event(mouse)
	await process_frame
	assert(canvas.zoom > zoom_before)
	assert(((local_anchor - canvas.camera_offset) / canvas.zoom).is_equal_approx(world_anchor))
	var touch := InputEventScreenTouch.new()
	touch.position = origin - Vector2(40, 0)
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	before = canvas.camera_offset
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(20, 12)
	drag.relative = Vector2(20, 12)
	Input.parse_input_event(drag)
	await process_frame
	assert(canvas.camera_offset.is_equal_approx(before + drag.relative), str([canvas.camera_offset, before]))
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.position = origin + Vector2(40, 12)
	second.pressed = true
	Input.parse_input_event(second)
	await process_frame
	zoom_before = canvas.zoom
	drag.index = 1
	drag.position = second.position + Vector2(30, 0)
	drag.relative = Vector2(30, 0)
	Input.parse_input_event(drag)
	await process_frame
	assert(canvas.zoom > zoom_before)
	second.pressed = false
	second.position = drag.position
	Input.parse_input_event(second)
	touch.pressed = false
	touch.position += Vector2(20, 12)
	Input.parse_input_event(touch)
	await process_frame
	assert(canvas._touch_positions.is_empty())
	assert(observed.is_empty())
	assert(not canvas.has_edit_stroke() and not canvas.has_move_selection())
	assert(not canvas.mouse_force_pass_scroll_events)
	# Replacing the draft invalidates gestures and does not queue a late camera reset.
	touch.position = local_anchor
	touch.pressed = true
	canvas._gui_input(touch)
	canvas.set_preview_map(canvas.map_data)
	before = canvas.camera_offset
	drag.index = touch.index
	drag.position = local_anchor + Vector2(30, 30)
	canvas._gui_input(drag)
	assert(canvas.camera_offset == before)
	mouse.position = local_anchor
	canvas._gui_input(mouse)
	zoom_before = canvas.zoom
	before = canvas.camera_offset
	await process_frame
	await process_frame
	await process_frame
	assert(canvas.zoom == zoom_before and canvas.camera_offset == before)
	# Cancelled fingers and mouse emulation must not pan a second time.
	canvas._gui_input(touch)
	touch.canceled = true
	touch.pressed = false
	canvas._gui_input(touch)
	canvas._gui_input(drag)
	assert(canvas.camera_offset == before and canvas._touch_positions.is_empty())
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	canvas._gui_input(mouse)
	motion.relative = Vector2(100, 100)
	canvas._gui_input(motion)
	assert(canvas.camera_offset == before)
	assert(observed.is_empty())
	touch.canceled = false
	touch.pressed = true
	canvas._gui_input(touch)
	canvas.hide()
	canvas.show()
	canvas._gui_input(drag)
	assert(canvas.camera_offset == before and canvas._touch_positions.is_empty())
	popup._fit.pressed.emit()
	var extent := Vector2(canvas.map_data.width, canvas.map_data.height) * DungeonCanvas.TILE_SIZE * canvas.zoom
	assert(extent.x <= canvas.size.x and extent.y <= canvas.size.y)


func _test_preview_routing(popup: DungeonGenerationPopup) -> void:
	var canvas := popup._preview
	var observed: Array = []
	canvas.hover_changed.connect(func(_cell: Vector2i): observed.append("hover"))
	canvas.map_edited.connect(func(): observed.append("edit"))
	canvas.configurable_entity_tapped.connect(func(_kind: String, _id: String): observed.append("object"))
	canvas.edit_action_committed.connect(func(_before: Dictionary, _after: Dictionary): observed.append("history"))
	var origin := Vector2(popup.position) + canvas.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = origin
	Input.parse_input_event(motion)
	await process_frame
	var mouse := InputEventMouseButton.new()
	mouse.position = origin
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	Input.parse_input_event(mouse)
	await process_frame
	var before := canvas.camera_offset
	motion.relative = Vector2(23, 17)
	motion.position += motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(motion)
	await process_frame
	assert(canvas.camera_offset.is_equal_approx(before + motion.relative), str([canvas.camera_offset, before]))
	mouse.position = motion.position
	mouse.pressed = false
	Input.parse_input_event(mouse)
	await process_frame
	var local_anchor := canvas.size * 0.5
	var world_anchor := (local_anchor - canvas.camera_offset) / canvas.zoom
	var zoom_before := canvas.zoom
	mouse.position = origin
	mouse.button_index = MOUSE_BUTTON_WHEEL_UP
	mouse.pressed = true
	Input.parse_input_event(mouse)
	await process_frame
	assert(canvas.zoom > zoom_before)
	assert(((local_anchor - canvas.camera_offset) / canvas.zoom).is_equal_approx(world_anchor))
	var touch := InputEventScreenTouch.new()
	touch.position = origin - Vector2(40, 0)
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	before = canvas.camera_offset
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(20, 12)
	drag.relative = Vector2(20, 12)
	Input.parse_input_event(drag)
	await process_frame
	assert(canvas.camera_offset.is_equal_approx(before + drag.relative), str([canvas.camera_offset, before]))
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.position = origin + Vector2(40, 12)
	second.pressed = true
	Input.parse_input_event(second)
	await process_frame
	zoom_before = canvas.zoom
	drag.index = 1
	drag.position = second.position + Vector2(30, 0)
	drag.relative = Vector2(30, 0)
	Input.parse_input_event(drag)
	await process_frame
	assert(canvas.zoom > zoom_before)
	second.pressed = false
	second.position = drag.position
	Input.parse_input_event(second)
	touch.pressed = false
	touch.position += Vector2(20, 12)
	Input.parse_input_event(touch)
	await process_frame
	assert(canvas._touch_positions.is_empty())
	assert(observed.is_empty())
	assert(not canvas.has_edit_stroke() and not canvas.has_move_selection())
	assert(not canvas.mouse_force_pass_scroll_events)
	# Replacing the draft invalidates gestures and does not queue a late camera reset.
	touch.position = local_anchor
	touch.pressed = true
	canvas._gui_input(touch)
	canvas.set_preview_map(canvas.map_data)
	before = canvas.camera_offset
	drag.index = touch.index
	drag.position = local_anchor + Vector2(30, 30)
	canvas._gui_input(drag)
	assert(canvas.camera_offset == before)
	mouse.position = local_anchor
	canvas._gui_input(mouse)
	zoom_before = canvas.zoom
	before = canvas.camera_offset
	await process_frame
	await process_frame
	await process_frame
	assert(canvas.zoom == zoom_before and canvas.camera_offset == before)
	# Cancelled fingers and mouse emulation must not pan a second time.
	canvas._gui_input(touch)
	touch.canceled = true
	touch.pressed = false
	canvas._gui_input(touch)
	canvas._gui_input(drag)
	assert(canvas.camera_offset == before and canvas._touch_positions.is_empty())
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	canvas._gui_input(mouse)
	motion.relative = Vector2(100, 100)
	canvas._gui_input(motion)
	assert(canvas.camera_offset == before)
	assert(observed.is_empty())
	touch.canceled = false
	touch.pressed = true
	canvas._gui_input(touch)
	canvas.hide()
	canvas.show()
	canvas._gui_input(drag)
	assert(canvas.camera_offset == before and canvas._touch_positions.is_empty())
	popup._fit.pressed.emit()
	var extent := Vector2(canvas.map_data.width, canvas.map_data.height) * DungeonCanvas.TILE_SIZE * canvas.zoom
	assert(extent.x <= canvas.size.x and extent.y <= canvas.size.y)
	assert(canvas.camera_offset.is_equal_approx((canvas.size - extent) * 0.5))


func _test_adaptive_layout(popup: DungeonGenerationPopup) -> void:
	var draft := popup._draft
	var request_id := popup._request_id
	for dimensions in [Vector2i(1024, 600), Vector2i(768, 1024), Vector2i(640, 360), Vector2i(480, 320), Vector2i(360, 640)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		await process_frame
		await process_frame
		await process_frame
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1)
		assert(bounds.encloses(Rect2(Vector2(popup.position), Vector2(popup.size))), str([dimensions, popup.position, popup.size]))
		var local_bounds := Rect2(Vector2.ZERO, Vector2(popup.size)).grow(1)
		var action_rects: Array[Rect2] = []
		for button: Button in popup._actions.get_children():
			var rect := button.get_global_rect()
			assert(local_bounds.encloses(rect) and rect.size.y >= DungeonGenerationPopup.TOUCH_HEIGHT, str([dimensions, button.text, rect, popup.size]))
			for previous in action_rects:
				assert(not previous.intersects(rect))
			action_rects.append(rect)
		assert(popup._preview.size.x >= 100 and popup._preview.size.y >= 80, str([dimensions, popup._preview.size]))
		assert(not popup._preview.get_global_rect().intersects(popup._actions.get_global_rect()))
		assert(not popup._preview.get_global_rect().intersects(popup._fields_scroll.get_global_rect()))
		assert(popup._draft == draft and popup._request_id == request_id)
		if dimensions == Vector2i(480, 320):
			await _test_choice_scroll(popup)
		if dimensions.x <= 480:
			popup._advanced_toggle.button_pressed = true
			popup._advanced_toggle.pressed.emit()
			await process_frame
			await process_frame
			for control: Control in [popup._width, popup._height, popup._seed, popup._dense, popup._actual_seed, popup._copy_seed, popup._repeat_seed]:
				popup._fields_scroll.ensure_control_visible(control)
				await process_frame
				assert(popup._fields_scroll.get_global_rect().grow(1).encloses(control.get_global_rect()), str([dimensions, control.name, popup._fields_scroll.get_global_rect(), control.get_global_rect()]))
			assert(bounds.encloses(Rect2(Vector2(popup.position), Vector2(popup.size))))
			popup._advanced_toggle.button_pressed = false
			popup._advanced_toggle.pressed.emit()
			await process_frame
			assert(popup._draft == draft and popup._request_id == request_id)
		print("Adaptive layout: ", dimensions, " preview ", popup._preview.size)
	root.content_scale_size = Vector2i(520, 800)
	root.size = Vector2i(520, 800)
	await process_frame
	await process_frame
	popup._advanced_toggle.button_pressed = true
	popup._advanced_toggle.pressed.emit()
	await process_frame
	popup._seed.grab_focus()
	popup._saved_size = popup.size
	popup._saved_position = popup.position
	popup._keyboard_open = true
	popup._keyboard_layout_changed(true)
	popup.size = Vector2i(popup.size.x, 190)
	await process_frame
	await process_frame
	await process_frame
	assert(not popup._preview_area.visible and not popup._actions.visible)
	assert(not popup._profile_list.is_visible_in_tree() and not popup._size_list.is_visible_in_tree())
	assert(popup.size.y <= 190, str(popup.size))
	assert(popup._fields_scroll.get_global_rect().grow(1).encloses(popup._seed.get_global_rect()), str([popup._fields_scroll.get_global_rect(), popup._seed.get_global_rect()]))
	popup._fields_scroll.ensure_control_visible(popup._repeat_seed)
	await process_frame
	assert(popup._fields_scroll.get_global_rect().grow(1).encloses(popup._repeat_seed.get_global_rect()))
	root.content_scale_size = Vector2i(800, 520)
	root.size = Vector2i(800, 520)
	await process_frame
	await process_frame
	assert(popup._saved_size == Vector2i(736, 478))
	popup._seed.release_focus()
	popup._reset_keyboard_layout()
	await process_frame
	await process_frame
	assert(popup._preview_area.visible and popup._actions.visible and popup._profile_list.is_visible_in_tree())
	assert(not popup._main.vertical and popup.size == Vector2i(736, 478))
	popup._advanced_toggle.button_pressed = false
	popup._advanced_toggle.pressed.emit()
	await process_frame
	assert(popup._draft == draft and popup._request_id == request_id)


func _test_choice_scroll(popup: DungeonGenerationPopup) -> void:
	var draft := popup._draft
	var request_id := popup._request_id
	popup._fields_scroll.scroll_vertical = 0
	await process_frame
	var visible_fields := popup._fields_scroll.get_global_rect()
	var start := Vector2(popup.position) + visible_fields.position + Vector2(visible_fields.size.x * 0.5, visible_fields.size.y - 8.0)
	var touch := InputEventScreenTouch.new()
	touch.position = start
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(0, -60)
	drag.position = start + drag.relative
	Input.parse_input_event(drag)
	await process_frame
	touch.position = drag.position
	touch.pressed = false
	Input.parse_input_event(touch)
	await process_frame
	assert(popup._draft == draft and popup._request_id == request_id)
	var wheel := InputEventMouseButton.new()
	wheel.position = start
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	Input.parse_input_event(wheel)
	await process_frame
	assert(popup._fields_scroll.scroll_vertical > 0)
	popup._fields_scroll.scroll_vertical = 0
	assert(canvas.camera_offset.is_equal_approx((canvas.size - extent) * 0.5))
