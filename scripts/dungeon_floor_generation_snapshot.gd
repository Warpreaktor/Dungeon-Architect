class_name DungeonFloorGenerationSnapshot
extends RefCounted


static func create(floor_map: DungeonMap, population: Dictionary, rewards: Dictionary = {}) -> DungeonMap:
	var snapshot := floor_map.copy_for_population()
	var entities := snapshot.entities
	for entity: Dictionary in population.get("instances", {}).values():
		var copy := entity.duplicate(true)
		copy.properties.erase(MonsterPopulationOrigin.KEY)
		entities.append(copy)
	for entity: Dictionary in rewards.get("instances", {}).values():
		var copy := entity.duplicate(true)
		copy.properties.erase(DungeonRewardSourceOrigin.KEY)
		entities.append(copy)
	snapshot.entities = entities
	return snapshot
