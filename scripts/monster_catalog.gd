class_name MonsterCatalog
extends RefCounted

## Ресурсы монстров определяют характеристики и иконки, сущности карты хранят ID.
const MAX_ENCOUNTER_PARTICIPANTS: int = 4
const DEFAULT_MONSTER_ID := "rabbit_symbiont"
const DIRECTORY := "res://monsters"

## Старые карты с прежними видами монстров продолжают загружаться.
const LEGACY_IDS := {
	"small_monster": "rabbit_symbiont",
	"skeleton_guard": "skeleton"
}


static func list_ids() -> Array[String]:
	var ids: Array[String] = []
	for monster_id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(monster_id) != null:
			ids.append(monster_id)
	return ids


static func list_placeable_ids() -> Array[String]:
	var ids: Array[String] = []
	for monster_id in list_ids():
		if not is_bond_companion(monster_id):
			ids.append(monster_id)
	return ids


static func definition(monster_id: String) -> MonsterDefinition:
	var monster := ResourceCatalog.load_by_id(DIRECTORY, monster_id) as MonsterDefinition
	return monster if monster != null and monster.monster_id == monster_id else null


static func has(monster_id: String) -> bool:
	return definition(monster_id) != null


static func resolve_id(monster_id: String) -> String:
	var resolved: String = str(LEGACY_IDS.get(monster_id, monster_id))
	return resolved if has(resolved) else DEFAULT_MONSTER_ID


static func get_monster(monster_id: String) -> MonsterDefinition:
	return definition(resolve_id(monster_id))


static func from_entity(entity: Dictionary) -> MonsterDefinition:
	var properties: Dictionary = entity.get("properties", {})
	return get_monster(str(properties.get("monster_id", DEFAULT_MONSTER_ID)))


static func map_representative(entity: Dictionary) -> MonsterDefinition:
	return strongest_by_tier(DungeonMap.monster_party_ids(entity))


static func strongest_by_tier(party_ids: Array[String]) -> MonsterDefinition:
	var strongest: MonsterDefinition
	for id in party_ids:
		var monster := definition(id)
		if monster != null and (strongest == null or monster.tier > strongest.tier):
			strongest = monster
	return strongest


static func valid_encounter(monsters: Array[MonsterDefinition]) -> bool:
	if monsters.is_empty() or monsters.size() > MAX_ENCOUNTER_PARTICIPANTS:
		return false
	for monster in monsters:
		if monster == null or is_bond_companion(monster.monster_id):
			return false
		if is_exclusive_encounter(monster):
			if monsters.size() != 1:
				return false
			if monster.battle_bond != null:
				var companion_id: String = monster.battle_bond.companion_monster_id
				if companion_id == monster.monster_id or not has(companion_id):
					return false
	return true


static func is_bond_companion(monster_id: String) -> bool:
	return bond_owner(monster_id) != null


static func bond_owner(monster_id: String) -> MonsterDefinition:
	for id in list_ids():
		var monster := definition(id)
		if monster != null and monster.battle_bond != null and monster.battle_bond.companion_monster_id == monster_id:
			return monster
	return null


static func is_exclusive_encounter(monster: MonsterDefinition) -> bool:
	return monster != null and (monster.rank == MonsterDefinition.Rank.BOSS or monster.battle_bond != null)


static func normalize_legacy_encounter(monsters: Array[MonsterDefinition]) -> Array[MonsterDefinition]:
	var normal: Array[MonsterDefinition] = []
	for definition in monsters:
		if definition == null:
			continue
		var owner: MonsterDefinition = bond_owner(definition.monster_id)
		var monster: MonsterDefinition = owner if owner != null else definition
		if is_exclusive_encounter(monster):
			return [monster]
		if normal.size() < MAX_ENCOUNTER_PARTICIPANTS:
			normal.append(monster)
	if normal.is_empty():
		normal.append(get_monster(DEFAULT_MONSTER_ID))
	return normal
