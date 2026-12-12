extends SceneTree

## Компоновка и привязка команд редактора не должны ломать карту и режимы.
func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor_scene: PackedScene = load("res://scenes/editor.tscn")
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
	assert(settings_menu.get_index() == file_menu.get_index() + 1)
	assert(not settings_menu is MenuButton)
	var brand := toolbar.get_node("EditorBrand") as Label
	assert(brand != null)
	assert(brand.autowrap_mode == TextServer.AUTOWRAP_OFF)
	assert(brand.tooltip_text == "DUNGEON / ARCHITECT")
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
	assert(not toolbar.has_node("TestingMenu"))
	await _test_generator_toolbar(editor, toolbar, generator_menu)

	var workspace := editor.get_node("EditorLayout/EditorWorkspace") as HBoxContainer
	var palette := workspace.get_node("PalettePanel") as PanelContainer
	var map_view := workspace.get_node("MapViewport") as Control
	assert(palette != null and map_view != null)
	assert(workspace.get_child_count() == 2)
	assert(workspace.get_child(0) == map_view)
	assert(workspace.get_child(1) == palette)
	assert(map_view.get_node("ViewportActions") != null)
	var palette_layout := palette.get_node("PaletteLayout") as VBoxContainer
	var tools_grid := palette_layout.get_node("ToolsGrid") as GridContainer
	var palette_scroll := palette_layout.get_node("PaletteScroll") as ScrollContainer
	var palette_content := palette_scroll.get_node("PaletteContent") as VBoxContainer
	assert(palette_content != null and tools_grid != null)
	assert(tools_grid.get_index() < palette_scroll.get_index())
	assert(not palette_content.has_node("ToolsSection"))
	assert(tools_grid.is_visible_in_tree())
	assert(palette_content.get_node("MonstersSection/Header") != null)
	var boss_grid := palette_content.get_node("BossesSection/Content/BossesGrid") as GridContainer
	assert(boss_grid != null)
	var expected_bosses: int = 0
	for monster_id in MonsterCatalog.list_placeable_ids():
		if MonsterCatalog.get_monster(monster_id).rank == MonsterDefinition.Rank.BOSS:
			expected_bosses += 1
	assert(boss_grid.get_child_count() == expected_bosses)
	var palette_buttons: Dictionary = editor.get("_palette_buttons")
	assert((palette_buttons["hand"] as Button).get_parent() == tools_grid)
	assert((palette_buttons["erase"] as Button).get_parent() == tools_grid)
	palette_content.custom_minimum_size.y = palette_scroll.size.y + 300.0
	await process_frame
	await process_frame
	var tools_position := tools_grid.global_position
	palette_scroll.scroll_vertical = 200
	await process_frame
	assert(palette_scroll.scroll_vertical > 0)
	assert(tools_grid.global_position.is_equal_approx(tools_position))
	assert(tools_grid.is_visible_in_tree())
	palette_scroll.scroll_vertical = 0
	palette_content.custom_minimum_size.y = 0.0
	assert((palette_buttons["monster:kadavr"] as Button).get_parent() == boss_grid)
	assert((palette_buttons["monster:rabbit_symbiont"] as Button).get_parent() == boss_grid)
	assert(not palette_buttons.has("monster:rabbit_cadaver"))
	for monster_id in MonsterCatalog.list_placeable_ids():
		assert((palette_buttons["monster:" + monster_id] as Button).icon == MonsterTierIcon.compose(MonsterCatalog.definition(monster_id)))
	var bosses_header := palette_content.get_node("BossesSection/Header") as Button
	var bosses_content := palette_content.get_node("BossesSection/Content") as Control
	assert(not bosses_content.visible)
	bosses_header.pressed.emit()
	assert(bosses_content.visible)
	bosses_header.pressed.emit()
	assert(not bosses_content.visible)

	var settings_dialog := editor.get_node("MapSettingsDialog") as AcceptDialog
	var tabs := settings_dialog.get_node("SettingsTabs") as TabContainer
	assert(tabs.get_tab_count() == 4)
	assert(tabs.get_tab_title(2) == "Кампания")
	assert(tabs.get_tab_title(3) == "Читы")
	assert(tabs.get_tab_title(1) == "Тестирование")
	var test_panel: EditorTestHeroPanel = tabs.get_node("Тестирование") as EditorTestHeroPanel
	assert(test_panel != null and test_panel._tiles.size() == HeroCatalog.list_ids().size())
	assert(test_panel._party_buttons.size() == GameSession.MAX_PARTY_SIZE)
	for id in HeroCatalog.list_ids():
		var tile: HeroCatalogTile = test_panel._tiles[id]
		assert(tile.hero == HeroCatalog.get_hero(id) and tile.portrait.texture == tile.hero.portrait)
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
	assert(tabs.get_tab_title(0) == "Свойства карты")
	var properties := tabs.get_node("Свойства карты/MapPropertiesScroll/MapProperties") as VBoxContainer
	assert(properties != null and properties.get_child_count() == 4)
	assert(not properties.has_node("RandomPopulationSettings"))
	assert(not properties.has_node("RandomTreasureSettings"))
	assert(not properties.has_node("RandomTrapSettings"))
	var name_caption := properties.get_child(0) as Label
	var size_caption := properties.get_child(2) as Label
	var name_row := properties.get_node("MapNameRow") as HBoxContainer
	assert(name_row != null and name_row.get_child_count() == 2)
	var name_input := name_row.get_node("MapName") as LineEdit
	var random_button := name_row.get_node("RandomMapName") as Button
	assert(random_button != null and random_button.icon != null)
	var size_label := properties.get_node("MapSize") as Label
	assert(name_input != null and size_label != null)
	assert(name_caption.text == "Название карты" and size_caption.text == "Размер карты")
	assert(name_caption.autowrap_mode == TextServer.AUTOWRAP_OFF)
	assert(size_caption.autowrap_mode == TextServer.AUTOWRAP_OFF)
	assert(size_label.autowrap_mode == TextServer.AUTOWRAP_OFF)
	assert(name_input.size_flags_vertical == Control.SIZE_SHRINK_BEGIN)
	assert(name_input.custom_minimum_size.y == 44)
	assert(size_label.text.contains("только просмотр"))
	var current_map := editor.get("map_data") as DungeonMap
	assert(name_input.text == current_map.display_name)
	assert(size_label.text.begins_with("%d × %d" % [current_map.width, current_map.height]))
	settings_menu.pressed.emit()
	assert(settings_dialog.visible and tabs.current_tab == 0)
	assert(properties.get_child_count() == 7)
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
	assert(canvas != null)
	for monster_id in MonsterCatalog.list_placeable_ids():
		assert(canvas._monster_map_texture({"properties": {"monster_id": monster_id}}) == MonsterCatalog.get_monster(monster_id).icon)
	for legacy_id in MonsterCatalog.LEGACY_IDS:
		assert(canvas._monster_map_texture({"properties": {"monster_id": legacy_id}}) == MonsterCatalog.get_monster(legacy_id).icon)
	assert(canvas._monster_map_texture({"properties": {"monster_id": "rabbit_cadaver"}}) == MonsterCatalog.get_monster("rabbit_symbiont").icon)
	for trap_id in TrapCatalog.list_ids():
		var trap: TrapDefinition = TrapCatalog.get_trap(trap_id)
		assert(canvas._trap_icons[trap_id] == trap.icon)
		assert(canvas._door_trap_icons.has(trap_id) == trap.can_attach_to("door"))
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
	for dimensions: Vector2i in [Vector2i(1280, 800), Vector2i(1024, 600), Vector2i(800, 520), Vector2i(480, 320), Vector2i(360, 640)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		for i in range(5):
			await process_frame
		var available := root.get_visible_rect().grow(1.0)
		assert(available.encloses(toolbar.get_global_rect()))
		for item: Control in toolbar.get_children():
			if item.is_visible_in_tree() and item is BaseButton:
				assert(available.encloses(item.get_global_rect()), str([dimensions, item.name, item.get_global_rect()]))
		assert(generator.is_visible_in_tree() and not generator.disabled and generator.icon != null)
		assert(generator.text == ("Генератор" if dimensions.x >= 900 else ""))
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
	assert(root.get_visible_rect().grow(1.0).encloses(Rect2(Vector2(popup.position), Vector2(popup.size))))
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
