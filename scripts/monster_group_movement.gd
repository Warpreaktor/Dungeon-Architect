class_name MonsterGroupMovement
extends RefCounted

var radius: int = 0
var step_seconds: float = 0.0
var pause_seconds := Vector2.ZERO
var ethereal: bool = false


static func for_entity(entity: Dictionary, map: DungeonMap) -> MonsterGroupMovement:
	var definitions: Array[MonsterDefinition] = []
	for monster_id in DungeonMap.monster_party_ids(entity):
		definitions.append(MonsterCatalog.get_monster(monster_id))
	var result := for_definitions(definitions, map)
	if DungeonMap.is_entity_hidden(entity) or AdventureBossEncounter.is_guard(entity, map):
		result.radius = 0
	return result


static func for_definitions(definitions: Array[MonsterDefinition], map: DungeonMap) -> MonsterGroupMovement:
	var result := MonsterGroupMovement.new()
	if definitions.is_empty() or map == null:
		return result
	result.radius = 2147483647
	result.ethereal = true
	for definition in definitions:
		var ghost := definition.map_movement == MonsterDefinition.MapMovement.ETHEREAL
		var radius := maxi(map.width, map.height) if ghost else definition.movement_radius
		result.radius = mini(result.radius, radius)
		result.ethereal = result.ethereal and ghost
		var duration := GameSession.PLAYER_STEP_SECONDS * 2.0 if ghost else definition.movement_step_seconds
		result.step_seconds = maxf(result.step_seconds, duration)
		var pause := definition.movement_pause_seconds
		result.pause_seconds.x = maxf(result.pause_seconds.x, minf(pause.x, pause.y))
		result.pause_seconds.y = maxf(result.pause_seconds.y, maxf(pause.x, pause.y))
	return result


func sample_pause(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(pause_seconds.x, pause_seconds.y)
