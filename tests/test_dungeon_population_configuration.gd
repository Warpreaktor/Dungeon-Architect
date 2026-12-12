extends SceneTree

const KEY := DungeonPopulationConfiguration.METADATA_KEY


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_model()
	await _test_editor()
	print("Dungeon population configuration: OK")
	quit()


func _test_model() -> void:
	var source := DungeonMap.create_blank(20, 20)
	assert(source.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(source.place_entity("monster", 5, 5, {"monster_id": "skeleton"}, "manual"))
	assert(source.place_population_monster(["skeleton", "hunter"], Vector2i(10, 10), "auto"))
	var legacy := source.to_dict().duplicate(true)
	var restored := DungeonMap.from_dict(legacy)
	assert(restored != null and not restored.random_population_configuration().enabled)
	assert(restored.to_dict() == legacy and not restored.metadata.has(KEY))
	var prepared := DungeonPopulationParameters.prepare("inferno", {"distribution_id": "progressive", "density": 0.123456789012345, "monster_weights": {"skeleton": 3.123456789012345, "kadavr": 1.0}, "monster_limits": {"skeleton": 4, "kadavr": 1}, "max_monsters": 9})
	var parameters: DungeonPopulationParameters = prepared["parameters"]
	assert(source.set_random_population_configuration(true, parameters))
	assert(not source.set_random_population_configuration(true, parameters))
	assert(source.entities == legacy["entities"] and source.terrain == legacy["terrain"])
	var config := source.random_population_configuration()
	assert(config.enabled and config.parameters.to_dict() == parameters.to_dict())
	var raw: Dictionary = source.to_dict().duplicate(true)
	assert(raw["metadata"][KEY].keys().size() == 2 and raw["metadata"][KEY]["parameters"].keys().size() == 2)
	assert(not raw["metadata"][KEY].has("seed") and not raw["metadata"][KEY].has("encounters"))
	var decoded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(raw, "", true, true)))
	assert(decoded != null and decoded.random_population_configuration().enabled)
	assert(decoded.random_population_configuration().parameters.to_dict() == parameters.to_dict())
	assert(source.copy_for_population().random_population_configuration().parameters.to_dict() == parameters.to_dict())
	var old_raw := raw.duplicate(true)
	old_raw["metadata"][KEY]["parameters"]["settings"].erase("encounter_density")
	old_raw["metadata"][KEY]["parameters"]["settings"].erase("room_area_weight")
	old_raw["metadata"][KEY]["parameters"]["settings"].erase("distribution_id")
	var old_map := DungeonMap.from_dict(old_raw)
	var old_configuration := old_map.random_population_configuration()
	assert(old_configuration.enabled and old_map.to_dict() == old_raw)
	assert(old_configuration.parameters.to_dict()["settings"]["encounter_density"] == -1.0)
	assert(old_configuration.parameters.to_dict()["settings"]["distribution_id"] == DungeonDistributionCatalog.DEFAULT_PROFILE_ID)
	assert(old_configuration.parameters.to_dict()["settings"]["density"] == parameters.to_dict()["settings"]["density"])
	assert(source.set_random_population_configuration(false, parameters))
	assert(not source.random_population_configuration().enabled and source.random_population_configuration().parameters.to_dict() == parameters.to_dict())
	assert(source.set_random_population_configuration(true, source.random_population_configuration().parameters))
	var bad_parameters: Array = [null, [], {}, {"profile_id": "unknown", "settings": parameters.to_dict()["settings"]}, {"profile_id": "inferno", "settings": {}}, {"profile_id": "inferno", "settings": parameters.to_dict()["settings"], "seed": "42"}]
	for key in ["distribution_id", "density", "max_group_size", "monster_weights", "monster_limits"]:
		var invalid := parameters.to_dict()
		invalid["settings"][key] = null
		bad_parameters.append(invalid)
	var unknown := parameters.to_dict()
	unknown["settings"]["monster_weights"]["unknown"] = 1
	bad_parameters.append(unknown)
	var invalid_configurations: Array = [null, true, [], {}, {"enabled": "true", "parameters": parameters.to_dict()}, {"enabled": true, "parameters": parameters.to_dict(), "seed": "42"}]
	for bad in bad_parameters:
		invalid_configurations.append({"enabled": true, "parameters": bad})
	for bad in invalid_configurations:
		var invalid := legacy.duplicate(true)
		invalid["metadata"][KEY] = bad
		var map_ref := DungeonMap.from_dict(invalid)
		assert(map_ref != null and not map_ref.random_population_configuration().enabled)
		assert(map_ref.to_dict() == invalid, str(bad))
		assert(map_ref.random_population_configuration().parameters != null)


