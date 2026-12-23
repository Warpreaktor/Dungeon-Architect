extends SceneTree

const COBBLESTONE := "small_cobblestone"
const RUINED_WALL := "ruined_walls"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_map()
	await _test_editor()
	print("Terrain style catalog, brushes and persistence: OK")
	quit()


func _test_map() -> void:
	var floor_default := TerrainStyleCatalog.default_id("floor")
	var wall_default := TerrainStyleCatalog.default_id("wall")
	var floor_styles := TerrainStyleCatalog.definitions("floor")
	var wall_styles := TerrainStyleCatalog.definitions("wall")
	assert(floor_styles[0].display_name == "Старая каменная кладка")
	assert(wall_styles[0].display_name == "Древняя каменная стена")
	var new_style := TerrainStyleCatalog.definition(COBBLESTONE)
	assert(new_style != null and new_style.display_name == "Мелкая брусчатка")
	var new_atlas := new_style.atlas()
	assert(new_atlas.get_tiles_count() == 20 and new_atlas.texture.get_size() == Vector2(1280, 1024))
	assert(new_atlas.texture_region_size == Vector2i(256, 256))
	var data := DungeonMap.create_blank(12, 12)
	data.map_id = "terrain_styles_test"
	var cell := Vector2i(3, 3)
	var neighbor := cell + Vector2i.RIGHT
	assert(data.terrain_style_at("floor", cell) == floor_default)
	assert(data.terrain_style_at("wall", Vector2i.ZERO) == wall_default)
	assert(not data.to_dict().has("terrain_styles"))
	assert(data.place_entity("chest", cell.x, cell.y))
	var original_preview := MapPreview.make_preview(data).get_image().get_data()
	var entities_before := data.entities.duplicate(true)
	assert(data.set_terrain(cell.x, cell.y, "floor", COBBLESTONE))
	assert(not data.set_terrain(cell.x, cell.y, "floor", COBBLESTONE))
	assert(not data.set_terrain(cell.x, cell.y, "wall", COBBLESTONE))
	assert(data.entities == entities_before)
	assert(data.get_terrain(cell.x, cell.y) == "floor")
	assert(FloorTiles.atlas_for_cell(data, cell) == new_atlas)
	assert(FloorTiles.atlas_for_cell(data, neighbor) == FloorTiles.atlas())
	var new_region := FloorTiles.texture_region(data, cell)
	var restored := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data.to_dict())))
	assert(restored != null and restored.to_dict() == data.to_dict())
	assert(restored.terrain_style_at("floor", cell) == COBBLESTONE)
	assert(FloorTiles.texture_region(restored, cell) == new_region)
	assert(restored.copy_for_population().terrain_styles() == data.terrain_styles())
	var changed_preview := MapPreview.make_preview(data).get_image().get_data()
	assert(changed_preview != original_preview)
	assert(changed_preview == MapPreview.make_preview(restored).get_image().get_data())
	var missing := data.to_dict().duplicate(true)
	missing["terrain_styles"][0]["style"] = "missing_style"
	var fallback := DungeonMap.from_dict(missing)
	assert(fallback != null and fallback.terrain_style_at("floor", cell) == floor_default)
	var invalid := data.to_dict().duplicate(true)
	invalid["terrain_styles"][0]["x"] = -1
	assert(DungeonMap.from_dict(invalid) == null)
	assert(data.set_terrain(cell.x, cell.y, "wall", wall_default))
	assert(data.terrain_style_at("floor", cell) == COBBLESTONE)
	assert(data.set_terrain(cell.x, cell.y, "floor"))
	assert(data.terrain_style_at("floor", cell) == COBBLESTONE)
	assert(data.set_terrain(cell.x, cell.y, "floor", floor_default))
	assert(not data.to_dict().has("terrain_styles"))


