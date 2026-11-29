extends SceneTree


func _initialize() -> void:
	var signatures := {}
	var cycles := 0
	var bypassed_route_edges := 0
	var catacomb_cycles := 0
	var burrow_cycles := 0
	for seed_value in range(64):
		var draft := _generate(seed_value)
		var repeated := _generate(seed_value)
		assert(draft.graph.to_dict() == repeated.graph.to_dict())
		assert(draft.map_data.to_dict() == repeated.map_data.to_dict())
		assert(draft.corridor_paths == repeated.corridor_paths)
		signatures[str(draft.map_data.terrain)] = true
		var stats := _check_alternatives(draft)
		cycles += stats.x
		bypassed_route_edges += stats.y
		catacomb_cycles += _cycle_count(_generate(seed_value, {}, "catacombs"))
		burrow_cycles += _cycle_count(_generate(seed_value, {}, "burrows"))
	assert(signatures.size() == 64)
	assert(cycles > catacomb_cycles and cycles > burrow_cycles and bypassed_route_edges > 0)
	_test_profile_effects()
	_test_validation()
	print("Interweaving: OK (64 repeated seeds; cycles ", cycles, "; bypassable route edges ", bypassed_route_edges, "; catacombs cycles ", catacomb_cycles, "; burrows cycles ", burrow_cycles, ")")
	quit()


func _generate(seed_value: int, changes: Dictionary = {}, profile_id: String = "interweaving") -> DungeonGenerationDraft:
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


func _cycle_count(draft: DungeonGenerationDraft) -> int:
	return draft.graph.transitions.size() - draft.graph.areas.size() + 1


func _check_alternatives(draft: DungeonGenerationDraft) -> Vector2i:
	var dungeon := draft.map_data
	var original := dungeon.to_dict().duplicate(true)
	var cycles := 0
	var bypassed := 0
	for index in range(draft.graph.transitions.size()):
		var edge := draft.graph.transitions[index]
		if edge["kind"] not in ["route", "bypass", "loop"]:
			continue
		var cut := _crossing(draft, index)
		assert(dungeon.get_terrain(cut.x, cut.y) == "floor")
		for other in range(draft.corridor_paths.size()):
			if other != index:
				assert(not draft.corridor_paths[other].has(Vector2(cut)))
		var had_entity := not dungeon.entities_at(cut.x, cut.y).is_empty()
		assert(dungeon.set_terrain(cut.x, cut.y, "wall"))
		var reachable: Dictionary = DungeonReachability.analyze(dungeon)["reachable"]
		var can_exit := reachable.has(draft.area_centers[draft.graph.exit_id])
		if edge["kind"] == "route":
			if can_exit:
				bypassed += 1
		else:
			assert(can_exit)
			for area in draft.graph.areas:
				if area["kind"] != "secret":
					assert(reachable.has(draft.area_centers[area["id"]]))
			cycles += 1
		assert(dungeon.set_terrain(cut.x, cut.y, "floor"))
		if had_entity:
			dungeon.entities = original["entities"].duplicate(true)
	assert(cycles == _cycle_count(draft) and dungeon.to_dict() == original)
	return Vector2i(cycles, bypassed)


func _crossing(draft: DungeonGenerationDraft, index: int) -> Vector2i:
	var edge := draft.graph.transitions[index]
	var a: Vector2i = draft.graph.areas[edge["from"]]["slot"]
	var b: Vector2i = draft.graph.areas[edge["to"]]["slot"]
	var axis := 0 if a.x != b.x else 1
	var length := draft.map_data.width if axis == 0 else draft.map_data.height
	var count := draft.graph.grid_size[axis]
	var gap: int = draft.parameters.to_dict()["settings"]["corridor_min_length"]
	var available := length - 2 - (count - 1) * gap
	var boundary := 1
	for slot in range(mini(a[axis], b[axis]) + 1):
		@warning_ignore("integer_division")
		boundary += available / count + (1 if slot < available % count else 0)
		if slot < mini(a[axis], b[axis]):
			boundary += gap
	for point in draft.corridor_paths[index]:
		var cell := Vector2i(point)
		if cell[axis] == boundary:
			return cell
	assert(false, "Missing physical crossing")
	return Vector2i(-1, -1)


func _test_profile_effects() -> void:
	var low := Vector2i.ZERO
	var high := Vector2i.ZERO
	var detours := Vector2i.ZERO
	for seed_value in range(24):
		var none := _generate(seed_value, {"loop_chance": 0.0})
		assert(_check_alternatives(none) == Vector2i.ZERO)
		low += _check_alternatives(_generate(seed_value, {"loop_chance": 0.15}))
		high += _check_alternatives(_generate(seed_value, {"loop_chance": 1.0}))
		var route_only := _generate(seed_value, {"branch_chance": 0.0, "bypass_chance": 1.0, "loop_chance": 1.0})
		detours += _check_alternatives(route_only)
		var no_bypass := _generate(seed_value, {"branch_chance": 0.0, "bypass_chance": 0.0, "loop_chance": 1.0})
		assert(_check_alternatives(no_bypass) == Vector2i.ZERO)
	assert(high.x > low.x and high.y > low.y)
	assert(detours.x > 0 and detours.y > 0)
	print("Loop probability (24 seeds): 15% ", low, "; 100% ", high, "; detours without branches ", detours)


func _test_validation() -> void:
	var draft := _generate(42, {"branch_chance": 0.0, "bypass_chance": 1.0, "loop_chance": 1.0})
	for edge in draft.graph.transitions:
		if edge["kind"] == "branch":
			edge["kind"] = "bypass"
			assert(draft.graph.validation_error() == "disconnected_area")
			return
	assert(false, "Missing detour branch")
