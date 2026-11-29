extends SceneTree

const GATE := Vector2i(4, 3)
const ROOM := Vector2i(5, 3)
const ID := "secret_door"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_map_and_session()
	_test_party_detection()
	_test_generated_passages()
	await _test_editor()
	print("Secret passages: discovery, fog, opening, generated rooms, editor and save OK")
	quit()


func _map(difficulty: int = DungeonMap.DEFAULT_SECRET_DIFFICULTY, secret: bool = true) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(9, 7)
	for y in range(1, dungeon.height - 1):
		assert(dungeon.set_terrain(GATE.x, y, "wall"))
	assert(dungeon.set_terrain(GATE.x, GATE.y, "floor"))
	assert(dungeon.place_entity("player_spawn", 2, 3))
	assert(dungeon.place_entity("stairs_down", 1, 1))
	assert(dungeon.place_entity("door", GATE.x, GATE.y, {"lock_id": LockCatalog.UNLOCKED, "secret": secret, "secret_difficulty": difficulty}, ID))
	return dungeon


func _door(dungeon: DungeonMap) -> Dictionary:
	return dungeon.entities_at(GATE.x, GATE.y)[0]


func _test_map_and_session() -> void:
	var source := _map()
	var original := JSON.stringify(source.to_dict())
	var dungeon := DungeonMap.from_dict(JSON.parse_string(original))
	var door := _door(dungeon)
	assert(DungeonMap.is_secret_door(door) and DungeonMap.is_entity_hidden(door))
	assert(DungeonMap.secret_difficulty(door) == DungeonMap.DEFAULT_SECRET_DIFFICULTY)
	assert(LockCatalog.required_key(door) == LockCatalog.UNLOCKED)
	assert(not dungeon.set_door_lock(ID, "key"))
	assert(not dungeon.place_entity("chest", GATE.x, GATE.y))
	assert(not dungeon.move_existing("door", ID, GATE, Vector2i(2, 2)))
	var reach := DungeonReachability.analyze(dungeon)
	assert(not reach["reachable"].has(ROOM) and reach["possible"].has(ROOM))
	assert(DungeonDiagnostics.analyze(dungeon, reach).is_empty())
	var session := GameSession.start_for(dungeon, "petushan")
	session.hero.perception = 0
	session.hero.vision_bonus = 3
	session.hero.vision_phases = 10
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).moved)
	assert(session.player_pos == GATE + Vector2i.LEFT)
	assert(session.visible_terrain(GATE) == "wall" and not session.can_enter(GATE))
	assert(session.is_revealed(GATE.x, GATE.y) and not session.is_revealed(ROOM.x, ROOM.y))
	assert(not session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(not session.is_entity_removed(door))
	session.hero.perception = DungeonMap.secret_difficulty(door)
	var found := session.execute(GameAction.move(Vector2i.RIGHT))
	assert(found.accepted and not found.moved and found.stop_movement)
	assert(session.visible_terrain(GATE) == "floor" and session.can_enter(GATE))
	assert(not session.is_entity_hidden_from_hero(door) and not session.is_entity_removed(door))
	assert(not session.is_revealed(ROOM.x, ROOM.y))
	var other := DungeonMap.create_blank(7, 7)
	assert(other.place_entity("player_spawn", 2, 2))
	assert(session.enter_map(other))
	assert(session.discovered_secret_doors.is_empty())
	var maps := {dungeon.map_id: dungeon, other.map_id: other}
	var store := ProgressSaveStore.new("user://secret_passages_%d" % Time.get_ticks_usec())
	assert(store.save_game(session, maps), store.last_error)
	var loaded := store.load_game(maps)
	assert(loaded != null and loaded.enter_map(dungeon))
	assert(not loaded.is_entity_hidden_from_hero(door) and not loaded.is_entity_removed(door))
	loaded.hero.perception = 0
	assert(loaded.execute(GameAction.move(Vector2i.RIGHT)).moved)
	var inventory := loaded.carried_items.duplicate(true)
	assert(loaded.execute(GameAction.move(Vector2i.RIGHT)).moved)
	assert(loaded.player_pos == GATE and loaded.is_entity_removed(door))
	assert(loaded.carried_items == inventory and loaded.is_revealed(ROOM.x, ROOM.y))
	assert(store.save_game(loaded, maps), store.last_error)
	var reopened := store.load_game(maps)
	assert(reopened != null and reopened.is_entity_removed(door))
	assert(reopened.execute(GameAction.move(Vector2i.RIGHT)).moved)
	assert(reopened.player_pos == ROOM)
	var snapshot := reopened.progress_snapshot()
	var malformed := snapshot.duplicate(true)
	malformed["floors"][dungeon.map_id]["discovered_secret_doors"]["unknown"] = true
	assert(GameSession.from_progress_snapshot(malformed, maps) == null)
	for floor in snapshot["floors"].values():
		floor.erase("discovered_secret_doors")
	assert(GameSession.from_progress_snapshot(snapshot, maps) != null)
	assert(JSON.stringify(source.to_dict()) == original and JSON.stringify(dungeon.to_dict()) == original)
	for file in [ProgressSaveStore.SAVE_FILE, ProgressSaveStore.BACKUP_FILE]:
		DirAccess.remove_absolute(store.directory.path_join(file))
	DirAccess.remove_absolute(store.directory)


func _test_party_detection() -> void:
	var dungeon := _map()
	var session := GameSession.start_for_party(dungeon, ["petushan", "volcha", "burolom", "luma"], false, null, true)
	for member in session.party:
		member.perception = 0
	session.party[2].perception = DungeonMap.DEFAULT_SECRET_DIFFICULTY
	session.party[2].health = 0
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).moved)
	assert(session.is_entity_hidden_from_hero(_door(dungeon)))
	session.party.back().perception = DungeonMap.DEFAULT_SECRET_DIFFICULTY
	var result := session.execute(GameAction.move(Vector2i.RIGHT))
	assert(result.accepted and result.stop_movement and not result.moved)
	assert(not session.is_entity_hidden_from_hero(_door(dungeon)))


