extends SceneTree

## Компоновка и привязка команд редактора не должны ломать карту и режимы.
func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor_scene: PackedScene = load("res://scenes/ui/editor/editor.tscn")
	var editor: Node = editor_scene.instantiate()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame

	var toolbar := editor.get_node("EditorLayout/EditorHeader/EditorToolbar") as HFlowContainer
	assert(toolbar != null)
	var file_menu := toolbar.get_node("FileMenu") as MenuButton
	var generator_menu := toolbar.get_node("GeneratorMenu") as MenuButton
	var settings_menu := toolbar.get_node("SettingsMenu") as Button
	var layers_menu := toolbar.get_node("LayersMenu") as MenuButton
	var issues_button := toolbar.get_node("IssuesToggle") as Button
	assert(file_menu != null and generator_menu != null and settings_menu != null and layers_menu != null)
	assert(issues_button != null and not issues_button.visible)
	assert(file_menu.get_popup().get_item_index(2) >= 0) # Новая карта
	assert(file_menu.get_popup().get_item_index(5) >= 0) # Экспорт JSON
	var generator_commands := generator_menu.get_popup()
	assert(generator_commands.item_count == 4)
	assert(generator_commands.get_item_text(0) == "Создать случайный лабиринт")
	assert(generator_commands.get_item_text(1) == "Заселить монстрами")
	assert(generator_commands.get_item_text(2) == "Наполнить объектами")
	assert(not generator_commands.is_item_disabled(0) and not generator_commands.is_item_disabled(1))
	assert(generator_commands.get_item_text(3) == "Расставить ловушки")
	assert(not generator_commands.is_item_disabled(2) and not generator_commands.is_item_disabled(3))
	for i in range(generator_commands.item_count):
		assert(file_menu.get_popup().get_item_index(generator_commands.get_item_id(i)) < 0)
	await _test_generator_toolbar(editor, toolbar, generator_menu)

	var settings_dialog := editor.get_node("MapSettingsDialog") as AcceptDialog
	var tabs := settings_dialog.get_node("SettingsTabs") as TabContainer
	assert(tabs.get_tab_count() == 4)
	var test_panel: EditorTestHeroPanel = tabs.get_node("Тестирование") as EditorTestHeroPanel
	assert(test_panel != null and test_panel._tiles.size() == HeroCatalog.list_ids().size())
	assert(test_panel._party_buttons.size() == GameSession.MAX_PARTY_SIZE)
	for id in HeroCatalog.list_ids():
		var tile: HeroCatalogTile = test_panel._tiles[id]
		assert(tile.hero == HeroCatalog.get_hero(id))
	test_panel.select_party([HeroCatalog.DEFAULT_HERO_ID])
	var alternate: String = ""
	for id in HeroCatalog.list_ids():
		if id != HeroCatalog.DEFAULT_HERO_ID:
			alternate = id
			break
	assert(not alternate.is_empty())
	(test_panel._tiles[alternate] as Button).pressed.emit()
	test_panel._swap_party(0, 1)
	assert(editor.get("_test_party_ids") == [alternate, HeroCatalog.DEFAULT_HERO_ID])
	var test_config := ConfigFile.new()
	assert(test_config.load(storage.SETTINGS_PATH) == OK)
	assert(test_config.get_value("editor", "test_party_ids") == [alternate, HeroCatalog.DEFAULT_HERO_ID])
	var properties := tabs.get_node("Свойства карты/MapPropertiesScroll/MapProperties") as VBoxContainer
	var name_row := properties.get_node("MapNameRow") as HBoxContainer
	var name_input := name_row.get_node("MapName") as LineEdit
	var random_button := name_row.get_node("RandomMapName") as Button
	assert(random_button != null and random_button.icon != null)
	var size_label := properties.get_node("MapSize") as Label
	assert(name_input != null and size_label != null)
	var current_map := editor.get("map_data") as DungeonMap
	assert(name_input.text == current_map.display_name)
	assert(size_label.text.begins_with("%d × %d" % [current_map.width, current_map.height]))
	settings_menu.pressed.emit()
	assert(settings_dialog.visible and tabs.current_tab == 0)
	assert(properties.get_node("RandomPopulationSettings") is EditorPopulationPanel)
	assert(properties.get_node("RandomTreasureSettings") is EditorTreasurePanel)
	assert(properties.get_node("RandomTrapSettings") is EditorTrapPanel)
	tabs.current_tab = 3
	var console_check := editor.get("_console_check") as CheckBox
	var was_open: bool = editor.get("_log_open")
	console_check.button_pressed = not was_open
	assert(editor.get("_log_open") == not was_open)
	editor.call("_set_console_from_game_menu", was_open)
	assert(console_check.button_pressed == was_open)
	var developer_check := editor.get("_developer_check") as CheckBox
	if DeveloperMode.is_available():
		assert(developer_check != null)
		var was_enabled := DeveloperMode.is_enabled()
		developer_check.button_pressed = not was_enabled
		assert(DeveloperMode.is_enabled() == not was_enabled)
		developer_check.button_pressed = was_enabled
		assert(DeveloperMode.is_enabled() == was_enabled)
	else:
		assert(developer_check == null)
	settings_dialog.hide()
	settings_menu.pressed.emit()
	assert(settings_dialog.visible and tabs.current_tab == 0)
	settings_dialog.hide()
	name_input.text = "Карта из окна настроек"
	name_input.text_changed.emit(name_input.text)
	assert(current_map.display_name == name_input.text)
	assert(bool(editor.get("is_dirty")))
	var old_name := name_input.text
	var old_id: String = current_map.map_id
	random_button.pressed.emit()
	assert(name_input.text != old_name)
	assert(current_map.display_name == name_input.text)
	assert(current_map.map_id == old_id)
	assert(not bool(editor.get("is_dirty")))
	assert(FileAccess.file_exists(storage.directory.path_join(old_id + ".json")))
	var party_panel: EditorPartyRulesPanel = editor.get("_party_rules_panel") as EditorPartyRulesPanel
	party_panel.show_rules(current_map.metadata)
	for id in party_panel._selectors:
		party_panel._selectors[id].select(EditorPartyRulesPanel.Access.REQUIRED if id == HeroCatalog.DEFAULT_HERO_ID else EditorPartyRulesPanel.Access.BLOCKED)
	party_panel._apply()
	var saved_map: DungeonMap = DungeonMap.from_dict(JSON.parse_string(FileAccess.get_file_as_string(storage.directory.path_join(old_id + ".json"))))
	assert(HeroPartyRules.from_metadata(saved_map.metadata).required_ids == [HeroCatalog.DEFAULT_HERO_ID])
	for selector in party_panel._selectors.values():
		selector.select(EditorPartyRulesPanel.Access.AVAILABLE)
	party_panel._apply()
	assert(not current_map.metadata.has(HeroPartyRules.METADATA_KEY))

	var reach_index := layers_menu.get_popup().get_item_index(1)
	var grid_index := layers_menu.get_popup().get_item_index(2)
	assert(not layers_menu.get_popup().is_item_checked(reach_index))
	editor.call("_on_view_option_selected", 1)
	assert(layers_menu.get_popup().is_item_checked(reach_index))
	editor.call("_on_view_option_selected", 1)
	assert(not layers_menu.get_popup().is_item_checked(reach_index))
	assert(layers_menu.get_popup().is_item_checked(grid_index))
	editor.call("_on_view_option_selected", 2)
	assert(not layers_menu.get_popup().is_item_checked(grid_index))

	var issues_dialog := editor.get_node("IssuesDialog") as PopupPanel
	editor.call("_on_view_option_selected", 1)
	assert(issues_button.visible)
	editor.call("_open_issues_dialog")
	assert(issues_dialog.visible)
	editor.call("_on_view_option_selected", 1)
	assert(not issues_button.visible and not issues_dialog.visible)

	var canvas: DungeonCanvas = editor.get("_canvas") as DungeonCanvas
	var snapshot: Dictionary = canvas.capture_edit_state()
	var edit_cell := Vector2i(1, 1)
	var original_entities: Array = current_map.entities_at(edit_cell.x, edit_cell.y).duplicate(true)
	current_map.set_terrain(edit_cell.x, edit_cell.y, "wall")
	assert(current_map.set_terrain(edit_cell.x, edit_cell.y, "floor"))
	assert(current_map.place_entity("trigger", edit_cell.x, edit_cell.y))
	var changed: Dictionary = canvas.capture_edit_state()
	assert(current_map.entities_at(edit_cell.x, edit_cell.y).size() == 1)
	canvas.restore_edit_state(snapshot)
	assert(current_map.entities_at(edit_cell.x, edit_cell.y) == original_entities)
	canvas.restore_edit_state(changed)
	assert(current_map.entities_at(edit_cell.x, edit_cell.y).size() == 1)
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Editor UI: map settings dialog, compact panels and diagnostics OK")
	quit()


func _test_generator_toolbar(editor: Node, toolbar: HFlowContainer, generator: MenuButton) -> void:
	var original_size := root.size
	var original_scale := root.content_scale_size
	var original_state: Dictionary = editor.map_data.to_dict().duplicate(true)
	root.content_scale_size = Vector2i(360, 640)
	root.size = Vector2i(360, 640)
	for i in range(5):
		await process_frame
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = generator.get_global_rect().get_center()
	mouse.global_position = mouse.position
	mouse.pressed = true
	root.push_input(mouse)
	await process_frame
	mouse.pressed = false
	root.push_input(mouse)
	await process_frame
	var popup := generator.get_popup()
	assert(popup.visible)
	popup.hide()
	await process_frame
	var touch := InputEventScreenTouch.new()
	touch.position = generator.get_global_rect().get_center()
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	touch.pressed = false
	Input.parse_input_event(touch)
	await process_frame
	assert(popup.visible)
	popup.hide()
	assert(editor.map_data.to_dict() == original_state)
	root.content_scale_size = original_scale
	root.size = original_size
	for i in range(5):
		await process_frame
