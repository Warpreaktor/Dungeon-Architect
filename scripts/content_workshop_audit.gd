class_name ContentWorkshopAudit
extends RefCounted

const ERROR := "error"
const WARNING := "warning"

const ID_FIELDS := {
	ContentCatalog.HERO: "hero_id",
	ContentCatalog.MONSTER: "monster_id",
	ContentCatalog.ITEM: "item_id",
	ContentCatalog.ABILITY: "ability_id"
}


static func scan() -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	for category in ID_FIELDS:
		var directory := ContentCatalog._directory(category)
		var declared_ids: Dictionary = {}
		for file_id in ResourceCatalog.list_ids(directory):
			var resource := ResourceCatalog.load_by_id(directory, file_id)
			issues.append_array(check_resource(category, file_id, resource))
			if resource == null or not _is_expected_type(category, resource):
				continue
			var declared_id := str(resource.get(ID_FIELDS[category]))
			if declared_ids.has(declared_id):
				issues.append(_issue(ERROR, category, file_id, ID_FIELDS[category], "Повтор ID в %s и %s" % [declared_ids[declared_id], file_id]))
			else:
				declared_ids[declared_id] = file_id
			issues.append_array(_check_dependencies(category, file_id, resource.resource_path))
	issues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := "%s/%s/%s/%s" % [a["category"], a["id"], a["field"], a["message"]]
		var right := "%s/%s/%s/%s" % [b["category"], b["id"], b["field"], b["message"]]
		return left < right
	)
	return issues


static func check_resource(category: String, resource_id: String, resource: Resource) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	if not ID_FIELDS.has(category):
		return [_issue(ERROR, category, resource_id, "", "Неизвестная категория")]
	if resource == null:
		return [_issue(ERROR, category, resource_id, "", "Не удалось загрузить ресурс")]
	if not _is_expected_type(category, resource):
		return [_issue(ERROR, category, resource_id, "", "Несоответствующий тип ресурса")]
	var id_field: String = ID_FIELDS[category]
	if str(resource.get(id_field)) != resource_id:
		issues.append(_issue(ERROR, category, resource_id, id_field, "ID ресурса не соответствует имени файла"))
	if not ResourceCatalog.is_valid_id(resource_id):
		issues.append(_issue(ERROR, category, resource_id, id_field, "Недопустимый формат ID"))
	var valid_definition := true
	if resource.has_method("validation_error"):
		var validation := str(resource.call("validation_error"))
		if not validation.is_empty():
			issues.append(_issue(ERROR, category, resource_id, "", validation))
			valid_definition = false
	match category:
		ContentCatalog.HERO:
			var hero := resource as HeroDefinition
			issues.append_array(_visual_references(category, resource_id, hero, hero.personal_armament))
			issues.append_array(_references(category, resource_id, "personal_ability_ids", hero.personal_ability_ids, ContentCatalog.ABILITY))
			if not hero.starting_weapon_id.is_empty() and ContentCatalog.get_resource(ContentCatalog.ITEM, hero.starting_weapon_id) == null:
				issues.append(_issue(ERROR, category, resource_id, "starting_weapon_id", "Неизвестный предмет: " + hero.starting_weapon_id))
			if hero.unlocked_personal_ability_count > hero.personal_ability_ids.size():
				issues.append(_issue(WARNING, category, resource_id, "unlocked_personal_ability_count", "Открытых способностей больше, чем указано в составе"))
		ContentCatalog.MONSTER:
			var monster := resource as MonsterDefinition
			issues.append_array(_visual_references(category, resource_id, monster, monster.personal_armament))
			issues.append_array(_references(category, resource_id, "personal_ability_ids", monster.personal_ability_ids, ContentCatalog.ABILITY))
			issues.append_array(_references(category, resource_id, "guaranteed_card_ids", monster.guaranteed_card_ids, ContentCatalog.ABILITY))
			issues.append_array(_references(category, resource_id, "variant_base_donor_ids", monster.variant_base_donor_ids, ContentCatalog.MONSTER))
			if monster.uses_tiered_loadout():
				var basic := AbilityCatalog.get_ability(monster.basic_ability_id)
				if basic == null or basic.passive or not basic.validation_error().is_empty() or not monster.personal_ability_ids.has(monster.basic_ability_id):
					issues.append(_issue(ERROR, category, resource_id, "basic_ability_id", "Базовая активная способность должна входить в личный пул"))
				var available: Array[String] = []
				for id in monster.personal_ability_ids:
					if MonsterCardDraw._is_active_card(id) and not available.has(id):
						available.append(id)
				if available.size() < monster.action_slot_capacity():
					issues.append(_issue(WARNING, category, resource_id, "personal_ability_ids", "Активных способностей: %d из %d боевых слотов" % [available.size(), monster.action_slot_capacity()]))
			if not monster.weapon_replaced_ability_id.is_empty() and ContentCatalog.get_resource(ContentCatalog.ABILITY, monster.weapon_replaced_ability_id) == null:
				issues.append(_issue(ERROR, category, resource_id, "weapon_replaced_ability_id", "Неизвестная способность: " + monster.weapon_replaced_ability_id))
			if not monster.shield_item_id.is_empty():
				var shield: ItemDefinition = ItemCatalog.get_item(monster.shield_item_id)
				if shield == null or shield.equipment_slot != ItemDefinition.EquipmentSlot.SHIELD:
					issues.append(_issue(ERROR, category, resource_id, "shield_item_id", "Неизвестный щит: " + monster.shield_item_id))
			if not monster.loot_profile_id.is_empty() and LootProfileCatalog.get_profile(monster.loot_profile_id) == null:
				issues.append(_issue(ERROR, category, resource_id, "loot_profile_id", "Неизвестный профиль добычи: " + monster.loot_profile_id))
		ContentCatalog.ABILITY:
			var ability := resource as AbilityDefinition
			if not valid_definition:
				return issues
			for token in DescriptionTemplate.unresolved_tokens(ability.get_description()):
				issues.append(_issue(ERROR, category, resource_id, "description", "Неизвестная подстановка: " + token))
		ContentCatalog.ITEM:
			var item := resource as ItemDefinition
			for token in DescriptionTemplate.unresolved_tokens(item.get_description()):
				issues.append(_issue(ERROR, category, resource_id, "description", "Неизвестная подстановка: " + token))
	return issues


