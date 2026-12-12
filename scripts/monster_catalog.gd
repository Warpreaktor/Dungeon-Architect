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


static var _index_mutex := Mutex.new()
static var _index_dirty := true
static var _indexed_ids: Array[String] = []
static var _placeable_ids: Array[String] = []
static var _bond_owners: Dictionary[String, MonsterDefinition] = {}


static func _invalidate_index() -> void:
	_index_mutex.lock()
	_index_dirty = true
	_index_mutex.unlock()


static func _ensure_index_locked() -> void:
	if not _index_dirty:
		return
	_indexed_ids.clear()
	_placeable_ids.clear()
	_bond_owners.clear()
	for id in ResourceCatalog.list_ids(DIRECTORY):
		var monster := ResourceCatalog.load_by_id(DIRECTORY, id) as MonsterDefinition
		if monster == null:
			continue
		if not monster.changed.is_connected(_invalidate_index):
			monster.changed.connect(_invalidate_index)
		if monster.monster_id != id:
			continue
		_indexed_ids.append(id)
		var bond := monster.battle_bond
		if bond != null:
			if not bond.changed.is_connected(_invalidate_index):
				bond.changed.connect(_invalidate_index)
			if not _bond_owners.has(bond.companion_monster_id):
				_bond_owners[bond.companion_monster_id] = monster
	for id in _indexed_ids:
		if not _bond_owners.has(id):
			_placeable_ids.append(id)
	_index_dirty = false


static func list_ids() -> Array[String]:
	_index_mutex.lock()
	_ensure_index_locked()
	var result := _indexed_ids.duplicate()
	_index_mutex.unlock()
	return result


static func list_placeable_ids() -> Array[String]:
	_index_mutex.lock()
	_ensure_index_locked()
	var result := _placeable_ids.duplicate()
	_index_mutex.unlock()
	return result


static func definition(monster_id: String) -> MonsterDefinition:
	var monster := ResourceCatalog.load_by_id(DIRECTORY, monster_id) as MonsterDefinition
	return monster if monster != null and monster.monster_id == monster_id else null


static func has(monster_id: String) -> bool:
	return definition(monster_id) != null


static func resolve_id(monster_id: String) -> String:
	var resolved: String = str(LEGACY_IDS.get(monster_id, monster_id))
	return resolved if has(resolved) else DEFAULT_MONSTER_ID


static func get_monster(monster_id: String) -> MonsterDefinition:
	var resolved: String = str(LEGACY_IDS.get(monster_id, monster_id))
	var monster := definition(resolved)
	return monster if monster != null else definition(DEFAULT_MONSTER_ID)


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
	_index_mutex.lock()
	_ensure_index_locked()
	var owner: MonsterDefinition = _bond_owners.get(monster_id)
	_index_mutex.unlock()
	return owner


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
