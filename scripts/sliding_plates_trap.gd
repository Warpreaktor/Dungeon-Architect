class_name SlidingPlatesTrap
extends TrapDefinition


func activate_floor(session: GameSession, entity: Dictionary, deliberate_crossing: bool) -> bool:
	var state: String = session.trap_state(entity)
	if state == "discharged":
		return false
	var entity_id: String = str(entity["id"])
	if state == "armed" and deliberate_crossing:
		var all_avoided: bool = true
		for member in session._living_party_members():
			if not check(member, session.trap_random):
				all_avoided = false
		if all_avoided:
			session._append_trap_result("Ловушка «%s» преодолена." % display_name)
			return false
	session.revealed_traps[entity_id] = true
	var changes: Dictionary = switch_terrain(session, entity_id)
	if changes.is_empty():
		session._append_trap_result("Сдвигающиеся плиты заблокированы.")
		return false
	session._terrain_changes = changes
	var movements: Array[Dictionary] = []
	var shifted: bool = session.map_data.sliding_plates_is_shifted()
	for mark in session.map_data.sliding_plates_marks():
		var cell: Vector2i = SlidingPlates.mark_cell(mark)
		var operation: String = mark["operation"]
		if operation == SlidingPlates.TOGGLE:
			movements.append({"from": cell, "to": cell, "appearing": changes[cell] == "wall"})
		else:
			var target: Vector2i = cell + SlidingPlates.DIRECTIONS[operation]
			movements.append({"from": cell if shifted else target, "to": target if shifted else cell})
	session._trap_visual_events.append({"effect": visual_key(), "cell": session.player_pos, "changes": changes.duplicate(), "movements": movements})
	if state == "armed":
		AdventureRaidStatistics._increment(session._active_raid_statistics(), "traps_triggered", 1)
		session.disarmed_traps[entity_id] = true
		session.discharged_traps[entity_id] = true
	session._append_trap_result("Стены лабиринта сдвинулись.")
	return true



static func switch_terrain(session: GameSession, trigger_id: String) -> Dictionary:
	if session.map_data == null or trigger_id.is_empty() or trigger_id != session.map_data.sliding_plates_trigger_id() or session.is_party_defeated():
		return {}
	var changes := session.map_data.switch_sliding_plates(session.occupied_map_cells())
	if not changes.is_empty():
		session._refresh_visibility()
	return changes


func reserved_cells(map: DungeonMap) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for mark in map.sliding_plates_marks():
		result.append_array(SlidingPlates.reserved_cells(mark))
	return result


func reserves_cell(map: DungeonMap, cell: Vector2i) -> bool:
	return map.sliding_plates_reserves(cell)


func capture_map_state(map: DungeonMap, _entity: Dictionary) -> Dictionary:
	return {"shifted": map.sliding_plates_is_shifted()}


func restore_map_state(map: DungeonMap, _entity: Dictionary, state: Dictionary) -> bool:
	if state.size() != 1 or not state.get("shifted") is bool:
		return false
	return state.shifted == map.sliding_plates_is_shifted() or not map.switch_sliding_plates({}).is_empty()