func _test_editor() -> void:
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var data := DungeonMap.create_blank(12, 12)
	editor.call("_set_map", data)
	await process_frame
	var canvas: DungeonCanvas = editor.get("_canvas")
	var buttons: Dictionary = editor.get("_palette_buttons")
	var menus: Dictionary = editor.get("_terrain_style_menus")
	var floor_button: Button = buttons["floor"]
	var wall_button: Button = buttons["wall"]
	assert(menus.is_empty())
	assert(editor.get_node_or_null("FloorStylesMenu") == null)
	assert(editor.get_node_or_null("WallStylesMenu") == null)
	assert(floor_button.tooltip_text == "Старая каменная кладка")
	assert(wall_button.tooltip_text == "Древняя каменная стена")
	assert(floor_button.icon == TerrainStyleCatalog.icon(TerrainStyleCatalog.default_id("floor")))
	assert(wall_button.icon == TerrainStyleCatalog.icon(TerrainStyleCatalog.default_id("wall")))
	var before := data.to_dict().duplicate(true)
	var overlay: TouchInfoOverlay = editor.get("_touch_info")
	var hold := InputEventScreenTouch.new()
	hold.index = 0
	hold.pressed = true
	floor_button.gui_input.emit(hold)
	for child in floor_button.get_children():
		if child is Timer:
			child.stop()
			child.timeout.emit()
	assert(overlay.is_open())
	assert(overlay._heading.text == floor_button.tooltip_text)
	hold.pressed = false
	floor_button.gui_input.emit(hold)
	floor_button.pressed.emit()
	assert(menus.is_empty())
	overlay.hide_info()
	assert(data.to_dict() == before)
	editor.set("is_play_mode", true)
	floor_button.pressed.emit()
	wall_button.pressed.emit()
	assert(menus.is_empty())
	editor.set("is_play_mode", false)
	floor_button.pressed.emit()
	var floor_menu: PopupMenu = menus["floor"]
	assert(menus.size() == 1 and not menus.has("wall"))
	assert(floor_menu.visible and floor_menu.item_count >= 2)
	assert(floor_menu.is_item_checked(0))
	var cobble_index := -1
	for index in range(floor_menu.item_count):
		if floor_menu.get_item_metadata(index) == COBBLESTONE:
			cobble_index = index
	assert(cobble_index >= 0)
	assert(floor_menu.get_item_text(cobble_index) == "Мелкая брусчатка")
	floor_menu.id_pressed.emit(floor_menu.get_item_id(cobble_index))
	floor_menu.hide()
	assert(canvas.selected_tool == "floor" and editor.get("selected_tool") == "floor")
	assert(floor_button.tooltip_text == "Мелкая брусчатка")
	assert(floor_button.icon == TerrainStyleCatalog.icon(COBBLESTONE))
	assert(data.to_dict() == before and editor.get("_undo_stack").is_empty())
	canvas.camera_offset = Vector2.ZERO
	canvas.zoom = 1.0
	var cell := Vector2i(3, 3)
	var point := (Vector2(cell) + Vector2.ONE * 0.5) * DungeonCanvas.TILE_SIZE
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point
	mouse.pressed = true
	canvas._gui_input(mouse)
	mouse.pressed = false
	canvas._gui_input(mouse)
	assert(data.terrain_style_at("floor", cell) == COBBLESTONE)
	assert(editor.get("_undo_stack").size() == 1)
	var painted := JSON.stringify(data.to_dict())
	editor.call("_undo_edit")
	assert(data.to_dict() == before)
	editor.call("_redo_edit")
	assert(JSON.stringify(data.to_dict()) == painted)
	var path: String = editor.call("_current_map_save_path")
	var saved := DungeonMap.from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))
	assert(saved != null and saved.terrain_styles() == data.terrain_styles())
	assert(menus.size() == 1 and not menus.has("wall"))
	wall_button.pressed.emit()
	var wall_menu: PopupMenu = menus["wall"]
	assert(menus.size() == 2 and menus["floor"] == floor_menu)
	assert(wall_menu.visible and wall_menu.item_count >= 2)
	assert(wall_menu.get_item_text(0) == "Древняя каменная стена")
	assert(wall_menu.is_item_checked(0))
	var ruined_index := -1
	for index in range(wall_menu.item_count):
		if wall_menu.get_item_metadata(index) == RUINED_WALL:
			ruined_index = index
	assert(ruined_index >= 0 and wall_menu.get_item_text(ruined_index) == "Разрушенная стена")
	var before_wall := data.to_dict().duplicate(true)
	var history_count: int = editor.get("_undo_stack").size()
	wall_menu.id_pressed.emit(wall_menu.get_item_id(ruined_index))
	wall_menu.hide()
	assert(canvas.selected_tool == "wall")
	assert(wall_button.tooltip_text == "Разрушенная стена")
	assert(wall_button.icon == TerrainStyleCatalog.icon(RUINED_WALL))
	assert(data.to_dict() == before_wall and editor.get("_undo_stack").size() == history_count)
	var wall_cell := Vector2i(0, 3)
	var wall_point := (Vector2(wall_cell) + Vector2.ONE * 0.5) * DungeonCanvas.TILE_SIZE
	mouse.position = wall_point
	mouse.pressed = true
	canvas._gui_input(mouse)
	mouse.pressed = false
	canvas._gui_input(mouse)
	assert(data.get_terrain(wall_cell.x, wall_cell.y) == "wall")
	assert(data.terrain_style_at("wall", wall_cell) == RUINED_WALL)
	assert(editor.get("_undo_stack").size() == history_count + 1)
	var painted_wall := data.to_dict().duplicate(true)
	editor.call("_undo_edit")
	assert(data.to_dict() == before_wall)
	editor.call("_redo_edit")
	assert(data.to_dict() == painted_wall)
	saved = DungeonMap.from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))
	assert(saved != null and saved.terrain_styles() == data.terrain_styles())
	assert(floor_button.tooltip_text == "Мелкая брусчатка")
	floor_button.pressed.emit()
	assert(floor_menu.is_item_checked(cobble_index))
	floor_menu.id_pressed.emit(floor_menu.get_item_id(cobble_index))
	floor_menu.hide()
	var touch_cell := Vector2i(4, 3)
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = (Vector2(touch_cell) + Vector2.ONE * 0.5) * DungeonCanvas.TILE_SIZE
	touch.pressed = true
	canvas._gui_input(touch)
	touch.pressed = false
	canvas._gui_input(touch)
	assert(data.terrain_style_at("floor", touch_cell) == COBBLESTONE)
	buttons["hand"].pressed.emit()
	assert(floor_button.tooltip_text == "Мелкая брусчатка")
	assert(floor_button.icon == TerrainStyleCatalog.icon(COBBLESTONE))
	assert(wall_button.icon == TerrainStyleCatalog.icon(RUINED_WALL))
	assert(wall_button.tooltip_text == "Разрушенная стена")
	wall_button.pressed.emit()
	assert(wall_menu.is_item_checked(ruined_index))
	wall_menu.id_pressed.emit(wall_menu.get_item_id(0))
	wall_menu.hide()
	assert(wall_button.tooltip_text == "Древняя каменная стена")
	assert(wall_button.icon == TerrainStyleCatalog.icon(TerrainStyleCatalog.default_id("wall")))
	assert(data.terrain_style_at("wall", wall_cell) == RUINED_WALL)
	floor_button.pressed.emit()
	floor_menu.id_pressed.emit(floor_menu.get_item_id(0))
	floor_menu.hide()
	assert(floor_button.tooltip_text == "Старая каменная кладка")
	canvas.call("_edit_at", point, false)
	canvas.finish_edit_stroke()
	assert(data.terrain_style_at("floor", cell) == TerrainStyleCatalog.default_id("floor"))
	assert(data.terrain_style_at("floor", touch_cell) == COBBLESTONE)
	var original_size := root.size
	var original_scale := root.content_scale_size
	var map_section := floor_button.get_parent().get_parent().get_parent()
	if not floor_button.is_visible_in_tree():
		map_section.get_node("Header").pressed.emit()
	for extent in [Vector2i(1280, 800), Vector2i(800, 520), Vector2i(480, 320), Vector2i(360, 640)]:
		root.content_scale_size = extent
		root.size = extent
		for i in range(5):
			await process_frame
		for kind in ["floor", "wall"]:
			buttons[kind].pressed.emit()
			await process_frame
			var menu: PopupMenu = menus[kind]
			assert(menu == (floor_menu if kind == "floor" else wall_menu))
			assert(menu.visible)
			assert(root.get_visible_rect().grow(1.0).encloses(Rect2(Vector2(menu.position), Vector2(menu.size))), str([extent, menu.position, menu.size]))
			menu.hide()
			await process_frame
	root.content_scale_size = original_scale
	root.size = original_size
	editor.queue_free()
	await process_frame
	storage.cleanup()
