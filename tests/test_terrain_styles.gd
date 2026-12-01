extends SceneTree

const COBBLESTONE := "small_cobblestone"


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
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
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
	var floor_menu: PopupMenu = menus["floor"]
	var wall_menu: PopupMenu = menus["wall"]
	assert(floor_button.tooltip_text == "Старая каменная кладка")
	assert(wall_button.tooltip_text == "Древняя каменная стена")
	assert(floor_button.icon == TerrainStyleCatalog.icon(TerrainStyleCatalog.default_id("floor")))
	assert(wall_button.icon == TerrainStyleCatalog.icon(TerrainStyleCatalog.default_id("wall")))
	var before := data.to_dict().duplicate(true)
	floor_button.pressed.emit()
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
	wall_button.pressed.emit()
	assert(wall_menu.visible and wall_menu.item_count >= 1)
	assert(wall_menu.get_item_text(0) == "Древняя каменная стена")
	wall_menu.id_pressed.emit(wall_menu.get_item_id(0))
	wall_menu.hide()
	assert(canvas.selected_tool == "wall")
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
			assert(menu.visible)
			assert(root.get_visible_rect().grow(1.0).encloses(Rect2(Vector2(menu.position), Vector2(menu.size))), str([extent, menu.position, menu.size]))
			menu.hide()
			await process_frame
	root.content_scale_size = original_scale
	root.size = original_size
	editor.queue_free()
	await process_frame
	storage.cleanup()
