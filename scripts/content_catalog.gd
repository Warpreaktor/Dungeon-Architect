class_name ContentCatalog
extends RefCounted

const HERO := "hero"
const MONSTER := "monster"
const ITEM := "item"
const ABILITY := "ability"
const EFFECT := "effect"
const EFFECT_SEPARATOR := ":"


static func categories() -> Array[String]:
	return [HERO, MONSTER, ITEM, ABILITY, EFFECT]


static func list_ids(category: String) -> Array[String]:
	match category:
		HERO:
			return ResourceCatalog.list_ids(HeroCatalog.HERO_DIRECTORY)
		MONSTER:
			return MonsterCatalog.list_ids()
		ITEM:
			return ItemCatalog.all_ids()
		ABILITY:
			return AbilityCatalog.list_ids()
		EFFECT:
			var ids: Array[String] = []
			for ability_id in AbilityCatalog.list_ids():
				ids.append_array(effect_ids_for(ability_id))
			return ids
	return []


static func get_resource(category: String, resource_id: String) -> Resource:
	if category == EFFECT:
		return _effect_by_id(resource_id)
	var directory := _directory(category)
	if directory.is_empty():
		return null
	var resource: Resource = ResourceCatalog.load_by_id(directory, resource_id, category in [ITEM, ABILITY])
	match category:
		HERO:
			var hero := resource as HeroDefinition
			return hero if hero != null and hero.hero_id == resource_id else null
		MONSTER:
			var monster := resource as MonsterDefinition
			return monster if monster != null and monster.monster_id == resource_id else null
		ITEM:
			var item := resource as ItemDefinition
			return item if item != null and item.item_id == resource_id else null
		ABILITY:
			var ability := resource as AbilityDefinition
			return ability if ability != null and ability.ability_id == resource_id else null
	return null


static func list_resources(category: String) -> Array[Resource]:
	var resources: Array[Resource] = []
	for resource_id in list_ids(category):
		var resource := get_resource(category, resource_id)
		if resource != null:
			resources.append(resource)
	return resources


static func ability_ids_for(owner_category: String, owner_id: String) -> Array[String]:
	var owner := get_resource(owner_category, owner_id)
	if owner is HeroDefinition:
		return (owner as HeroDefinition).personal_ability_ids.duplicate()
	if owner is MonsterDefinition:
		return (owner as MonsterDefinition).personal_ability_ids.duplicate()
	return []


static func abilities_for(owner_category: String, owner_id: String) -> Array[AbilityDefinition]:
	var abilities: Array[AbilityDefinition] = []
	for ability_id in ability_ids_for(owner_category, owner_id):
		var ability := get_resource(ABILITY, ability_id) as AbilityDefinition
		if ability != null:
			abilities.append(ability)
	return abilities


static func effect_ids_for(ability_id: String) -> Array[String]:
	var ids: Array[String] = []
	var ability := get_resource(ABILITY, ability_id) as AbilityDefinition
	if ability == null:
		return ids
	for index in ability.effects.size():
		if ability.effects[index] != null:
			ids.append(effect_id(ability_id, index))
	return ids


static func effect_id(ability_id: String, index: int) -> String:
	return "%s%s%d" % [ability_id, EFFECT_SEPARATOR, index]


static func effects_for(ability_id: String) -> Array[AbilityEffectDefinition]:
	var ability := get_resource(ABILITY, ability_id) as AbilityDefinition
	return ability.effects.duplicate() if ability != null else []


static func _effect_by_id(resource_id: String) -> AbilityEffectDefinition:
	var separator := resource_id.rfind(EFFECT_SEPARATOR)
	if separator <= 0:
		return null
	var ability_id := resource_id.substr(0, separator)
	var index_text := resource_id.substr(separator + EFFECT_SEPARATOR.length())
	if not index_text.is_valid_int():
		return null
	var index := index_text.to_int()
	if index < 0 or effect_id(ability_id, index) != resource_id:
		return null
	var ability := get_resource(ABILITY, ability_id) as AbilityDefinition
	if ability == null or index >= ability.effects.size():
		return null
	return ability.effects[index]


static func _directory(category: String) -> String:
	match category:
		HERO:
			return HeroCatalog.HERO_DIRECTORY
		MONSTER:
			return MonsterCatalog.DIRECTORY
		ITEM:
			return ItemCatalog.ITEM_DIRECTORY
		ABILITY:
			return AbilityCatalog.ABILITY_DIRECTORY
	return ""