func _test_generated_passages() -> void:
	for profile_id in DungeonGenerationCatalog.list_ids():
		var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, 42)["parameters"]
		var result := DungeonGenerationService.generate(parameters)
		assert(result["ok"])
		var draft: DungeonGenerationDraft = result["draft"]
		assert(draft.secret_gates.size() == parameters.to_dict()["settings"]["secret_area_count"])
		var data := draft.map_data.to_dict()
		data["id"] = "secret_generated_" + profile_id
		data["name"] = "Generated"
		var dungeon := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data)))
		var session := GameSession.start_for(dungeon)
		session.hero.perception = 100
		var reach := DungeonReachability.analyze(dungeon)
		assert(reach["reachable"].has(draft.area_centers[draft.graph.exit_id]))
		for area_id in draft.secret_gates:
			var gate: Vector2i = draft.secret_gates[area_id]
			var secret := draft.area_centers[area_id]
			assert(not reach["reachable"].has(secret) and reach["possible"].has(secret))
			var path := _path(dungeon, session.player_pos, gate, secret, reach["reachable"])
			assert(not path.is_empty())
			for cell in path:
				var delta: Vector2i = cell - session.player_pos
				assert(session.move_by(delta.x, delta.y))
			assert(session.player_pos == secret)
			assert(session.is_entity_removed(dungeon.entities_at(gate.x, gate.y)[0]))


func _path(dungeon: DungeonMap, start: Vector2i, gate: Vector2i, target: Vector2i, reachable: Dictionary) -> Array[Vector2i]:
	var parents := {start: start}
	var pending: Array[Vector2i] = [start]
	var head := 0
	while head < pending.size() and not parents.has(target):
		var cell := pending[head]
		head += 1
		for direction in DungeonReachability.DIRECTIONS:
			var next: Vector2i = cell + direction
			if parents.has(next) or dungeon.get_terrain(next.x, next.y) != "floor" or next == dungeon.find_entity_position("stairs_down"):
				continue
			if cell != gate and not reachable.has(next) and next != gate and reachable.has(cell):
				continue
			parents[next] = cell
			pending.append(next)
	var path: Array[Vector2i] = []
	if parents.has(target):
		var cell := target
		while cell != start:
			path.push_front(cell)
			cell = parents[cell]
	return path


func _test_editor() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var dungeon := _map(0, false)
	editor.call("_set_map", dungeon)
	editor.call("_on_door_tapped", ID)
	var popup: DoorPropertiesPopup = editor.get("_door_popup")
	var secret: CheckBox = popup.get("_secret")
	var difficulty: SpinBox = popup.get("_difficulty")
	assert(not secret.disabled and not secret.button_pressed)
	secret.button_pressed = true
	difficulty.value = 9
	assert(popup.get("_selector").disabled)
	popup.call("_save")
	assert(DungeonMap.is_secret_door(_door(dungeon)) and DungeonMap.secret_difficulty(_door(dungeon)) == 9)
	editor.call("_undo_edit")
	assert(not DungeonMap.is_secret_door(_door(dungeon)))
	editor.call("_redo_edit")
	assert(DungeonMap.is_secret_door(_door(dungeon)))
	editor.call("_on_door_tapped", ID)
	assert(secret.button_pressed and difficulty.value == 9)
	popup.hide()
	editor.queue_free()
	await process_frame
	storage.cleanup()
