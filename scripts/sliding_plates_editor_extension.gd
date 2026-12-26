extends TrapEditorExtension


func palette_group() -> Dictionary:
	return {
		"id": SlidingPlates.TOOL, "label": "Сдвигающиеся плиты", "icon": FramedIcon.compose(SlidingPlates.ICON_ART),
		"tools": [
			{"id": SlidingPlates.TRIGGER, "label": "Установочный триггер", "icon": FramedIcon.compose(SlidingPlates.TRIGGER_PLATE_ART), "drag": false},
			{"id": SlidingPlates.WALLS_TOOL, "label": "Сдвигающиеся стены", "icon": FramedIcon.compose(SlidingPlates.WALLS_TOOL_ART), "drag": false, "touch_release": true}
		]
	}


func apply_tool(map: DungeonMap, tool: String, cell: Vector2i, scope: Callable) -> Dictionary:
	var error: String
	if tool == SlidingPlates.TRIGGER:
		error = map.sliding_plates_trigger_error(cell)
		if error.is_empty() and scope.is_valid():
			error = placement_scope_error(map, scope.call())
		return {"changed": error.is_empty() and map.place_entity(SlidingPlates.TRIGGER, cell.x, cell.y), "error": error}
	if tool == SlidingPlates.WALLS_TOOL:
		error = map.cycle_sliding_plates_mark(cell)
		return {"changed": error.is_empty(), "error": error}
	return {"changed": false}


func marks(map: DungeonMap) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mark in map.sliding_plates_marks():
		var operation: String = mark.operation
		var direction: Vector2i = SlidingPlates.DIRECTIONS.get(operation, Vector2i.RIGHT)
		result.append({"cell": SlidingPlates.mark_cell(mark), "icon": SlidingPlates.FOUR_ARROWS_ART if operation == SlidingPlates.TOGGLE else SlidingPlates.DIRECTION_ARROW_ART, "angle": Vector2(direction).angle()})
	return result


func placement_scope_error(map: DungeonMap, scope: Dictionary) -> String:
	if not str(scope.get("error", "")).is_empty():
		return scope.error
	var ids: Array[String] = SlidingPlatesDiagnostics.scope_ids(map.map_id, scope.maps, scope.campaigns)
	return SlidingPlates.DUPLICATE_ERROR if DungeonMap.other_floor_has_sliding_plates(map.map_id, scope.maps, ids) else ""


func erase_mark(map: DungeonMap, cell: Vector2i) -> bool:
	return map.erase_sliding_plates_mark(cell)


func reservation_error(map: DungeonMap, cell: Vector2i) -> String:
	return SlidingPlates.MARK_RESERVED_ERROR if map.sliding_plates_reserves(cell) else ""


func candidate_error(map: DungeonMap, scope: Dictionary, official: bool) -> String:
	if not str(scope.get("error", "")).is_empty():
		if map.has_sliding_plates_trigger() or official:
			return scope.error
		var known_maps: Dictionary = scope.get("maps", {})
		var known_ids: Array[String] = SlidingPlatesDiagnostics.scope_ids(map.map_id, known_maps, {})
		return scope.error if DungeonMap.other_floor_has_sliding_plates(map.map_id, known_maps, known_ids) else ""
	var ids: Array[String] = SlidingPlatesDiagnostics.scope_ids(map.map_id, scope.maps, scope.campaigns)
	return SlidingPlatesDiagnostics.duplicate_error(ids, scope.maps)


func scope_issues(map: DungeonMap, scope: Dictionary) -> Array[Dictionary]:
	if str(scope.get("error", "")).is_empty():
		return SlidingPlatesDiagnostics.scope_issues(map.map_id, scope.maps, scope.campaigns, map.map_id)
	if map.has_sliding_plates_trigger():
		return [{"severity": "error", "message": scope.error, "icon": "wall", "cell": map.find_entity_position(SlidingPlates.TRIGGER)}]
	return []


func launch_error(map: DungeonMap, scope: Dictionary) -> String:
	if not str(scope.get("error", "")).is_empty():
		return ""
	return SlidingPlatesDiagnostics.launch_error(map.map_id, scope.maps, scope.campaigns)