static func _visual_references(category: String, resource_id: String, definition: CharacterVisualDefinition, armament: PersonalArmamentDefinition) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var paths := {"combat_visual_profile_path": definition.combat_visual_profile_path, "map_rig_scene_path": definition.map_rig_scene_path}
	if definition is MonsterDefinition:
		var monster := definition as MonsterDefinition
		paths["portrait_path"] = monster.portrait_path
		if monster.battle_bond != null:
			paths["commander_separated_portrait_path"] = monster.battle_bond.commander_separated_portrait_path
	if armament != null:
		paths["combat_icon_path"] = armament.combat_icon_path
	for field in paths:
		var path: String = paths[field]
		if path.is_empty():
			continue
		if not ResourceLoader.exists(path):
			issues.append(_issue(ERROR, category, resource_id, field, "Отсутствует визуальный ресурс: " + path))
			continue
		var visual := ResourceLoader.load(path)
		var valid: bool = (field == "combat_visual_profile_path" and visual is CombatVisualProfile) or (field == "map_rig_scene_path" and visual is PackedScene) or (field in ["combat_icon_path", "portrait_path", "commander_separated_portrait_path"] and visual is Texture2D)
		if not valid:
			issues.append(_issue(ERROR, category, resource_id, field, "Несоответствующий тип визуального ресурса: " + path))
		issues.append_array(_check_dependencies(category, resource_id, path))
	return issues


static func _references(category: String, resource_id: String, field: String, ids: Array[String], target_category: String) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var seen: Dictionary = {}
	for id in ids:
		if seen.has(id):
			issues.append(_issue(WARNING, category, resource_id, field, "Повтор ссылки: " + id))
		seen[id] = true
		if ContentCatalog.get_resource(target_category, id) == null:
			issues.append(_issue(ERROR, category, resource_id, field, "Неизвестный ID: " + id))
	return issues


static func _check_dependencies(category: String, resource_id: String, path: String) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	if path.is_empty() or not ResourceLoader.exists(path):
		return issues
	for raw_dependency in ResourceLoader.get_dependencies(path):
		var dependency := str(raw_dependency)
		var pos := dependency.find("res://")
		if pos < 0:
			continue
		dependency = dependency.substr(pos)
		if not ResourceLoader.exists(dependency):
			issues.append(_issue(ERROR, category, resource_id, "resource", "Отсутствует зависимость: " + dependency))
	return issues


static func _is_expected_type(category: String, resource: Resource) -> bool:
	match category:
		ContentCatalog.HERO:
			return resource is HeroDefinition
		ContentCatalog.MONSTER:
			return resource is MonsterDefinition
		ContentCatalog.ITEM:
			return resource is ItemDefinition
		ContentCatalog.ABILITY:
			return resource is AbilityDefinition
	return false


static func _issue(severity: String, category: String, resource_id: String, field: String, message: String) -> Dictionary:
	return {"severity": severity, "category": category, "id": resource_id, "field": field, "message": message}
