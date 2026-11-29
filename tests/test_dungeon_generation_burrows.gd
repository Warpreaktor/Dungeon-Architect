extends SceneTree


func _initialize() -> void:
	var signatures := {}
	var total := 0
	var bent := 0
	var junctions := 0
	var dead_ends := 0
	var catacomb_junctions := 0
	var catacomb_dead_ends := 0
	for seed_value in range(64):
		var draft := _generate(seed_value)
		var repeated := _generate(seed_value)
		assert(draft.map_data.to_dict() == repeated.map_data.to_dict())
		assert(draft.corridor_paths == repeated.corridor_paths)
		signatures[str(draft.map_data.terrain)] = true
		bent += _check_paths(draft)
		total += draft.corridor_paths.size()
		junctions += _junction_count(draft)
		dead_ends += _dead_end_count(draft)
		var catacombs := _generate(seed_value, {}, "catacombs")
		catacomb_junctions += _junction_count(catacombs)
		catacomb_dead_ends += _dead_end_count(catacombs)
		assert(_check_paths(catacombs) == 0)
	assert(signatures.size() == 64 and bent > total / 2.0)
	assert(junctions > catacomb_junctions and dead_ends > catacomb_dead_ends)
	_test_profile_effects()
	print("Burrows: OK (64 repeated seeds; bent corridors ", bent, "/", total, "; junctions ", junctions, "; optional dead ends ", dead_ends, "; catacombs junctions ", catacomb_junctions, ", dead ends ", catacomb_dead_ends, ")")
	quit()


func _generate(seed_value: int, changes: Dictionary = {}, profile_id: String = "burrows") -> DungeonGenerationDraft:
	var profile := DungeonGenerationCatalog.definition(profile_id)
	var old := {}
	for key in changes:
		old[key] = profile.get(key)
		profile.set(key, changes[key])
	var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, seed_value)
	for key in old:
		profile.set(key, old[key])
	assert(prepared["ok"])
	var result := DungeonGenerationService.generate(prepared["parameters"])
	assert(result["ok"], str(result))
	return result["draft"]


func _check_paths(draft: DungeonGenerationDraft) -> int:
	var bent := 0
	var settings: Dictionary = draft.parameters.to_dict()["settings"]
	assert(draft.corridor_paths.size() == draft.graph.transitions.size())
	for index in range(draft.corridor_paths.size()):
		var edge := draft.graph.transitions[index]
		var a: int = edge["from"]
		var b: int = edge["to"]
		var path := draft.corridor_paths[index]
		var start := draft.area_centers[a]
		var end := draft.area_centers[b]
		assert(Vector2i(path[0]) == start and Vector2i(path[-1]) == end)
		var distance := absi(end.x - start.x) + absi(end.y - start.y)
		var length := 0
		var seen := {}
		for point_index in range(path.size()):
			var cell := Vector2i(path[point_index])
			assert(not seen.has(cell))
			seen[cell] = true
			assert(draft.map_data.get_terrain(cell.x, cell.y) == "floor" or draft.secret_gates.values().has(cell))
			if not draft.area_rooms[a].has_point(cell) and not draft.area_rooms[b].has_point(cell):
				length += 1
			if point_index > 0:
				var step := cell - Vector2i(path[point_index - 1])
				assert(absi(step.x) + absi(step.y) == 1)
		assert(length >= settings["corridor_min_length"] and length <= settings["corridor_max_length"])
		if path.size() - 1 > distance:
			bent += 1
			assert(edge["kind"] != "secret")
			assert(path.size() - 1 - distance <= settings["corridor_bend_depth"] * 2)
			var direction := (end - start).sign()
			var cell := start + direction
			var obstructed := false
			while cell != end:
				if draft.map_data.get_terrain(cell.x, cell.y) == "wall":
					obstructed = true
				cell += direction
			assert(obstructed)
	assert(DungeonReachability.analyze(draft.map_data)["complete"])
	return bent


func _junction_count(draft: DungeonGenerationDraft) -> int:
	var count := 0
	for area in draft.graph.areas:
		if area["kind"] == "junction":
			count += 1
	return count


func _dead_end_count(draft: DungeonGenerationDraft) -> int:
	var degrees := PackedInt32Array()
	degrees.resize(draft.graph.areas.size())
	for edge in draft.graph.transitions:
		if edge["kind"] == "secret":
			continue
		degrees[edge["from"]] += 1
		degrees[edge["to"]] += 1
	var count := 0
	for area in draft.graph.areas:
		if area["kind"] != "secret" and not area["required"] and degrees[area["id"]] == 1:
			count += 1
	return count


func _test_profile_effects() -> void:
	var many_branches := 0
	var bent := 0
	var terminal := 0
	var nonterminal := 0
	for seed_value in range(32):
		var straight := _generate(seed_value, {"corridor_winding": 0.0})
		assert(_check_paths(straight) == 0)
		var winding := _generate(seed_value, {"corridor_winding": 1.0})
		bent += _check_paths(winding)
		var disabled := _generate(seed_value, {"corridor_bend_depth": 0, "corridor_winding": 1.0})
		assert(_check_paths(disabled) == 0 and disabled.graph.to_dict() == winding.graph.to_dict())
		var no_branches := _generate(seed_value, {"branch_chance": 0.0})
		assert(no_branches.graph.areas.size() == no_branches.graph.main_route.size() + no_branches.secret_gates.size())
		var branches := _generate(seed_value, {"branch_chance": 1.0})
		many_branches += branches.graph.areas.size() - branches.graph.main_route.size() - branches.secret_gates.size()
		var all_terminal := _generate(seed_value, {"branch_chance": 1.0, "dead_end_chance": 1.0})
		assert(_dead_end_count(all_terminal) == all_terminal.graph.areas.size() - all_terminal.graph.main_route.size() - all_terminal.secret_gates.size())
		terminal += _dead_end_count(all_terminal)
		nonterminal += _dead_end_count(_generate(seed_value, {"branch_chance": 1.0, "dead_end_chance": 0.0}))
		_check_paths(_generate(seed_value, {"corridor_max_length": 6}))
	assert(bent > 0 and many_branches > 0 and terminal > nonterminal)
	var profile := DungeonGenerationCatalog.definition("burrows").duplicate() as DungeonGenerationProfile
	profile.corridor_bend_depth = -1
	assert(profile.validation_error() == "invalid_corridor_bend_depth")
	profile.corridor_bend_depth = 1
	profile.corridor_min_length = 2
	assert(profile.validation_error() == "invalid_corridor_bend_depth")
