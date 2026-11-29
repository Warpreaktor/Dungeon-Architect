extends SceneTree


func _initialize() -> void:
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var original := profile.settings_for(profile.default_size)
	var signatures := {}
	var room_sizes := {}
	var corridor_sizes := {}
	var rooms := 0
	var room_cells := 0
	var edges := 0
	var corridor_cells := 0
	for seed_value in range(64):
		var draft := _generate(seed_value)
		var repeated := _generate(seed_value)
		assert(draft.map_data.to_dict() == repeated.map_data.to_dict())
		assert(draft.area_rooms == repeated.area_rooms)
		signatures[str(draft.map_data.terrain)] = true
		var settings: Dictionary = draft.parameters.to_dict()["settings"]
		var reachable: Dictionary = DungeonReachability.analyze(draft.map_data)["reachable"]
		for area in draft.graph.areas:
			var id: int = area["id"]
			var room := draft.area_rooms[id]
			assert(room.has_point(draft.area_centers[id]))
			if area["kind"] == "junction":
				assert(room.size == Vector2i.ONE)
				continue
			rooms += 1
			room_cells += room.get_area()
			room_sizes[room.size] = true
			assert(room.size.x >= settings["room_min_size"] and room.size.y >= settings["room_min_size"])
			assert(room.size.x <= settings["room_max_size"] and room.size.y <= settings["room_max_size"])
			for y in range(room.position.y, room.end.y):
				for x in range(room.position.x, room.end.x):
					assert(reachable.has(Vector2i(x, y)) != (area["kind"] == "secret"))
		for transition in draft.graph.transitions:
			var length := _corridor_length(draft, transition)
			assert(length >= settings["corridor_min_length"] and length <= settings["corridor_max_length"])
			corridor_sizes[length] = true
			edges += 1
			corridor_cells += length
	assert(signatures.size() == 64 and room_sizes.size() >= 8 and corridor_sizes.size() >= 3)
	assert(float(room_cells) / rooms > float(profile.room_min_size * profile.room_min_size))
	_test_profile_effects(profile)
	assert(profile.settings_for(profile.default_size) == original)
	print("Catacombs: OK (64 repeated seeds, ", room_sizes.size(), " room sizes, ", corridor_sizes.size(), " corridor lengths; mean room cells ", float(room_cells) / rooms, ", mean corridor cells ", float(corridor_cells) / edges, ")")
	quit()


func _generate(seed_value: int, changes: Dictionary = {}) -> DungeonGenerationDraft:
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var old := {}
	for key in changes:
		old[key] = profile.get(key)
		profile.set(key, changes[key])
	var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", seed_value)
	for key in old:
		profile.set(key, old[key])
	assert(prepared["ok"])
	var result := DungeonGenerationService.generate(prepared["parameters"])
	assert(result["ok"], str(result))
	return result["draft"]


func _corridor_length(draft: DungeonGenerationDraft, transition: Dictionary) -> int:
	var a: int = transition["from"]
	var b: int = transition["to"]
	var cell := draft.area_centers[a]
	var end := draft.area_centers[b]
	var direction := (end - cell).sign()
	var length := 0
	while cell != end:
		assert(draft.map_data.get_terrain(cell.x, cell.y) == "floor")
		if not draft.area_rooms[a].has_point(cell) and not draft.area_rooms[b].has_point(cell):
			length += 1
		cell += direction
	return length


func _room_count(draft: DungeonGenerationDraft) -> int:
	var count := 0
	for area in draft.graph.areas:
		if area["kind"] == "room":
			count += 1
	return count


func _test_profile_effects(profile: DungeonGenerationProfile) -> void:
	var sparse_rooms := 0
	var dense_rooms := 0
	var branched := 0
	var missing_corners := 0
	for seed_value in range(32):
		var sparse := _generate(seed_value, {"room_density": 0.0})
		var dense := _generate(seed_value, {"room_density": 1.0})
		sparse_rooms += _room_count(sparse)
		dense_rooms += _room_count(dense)
		var no_branches := _generate(seed_value, {"branch_chance": 0.0})
		assert(no_branches.graph.areas.size() == no_branches.graph.main_route.size() + no_branches.secret_gates.size())
		var all_branches := _generate(seed_value, {"branch_chance": 1.0})
		branched += all_branches.graph.areas.size() - all_branches.graph.main_route.size()
		var small_rooms := _generate(seed_value, {"room_max_size": profile.room_min_size})
		for room in small_rooms.area_rooms:
			assert(room.size == Vector2i.ONE or room.size == Vector2i.ONE * profile.room_min_size)
		var irregular := _generate(seed_value, {"room_shape": "irregular"})
		for room in irregular.area_rooms:
			if room.size.x >= 3 and room.size.y >= 3 and irregular.map_data.get_terrain(room.position.x, room.position.y) == "wall":
				missing_corners += 1
		var shorter := _generate(seed_value, {"corridor_max_length": 6})
		for edge in shorter.graph.transitions:
			assert(_corridor_length(shorter, edge) <= 6)
		assert(DungeonReachability.analyze(shorter.map_data)["complete"])
	assert(dense_rooms > sparse_rooms and branched > 0 and missing_corners > 0)
	var invalid := profile.duplicate() as DungeonGenerationProfile
	invalid.room_slot_size = invalid.room_min_size - 1
	assert(invalid.validation_error() == "invalid_room_slot_size")
