extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor := load("res://scenes/editor.tscn").instantiate() as Control
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var dungeon := _map("seed_test_first")
	var next := _map("seed_test_next")
	editor.call("_set_map", dungeon)
	editor.call("_on_canvas_edited")
	editor.call("_persist_current_map")
	var path: String = editor.call("_current_map_save_path")
	var original := dungeon.to_dict().duplicate(true)
	var original_bytes := FileAccess.get_file_as_bytes(path)
	assert(not original_bytes.is_empty())
	var undo: Array = editor.get("_undo_stack").duplicate(true)
	var redo: Array = editor.get("_redo_stack").duplicate(true)
	var panel: EditorTestHeroPanel = editor.get("_test_hero_panel")
	var field: LineEdit = panel._population_seed
	var party: Array[String] = [HeroCatalog.DEFAULT_HERO_ID]
	panel.select_party(party)
	assert(field.text.is_empty() and panel.population_seed_valid())
	var tabs: TabContainer = editor.get("_settings_tabs")
	var dialog: AcceptDialog = editor.get("_settings_dialog")
	var scroll: ScrollContainer = panel.get_node("TestPropertiesScroll")
	for dimensions in [Vector2i(1280, 800), Vector2i(800, 600), Vector2i(480, 320), Vector2i(360, 640)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		await process_frame
		editor.call("_open_settings")
		tabs.current_tab = tabs.get_tab_idx_from_control(panel)
		await process_frame
		await process_frame
		assert(field.is_visible_in_tree())
		scroll.ensure_control_visible(field)
		await process_frame
		assert(scroll.get_global_rect().grow(1).encloses(field.get_global_rect()), str([dimensions, scroll.get_global_rect(), field.get_global_rect()]))
		dialog.hide()
	editor.call("_open_settings")
	tabs.current_tab = tabs.get_tab_idx_from_control(panel)
	await process_frame
	for valid in ["-9223372036854775808", "9223372036854775807"]:
		field.text = valid
		assert(panel.population_seed_valid())
	for invalid in ["abc", "1.5", "9223372036854775808", "-9223372036854775809"]:
		field.text = invalid
		assert(not panel.population_seed_valid())
		editor.call("_start_play_mode")
		assert(not editor.get("is_play_mode") and editor.get("game_session") == null)
		assert(tabs.current_tab == tabs.get_tab_idx_from_control(panel))
	var value := -9007199254740993
	field.text = str(value)
	assert(panel.population_seed_valid())
	dialog.hide()
	editor.call("_start_play_mode")
	var trial: GameSession = editor.get("game_session")
	assert(trial != null and trial.is_editor_test)
	var report := trial.generation_report(dungeon.map_id)
	assert(report.run_seed == str(value) and report.stages.traps.status == "disabled")
	var console: RichTextLabel = editor.get("_log_console")
	assert(console.get_parsed_text().contains("seed %s" % value))
	assert(console.get_parsed_text().contains("traps:"))
	var generator: MenuButton = editor.get("_generator_menu")
	assert(not generator.is_visible_in_tree() and generator.disabled and not generator.get_popup().visible)
	for index in range(generator.get_popup().item_count):
		generator.get_popup().id_pressed.emit(generator.get_popup().get_item_id(index))
	assert(editor.get("_generation_popup") == null and editor.get("_population_popup") == null)
	var initial := trial.population_instances(dungeon.map_id)
	assert(not initial.is_empty())
	assert(trial.floor_state_snapshot()["population"]["seed"] == str(value))
	var result := DungeonPopulationService.generate(dungeon, dungeon.random_population_configuration().parameters, value, false, [Vector2i(1, 1)])
	assert(result["ok"] and result["draft"]["encounters"].size() == initial.size())
	for encounter: Dictionary in result["draft"]["encounters"]:
		var entity: Dictionary = initial[encounter["id"]]
		assert(Vector2i(entity["x"], entity["y"]) == encounter["cell"])
		assert(DungeonMap.monster_party_ids(entity) == encounter["party"])
	assert(trial.progress_snapshot().is_empty())
	assert(trial.enter_map(next))
	var next_report := trial.generation_report(next.map_id)
	assert(next_report.run_seed == str(value) and next_report.stages.monsters.status == "ok")
	var next_population := trial.population_instances(next.map_id)
	assert(not next_population.is_empty())
	assert(trial.enter_map(dungeon) and trial.population_instances(dungeon.map_id) == initial)
	assert(trial.generation_report(dungeon.map_id) == report)
	editor.call("_stop_play_mode", false)
	assert(generator.is_visible_in_tree() and not generator.disabled)
	assert(field.text == str(value))
	editor.call("_start_play_mode")
	var replay: GameSession = editor.get("game_session")
	assert(replay != trial and replay.population_instances(dungeon.map_id) == initial)
	assert(replay.enter_map(next) and replay.population_instances(next.map_id) == next_population)
	editor.call("_stop_play_mode", false)
	field.text = "0"
	editor.call("_start_play_mode")
	var zero: GameSession = editor.get("game_session")
	assert(zero != null and zero.floor_state_snapshot()["population"]["seed"] == "0")
	assert(zero.population_instances(dungeon.map_id) != initial)
	editor.call("_stop_play_mode", false)
	field.clear()
	assert(panel.population_seed_valid())
	editor.call("_start_play_mode")
	var random_trial: GameSession = editor.get("game_session")
	assert(random_trial != null and random_trial.population_instances(dungeon.map_id) != initial)
	editor.call("_stop_play_mode", false)
	assert(dungeon.to_dict() == original and FileAccess.get_file_as_bytes(path) == original_bytes)
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	var rng := RandomNumberGenerator.new()
	rng.seed = 987
	var before_rng := rng.state
	var fixed := GameSession.start_for_party(dungeon, party, false, rng, true, null, value)
	assert(fixed.population_instances(dungeon.map_id) == initial and rng.state == before_rng)
	assert(GameSession.start_for_party(dungeon, party, false, rng, false, null, value) == null)
	var live := GameSession.start_for_party(dungeon, party, false, rng)
	assert(live != null and not live.is_editor_test and live.population_instances(dungeon.map_id) != initial)
	assert(GameSession.start_for_party(dungeon, party, false, rng, true, null, "42") == null)
	var disabled := _map("seed_test_disabled", false)
	var disabled_test := GameSession.start_for_party(disabled, party, false, null, true, null, value)
	assert(disabled_test != null and disabled_test.population_instances(disabled.map_id).is_empty())
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon population test seed: OK")
	quit()


func _map(id: String, enabled: bool = true) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(19, 19)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(dungeon.place_entity("monster", 5, 5, {"monster_id": "skeleton"}, "manual"))
	assert(dungeon.place_entity("stairs_down", 17, 17, {}, "exit"))
	var prepared := DungeonPopulationParameters.prepare("inferno", {"distribution_id": "progressive", "max_monsters": 12, "monster_weights": {"hunter": 1.0}})
	assert(prepared["ok"])
	assert(dungeon.set_random_population_configuration(enabled, prepared["parameters"]))
	return dungeon
