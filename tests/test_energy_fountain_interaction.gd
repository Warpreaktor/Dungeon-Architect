extends SceneTree

const KIND := EnergySourceCatalog.ENTITY_TYPE


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_session()
	_test_party()
	await _test_ui()
	print("Energy fountain interaction: confirmation, recipients, charges, save, floor transitions and UI OK")
	quit()


func _map() -> DungeonMap:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return dungeon


func _open(session: GameSession, id: String) -> GameActionResult:
	var result := session.execute(GameAction.interact_energy_source(id))
	assert(result.accepted and result.status == GameActionResult.Status.AWAITING_INPUT)
	assert(result.messages.size() == 1 and result.messages[0]["activation"] == "energy_source_choice")
	return result


func _test_session() -> void:
	var first := _map()
	var second := _map()
	assert(first.place_entity(KIND, 3, 2, {"uses": 2, "energy_amount": 2}))
	assert(first.place_entity(KIND, 2, 3, {"initially_depleted": true}))
	assert(first.place_entity(KIND, 5, 5))
	assert(second.place_entity(KIND, 3, 2))
	var fountain: Dictionary = first.entities_at(3, 2)[0]
	var depleted: Dictionary = first.entities_at(2, 3)[0]
	var id: String = fountain["id"]
	var original := JSON.stringify(first.to_dict())
	var maps := {first.map_id: first, second.map_id: second}
	var session := GameSession.start_for_party(first, ["volcha", "petushan"])
	var member := session.party[1]
	member.energy = maxi(member.definition.max_energy - 3, 0)
	var before := member.energy
	assert(not session.execute(GameAction.interact_energy_source(first.entities_at(5, 5)[0]["id"])).accepted)
	var request := _open(session, id)
	assert(request.messages[0]["selected_actor"] == 1 and request.messages[0]["select_actor"])
	assert(not session.progress_snapshot().is_empty())
	assert(not session.execute(GameAction.choose(request.interaction_id + 1, "restore_energy", 1)).accepted)
	assert(not session.execute(GameAction.choose(request.interaction_id, "restore_energy", 9)).accepted)
	assert(session.execute(GameAction.choose(request.interaction_id, "cancel")).accepted)
	assert(member.energy == before and session.energy_source_remaining(fountain) == 2)
	request = _open(session, id)
	assert(session.execute(GameAction.choose(request.interaction_id, "restore_energy", 0)).accepted)
	assert(member.energy == before and session.energy_source_remaining(fountain) == 2)
	request = _open(session, id)
	var result := session.execute(GameAction.choose(request.interaction_id, "restore_energy", 1))
	assert(result.accepted and not result.moved and result.messages[0]["activation"] == "energy_source_result")
	assert(member.energy == before + 2 and session.energy_source_remaining(fountain) == 1 and session.steps == 0)
	assert(not session.execute(GameAction.choose(request.interaction_id, "restore_energy", 1)).accepted)
	assert(session.energy_source_remaining(fountain) == 1)
	request = _open(session, depleted["id"])
	assert(not request.messages[0]["choices"].has("restore_energy"))
	assert(session.execute(GameAction.choose(request.interaction_id, "cancel")).accepted)
	assert(session.enter_map(second))
	assert(session.energy_source_remaining(second.entities_at(3, 2)[0]) == 1)
	var store := ProgressSaveStore.new("user://fountain_interaction_%d" % Time.get_ticks_usec())
	assert(store.save_game(session, maps), store.last_error)
	var loaded := store.load_game(maps)
	assert(loaded != null, store.last_error)
	assert(loaded.party[1].energy == before + 2)
	assert(loaded.enter_map(first))
	assert(loaded.energy_source_remaining(fountain) == 1)
	var move := loaded.execute(GameAction.move(Vector2i.RIGHT))
	assert(move.moved and move.status == GameActionResult.Status.AWAITING_INPUT)
	assert(loaded.party[1].energy == before + 2)
	assert(loaded.execute(GameAction.choose(move.interaction_id, "restore_energy", 1)).accepted)
	assert(loaded.party[1].energy == member.definition.max_energy and loaded.energy_source_remaining(fountain) == 0)
	var snapshot := loaded.progress_snapshot()
	var records: Dictionary = snapshot["floors"][first.map_id]["energy_sources"]
	assert(records[id]["applications"].size() == 2)
	assert(records[id]["applications"][1][0]["amount"] == 1)
	assert(store.save_game(loaded, maps), store.last_error)
	var restored := store.load_game(maps)
	assert(restored != null and restored.energy_source_remaining(fountain) == 0)
	assert(JSON.stringify(first.to_dict()) == original)
	var legacy := snapshot.duplicate(true)
	for floor in legacy["floors"].values():
		floor.erase("energy_sources")
	var migrated := GameSession.from_progress_snapshot(legacy, maps)
	assert(migrated != null and migrated.energy_source_remaining(fountain) == 2)
	for field in ["remaining", "capacity"]:
		var malformed := snapshot.duplicate(true)
		malformed["floors"][first.map_id]["energy_sources"][id][field] = -1
		assert(GameSession.from_progress_snapshot(malformed, maps) == null)
	var malformed := snapshot.duplicate(true)
	malformed["floors"][first.map_id]["energy_sources"]["unknown"] = records[id]
	assert(GameSession.from_progress_snapshot(malformed, maps) == null)
	for file in [ProgressSaveStore.SAVE_FILE, ProgressSaveStore.BACKUP_FILE]:
		DirAccess.remove_absolute(store.directory.path_join(file))
	DirAccess.remove_absolute(store.directory)


