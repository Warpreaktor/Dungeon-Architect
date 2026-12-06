class_name AdventureBossEncounter
extends RefCounted

const ID_PREFIX := "adventure_boss_"


static func is_boss_id(monster_id: String) -> bool:
	var monster := MonsterCatalog.definition(monster_id)
	return monster != null and monster.rank == MonsterDefinition.Rank.BOSS and DungeonPopulationCatalog.is_eligible(monster_id) and MonsterCatalog.valid_encounter([monster])


static func exit_cell(map_ref: DungeonMap) -> Vector2i:
	var exit := DungeonPopulationGeometry.NO_CELL
	for entity in map_ref.entities:
		if not DungeonMap.is_exit(entity):
			continue
		if entity.type != "stairs_down" or exit != DungeonPopulationGeometry.NO_CELL or not DungeonMap.exit_target_id(entity).is_empty():
			return DungeonPopulationGeometry.NO_CELL
		exit = Vector2i(int(entity.x), int(entity.y))
	if exit == map_ref.find_entity_position("player_spawn") or map_ref.get_terrain(exit.x, exit.y) != "floor" or map_ref.sliding_plates_reserves(exit):
		return DungeonPopulationGeometry.NO_CELL
	for entity in map_ref.entities_at(exit.x, exit.y):
		if entity.type != "stairs_down":
			return DungeonPopulationGeometry.NO_CELL
	return exit


static func entity_id(seed_value: int) -> String:
	return ID_PREFIX + "%016x" % seed_value


static func is_guard(entity: Dictionary, map_ref: DungeonMap) -> bool:
	if map_ref == null or not str(entity.get("id", "")).begins_with(ID_PREFIX) or entity.get("type") != "monster" or MonsterPopulationOrigin.of(entity) != MonsterPopulationOrigin.SESSION:
		return false
	var suffix := str(entity.id).trim_prefix(ID_PREFIX)
	if suffix.length() != 16 or not suffix.is_valid_hex_number(false):
		return false
	var party := DungeonMap.monster_party_ids(entity)
	return party.size() == 1 and is_boss_id(party[0]) and Vector2i(int(entity.x), int(entity.y)) == exit_cell(map_ref)


static func add(population: Dictionary, map_ref: DungeonMap, monster_id: String, seed_value: int) -> bool:
	if monster_id.is_empty():
		return true
	var cell := exit_cell(map_ref)
	var id := entity_id(seed_value)
	if not is_boss_id(monster_id) or cell == DungeonPopulationGeometry.NO_CELL or population.cells.has(cell) or population.reserved_ids.has(id):
		return false
	GameSession._add_population_entity(population, GameSession._population_entity(id, [monster_id], cell))
	return true


static func matches(population: Dictionary, map_ref: DungeonMap, expected_id: String, seed_value: int) -> bool:
	var found := false
	for entity: Dictionary in population.get("instances", {}).values():
		var party := DungeonMap.monster_party_ids(entity)
		if not str(entity.id).begins_with(ID_PREFIX) and not party.any(is_boss_id):
			continue
		if found or expected_id.is_empty() or entity.id != entity_id(seed_value) or not is_guard(entity, map_ref) or party[0] != expected_id:
			return false
		found = true
	return found == not expected_id.is_empty()
