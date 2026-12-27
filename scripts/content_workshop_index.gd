class_name ContentWorkshopIndex
extends RefCounted


static func entries(category: String, query: String = "", filter_key: String = "", sort_by_id: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var words := query.strip_edges().to_lower().split(" ", false)
	for resource_id in ContentCatalog.list_ids(category):
		var resource := ContentCatalog.get_resource(category, resource_id)
		if resource == null or not _matches_filter(category, resource, filter_key):
			continue
		var title := display_name(category, resource_id, resource)
		var searchable := (title + " " + resource_id).to_lower()
		var matches := true
		for word in words:
			if not searchable.contains(word):
				matches = false
				break
		if matches:
			result.append({"id": resource_id, "name": title, "resource": resource, "icon": icon_for(category, resource_id, resource)})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var first: int = str(a["id"] if sort_by_id else a["name"]).naturalnocasecmp_to(str(b["id"] if sort_by_id else b["name"]))
		return first < 0 if first != 0 else str(a["id"]) < str(b["id"])
	)
	return result


static func display_name(category: String, resource_id: String, resource: Resource = null) -> String:
	if category == ContentCatalog.EFFECT:
		var separator := resource_id.rfind(ContentCatalog.EFFECT_SEPARATOR)
		var ability_id := resource_id.substr(0, separator) if separator >= 0 else ""
		var ability := ContentCatalog.get_resource(ContentCatalog.ABILITY, ability_id) as AbilityDefinition
		var effect := resource as AbilityEffectDefinition
		if ability != null and effect != null:
			return "%s · %s" % [ability.display_name, AbilityEffectDefinition.Kind.keys()[effect.kind]]
		return resource_id
	if resource == null:
		return resource_id
	var name_value: Variant = resource.get("display_name")
	return str(name_value) if name_value != null and not str(name_value).is_empty() else resource_id


static func icon_for(category: String, resource_id: String, resource: Resource = null) -> Texture2D:
	if resource == null:
		return null
	match category:
		ContentCatalog.HERO:
			return (resource as HeroDefinition).portrait
		ContentCatalog.MONSTER:
			return (resource as MonsterDefinition).portrait
		ContentCatalog.ITEM:
			return (resource as ItemDefinition).icon
		ContentCatalog.ABILITY:
			var ability := resource as AbilityDefinition
			return ability.icon_art if ability.icon_art != null else ability.icon
		ContentCatalog.EFFECT:
			var separator := resource_id.rfind(ContentCatalog.EFFECT_SEPARATOR)
			var ability := ContentCatalog.get_resource(ContentCatalog.ABILITY, resource_id.substr(0, separator)) as AbilityDefinition if separator >= 0 else null
			return ability.icon if ability != null else null
	return null


static func filters(category: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = [{"key": "", "name": "Все"}]
	var seen: Dictionary = {}
	for resource in ContentCatalog.list_resources(category):
		var field := ""
		var value := -1
		match category:
			ContentCatalog.MONSTER:
				field = "tier"
				value = (resource as MonsterDefinition).tier
			ContentCatalog.ITEM:
				field = "category"
				value = (resource as ItemDefinition).category
			ContentCatalog.ABILITY:
				field = "category"
				value = (resource as AbilityDefinition).category
			ContentCatalog.EFFECT:
				field = "kind"
				value = (resource as AbilityEffectDefinition).kind
		if field.is_empty():
			continue
		var key := "%s:%d" % [field, value]
		if seen.has(key):
			continue
		seen[key] = true
		var label := "Тир %d" % value if field == "tier" else _enum_label(category, field, value)
		result.append({"key": key, "name": label})
	if category == ContentCatalog.HERO:
		result.append({"key": "locked", "name": "Есть закрытые способности"})
	return result


static func _enum_label(category: String, field: String, value: int) -> String:
	match category:
		ContentCatalog.ITEM:
			return ItemDefinition.Category.keys()[value]
		ContentCatalog.ABILITY:
			return AbilityDefinition.Category.keys()[value]
		ContentCatalog.EFFECT:
			return AbilityEffectDefinition.Kind.keys()[value]
	return field + ": " + str(value)


static func _matches_filter(category: String, resource: Resource, key: String) -> bool:
	if key.is_empty():
		return true
	if category == ContentCatalog.HERO and key == "locked":
		var hero := resource as HeroDefinition
		return hero.unlocked_personal_ability_count < hero.personal_ability_ids.size()
	var separator := key.find(":")
	if separator <= 0:
		return false
	var field := key.substr(0, separator)
	var number := key.substr(separator + 1)
	return number.is_valid_int() and resource.get(field) != null and int(resource.get(field)) == number.to_int()


static func exported_properties(resource: Resource) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if resource == null:
		return result
	for property in resource.get_property_list():
		if not (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (int(property["usage"]) & PROPERTY_USAGE_EDITOR):
			continue
		var key := str(property["name"])
		var value: Variant = resource.get(key)
		if is_legacy_damage_field(resource, key):
			continue
		if value == null or value is Texture2D or value is PackedScene or value is SpriteFrames:
			continue
		result.append({"name": key, "value": value, "hint": int(property["hint"]), "hint_string": str(property["hint_string"])})
	return result


static func is_legacy_damage_field(resource: Resource, key: String) -> bool:
	if resource is AbilityEffectDefinition:
		match key:
			"base_damage":
				return resource.base_damage_range != null
			"tick_damage":
				return resource.tick_damage_range != null
			"armor_wear_damage_override":
				return resource.armor_wear_damage_range != null
	if resource is PersonalArmamentDefinition:
		match key:
			"physical_damage":
				return resource.physical_damage_range != null
			"magical_damage":
				return resource.magical_damage_range != null
	return false


static func value_text(entry: Dictionary) -> String:
	var value: Variant = entry["value"]
	if value is bool:
		return "Да" if value else "Нет"
	if value is DamageRange:
		return DescriptionTemplate.damage_range(value)
	if value is Resource:
		return _resource_label(value)
	if int(entry["hint"]) == PROPERTY_HINT_ENUM and value is int:
		var choices := str(entry["hint_string"]).split(",")
		if value >= 0 and value < choices.size():
			return choices[value].get_slice(":", 0)
	if value is Array or value is PackedStringArray:
		var parts: Array[String] = []
		for item in value:
			parts.append(_resource_label(item) if item is Resource else str(item))
		return ", ".join(parts)
	if value is Dictionary:
		var parts: Array[String] = []
		for key in value:
			parts.append("%s: %s" % [key, value[key]])
		return ", ".join(parts)
	return str(value)


static func _resource_label(resource: Resource) -> String:
	if resource == null:
		return ""
	var script := resource.get_script() as Script
	var script_class: String = script.get_global_name() if script != null else resource.get_class()
	return script_class if resource.resource_path.is_empty() else "%s · %s" % [script_class, resource.resource_path]