func _test_party() -> void:
	var dungeon := _map()
	assert(dungeon.place_entity(KIND, 3, 2, {"recipient": "party", "uses": 3, "energy_amount": 2}))
	var fountain: Dictionary = dungeon.entities_at(3, 2)[0]
	var id: String = fountain["id"]
	var session := GameSession.start_for_party(dungeon, ["volcha", "petushan", "burolom", "luma"], false, null, true)
	var request := _open(session, id)
	assert(not request.messages[0]["choices"].has("restore_energy"))
	assert(session.execute(GameAction.choose(request.interaction_id, "cancel")).accepted)
	session.party[0].energy = 0
	session.party[1].energy -= 1
	session.party[2].energy = 0
	session.party[2].health = 0
	request = _open(session, id)
	assert(not request.messages[0]["select_actor"])
	assert(session.execute(GameAction.choose(request.interaction_id, "restore_energy")).accepted)
	assert(session.party[0].energy == 2 and session.party[1].energy == session.party[1].definition.max_energy)
	assert(session.party[2].energy == 0 and session.energy_source_remaining(fountain) == 2)
	assert(session.progress_snapshot().is_empty())
	assert(GameSession.start_for(dungeon).energy_source_remaining(fountain) == 3)


func _test_ui() -> void:
	root.size = Vector2i(800, 520)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var dungeon := _map()
	assert(dungeon.place_entity(KIND, 3, 2, {"uses": 2}))
	editor.call("_set_map", dungeon)
	var heroes: Array[String] = ["volcha", "petushan", "burolom", "luma"]
	editor.set("_test_party_ids", heroes)
	editor.call("_start_play_mode")
	await process_frame
	var session: GameSession = editor.get("game_session")
	assert(session != null)
	session.hero.energy = 0
	var canvas: DungeonCanvas = editor.get("_canvas")
	var point := canvas.camera_offset + Vector2(3.5, 2.5) * DungeonCanvas.TILE_SIZE * canvas.zoom
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point
	mouse.pressed = true
	canvas._gui_input(mouse)
	mouse.pressed = false
	canvas._gui_input(mouse)
	var dialogue: GameDialogueView = editor.get("_game_dialogue")
	assert(dialogue.visible and dialogue._enter_portal_button.text == "Восстановить Энергию")
	await process_frame
	assert(dialogue._actor_buttons.size() == 4)
	assert(dialogue._card.size.x <= root.size.x and dialogue._card.size.y <= root.size.y)
	dialogue._actor_buttons[1].pressed.emit()
	assert(dialogue._enter_portal_button.disabled)
	dialogue._actor_buttons[0].pressed.emit()
	assert(not dialogue._enter_portal_button.disabled)
	dialogue._enter_portal_button.pressed.emit()
	assert(session.hero.energy > 0 and dialogue.visible and not dialogue.has_choices())
	dialogue.dismiss_by_player()
	session.hero.energy = 0
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = point
	touch.pressed = true
	canvas._gui_input(touch)
	touch.pressed = false
	canvas._gui_input(touch)
	assert(dialogue.has_choices())
	dialogue._cancel_button.pressed.emit()
	assert(not dialogue.visible and session.hero.energy == 0)
	assert(session.energy_source_remaining(dungeon.entities_at(3, 2)[0]) == 1)
	editor.queue_free()
	await process_frame
	storage.cleanup()