func _test_editor() -> void:
	root.content_scale_size = Vector2i(1000, 650)
	root.size = Vector2i(1000, 650)
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := DungeonMap.create_blank(25, 25)
	assert(source.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(source.place_entity("monster", 5, 5, {"monster_id": "skeleton"}, "manual"))
	assert(source.place_population_monster(["skeleton", "hunter"], Vector2i(10, 10), "automatic"))
	source.metadata["custom"] = {"preserve": true}
	editor._set_map(source)
	editor._on_message_saved(Vector2i(2, 2), "Авторская правка")
	var initial := source.to_dict().duplicate(true)
	var undo: Array = editor._undo_stack.duplicate(true)
	var path: String = editor._current_map_save_path()
	var saved := FileAccess.get_file_as_bytes(path)
	assert(editor._population_settings_panel == null)
	editor._open_settings()
	var panel: EditorPopulationPanel = editor._population_settings_panel
	var dialog: AcceptDialog = editor._settings_dialog
	assert(not panel._enabled.button_pressed and not panel._form.visible)
	panel._enabled.button_pressed = true
	dialog.hide()
	assert(source.to_dict() == initial and FileAccess.get_file_as_bytes(path) == saved)
	editor._open_settings()
	assert(not panel._enabled.button_pressed)
	for index in range(panel._profile.item_count):
		panel._profile.select(index)
		panel._profile.item_selected.emit(index)
		assert(panel._parameters.to_dict() == DungeonPopulationParameters.prepare(panel._profile.get_item_metadata(index))["parameters"].to_dict())
	panel._enabled.button_pressed = true
	DungeonPopulationSettingsForm.select_distribution(panel._distribution, "progressive")
	panel._distribution.item_selected.emit(panel._distribution.selected)
	panel._profile.item_selected.emit(panel._profile.selected)
	assert(panel._parameters.to_dict()["settings"]["distribution_id"] == "progressive")
	panel._advanced.button_pressed = true
	assert(panel._form.visible)
	panel._form._fields["max_monsters"].value = 7
	panel._form._fields["density"].value = 0.123
	panel._form._fields["encounter_density"].value = 0.05
	panel._form._fields["room_area_weight"].value = 0.75
	await process_frame
	assert(panel._form._encounter_limit.button_pressed)
	panel._form._encounter_limit.button_pressed = false
	assert(not panel._form._fields["encounter_density"].editable)
	assert(panel._form.collect_settings()["encounter_density"] == -1.0)
	panel._form._encounter_limit.button_pressed = true
	assert(panel._form._fields["encounter_density"].editable)
	await process_frame
	assert(is_equal_approx(panel._form.collect_settings()["encounter_density"], 0.05))
	panel._form._fields["group_probability"].value = 0.5
	for id in panel._form._species:
		panel._form._species[id]["enabled"].button_pressed = id in ["skeleton", "kadavr"]
	panel._form._species["skeleton"]["weight"].value = 2.5
	panel._form._species["skeleton"]["limit"].value = 4
	panel._form._species["kadavr"]["weight"].value = 1.0
	panel._form._species["kadavr"]["limit"].value = 1
	await process_frame
	panel._apply_button.pressed.emit()
	var applied := source.random_population_configuration()
	assert(applied.enabled and applied.parameters.to_dict()["settings"]["max_monsters"] == 7)
	assert(applied.parameters.to_dict()["settings"]["distribution_id"] == "progressive")
	assert(is_equal_approx(applied.parameters.to_dict()["settings"]["encounter_density"], 0.05))
	assert(is_equal_approx(applied.parameters.to_dict()["settings"]["room_area_weight"], 0.75))
	assert(applied.parameters.to_dict()["settings"]["monster_weights"] == {"skeleton": 2.5, "kadavr": 1.0})
	assert(applied.parameters.to_dict()["settings"]["monster_limits"] == {"skeleton": 4, "kadavr": 1})
	assert(source.entities == initial["entities"] and source.terrain == initial["terrain"] and source.metadata["custom"] == initial["metadata"]["custom"])
	assert(editor._undo_stack == undo and not editor.is_dirty)
	var reloaded: DungeonMap = editor._read_map(path)
	assert(reloaded.random_population_configuration().enabled and reloaded.random_population_configuration().parameters.to_dict() == applied.parameters.to_dict())
	var export_path: String = storage.directory.path_join("export.json")
	editor._export_to_path(export_path)
	assert(editor._read_map(export_path).random_population_configuration().parameters.to_dict() == applied.parameters.to_dict())
	dialog.hide()
	editor._load_from_path(export_path)
	reloaded = editor.map_data
	assert(reloaded != source and reloaded.random_population_configuration().parameters.to_dict() == applied.parameters.to_dict())
	editor._open_settings()
	assert(panel._enabled.button_pressed and panel._parameters.to_dict() == applied.parameters.to_dict())
	assert(DungeonPopulationSettingsForm.distribution_id(panel._distribution) == "progressive")
	panel._enabled.button_pressed = false
	panel._apply_button.pressed.emit()
	assert(not reloaded.random_population_configuration().enabled and reloaded.random_population_configuration().parameters.to_dict() == applied.parameters.to_dict())
	assert(reloaded.entities.size() == source.entities.size())
	dialog.hide()
	for dimensions in [Vector2i(1280, 800), Vector2i(800, 600), Vector2i(768, 1024), Vector2i(480, 320), Vector2i(360, 640)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		await process_frame
		editor._open_settings()
		panel._advanced.button_pressed = true
		await process_frame
		await process_frame
		assert(Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1).encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size))), str([dimensions, dialog.position, dialog.size]))
		var scroll: ScrollContainer = editor._map_properties_scroll
		assert(scroll.get_v_scroll_bar().visible and scroll.size.y > 0)
		scroll.ensure_control_visible(panel._apply_button)
		await process_frame
		assert(scroll.get_global_rect().grow(1).encloses(panel._apply_button.get_global_rect()), str([dimensions, dialog.size, scroll.get_global_rect(), panel._apply_button.get_global_rect()]))
		print("Map properties layout: ", dimensions, " dialog ", dialog.size)
		dialog.hide()
	var invalid := reloaded.to_dict().duplicate(true)
	invalid["metadata"][KEY] = {"enabled": true, "parameters": {"profile_id": "removed"}}
	var invalid_map := DungeonMap.from_dict(invalid)
	editor._set_map(invalid_map)
	editor._open_settings()
	assert(not panel._enabled.button_pressed)
	dialog.hide()
	assert(invalid_map.to_dict() == invalid)
	editor.queue_free()
	await process_frame
	storage.cleanup()
