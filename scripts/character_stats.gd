class_name CharacterStats
extends RefCounted

const EQUIPMENT_FIELDS: Array[String] = [
	"armor_bonus", "health_bonus", "strength_bonus", "agility_bonus", "perception_bonus",
	"dodge_bonus_percent", "accuracy_bonus_percent", "poison_resistance_percent"
]
const EQUIPMENT_LABELS: Dictionary = {
	"armor_bonus": "Броня", "health_bonus": "HP", "strength_bonus": "Сила",
	"agility_bonus": "Ловкость", "perception_bonus": "Чутьё",
	"dodge_bonus_percent": "Уклонение", "accuracy_bonus_percent": "Меткость",
	"poison_resistance_percent": "Сопротивление яду"
}
const COMPARISON_FIELDS: Array[String] = [
	"max_health", "strength", "agility", "perception", "defense",
	"dodge_percent", "accuracy_percent", "poison_resistance_percent",
	"melee_attack", "ranged_attack", "block_rating"
]
const COMPARISON_LABELS: Dictionary = {
	"max_health": "Максимум HP", "strength": "Сила", "agility": "Ловкость",
	"perception": "Чутьё", "defense": "Броня", "dodge_percent": "Уклонение",
	"accuracy_percent": "Меткость", "poison_resistance_percent": "Сопротивление яду",
	"melee_attack": "Ближний урон", "ranged_attack": "Дальний урон",
	"block_rating": "Блок щита"
}
const PERCENT_FIELDS: Array[String] = ["dodge_percent", "accuracy_percent", "poison_resistance_percent"]


static func equipment_values(ids: Array[String]) -> Dictionary:
	var totals: Dictionary = {}
	for key in EQUIPMENT_FIELDS:
		totals[key] = 0
	for item_id in ids:
		var item: ItemDefinition = ItemCatalog.get_item(item_id)
		if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
			continue
		for key in EQUIPMENT_FIELDS:
			if key == "armor_bonus" and item.equipment_slot in [ItemDefinition.EquipmentSlot.WEAPON, ItemDefinition.EquipmentSlot.SHIELD]:
				continue
			totals[key] += ItemMagicCatalog.effective_value(item, null, key)
	return totals


static func _slot_item_id(hero: Variant, slot_id: String) -> String:
	return EquipmentSlotRules.equipped_item_id(hero, slot_id)


static func _slot_instance(hero: Variant, slot_id: String, item_id: String) -> ItemInstance:
	var instance: ItemInstance = hero.item_instances.get(str(hero.equipped_instance_ids.get(slot_id, ""))) as ItemInstance
	return instance if instance != null and instance.item_id == item_id else null


static func is_slot_serviceable(hero: Variant, slot_id: String) -> bool:
	var item_id := _slot_item_id(hero, slot_id)
	var item := ItemCatalog.get_item(item_id)
	if not EquipmentSlotRules.accepts(slot_id, item):
		return false
	return not ItemDurabilityService.is_broken(_slot_instance(hero, slot_id, item_id), item)


static func slot_item_value(hero: Variant, slot_id: String, field: String) -> int:
	if field != "max_durability" and not is_slot_serviceable(hero, slot_id):
		return 0
	var item_id: String = _slot_item_id(hero, slot_id)
	var definition: ItemDefinition = ItemCatalog.get_item(item_id)
	return ItemMagicCatalog.effective_value(definition, _slot_instance(hero, slot_id, item_id), field) if definition != null else 0


static func _equipment_totals(hero: Variant, fields: Array[String]) -> Dictionary:
	var totals: Dictionary = {}
	for field in fields:
		totals[field] = 0
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id: String = _slot_item_id(hero, slot_id)
		if item_id.is_empty():
			continue
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		if definition == null or not is_slot_serviceable(hero, slot_id):
			continue
		var instance: ItemInstance = _slot_instance(hero, slot_id, item_id)
		for field in fields:
			totals[field] += ItemMagicCatalog.effective_value(definition, instance, field)
	return totals


static func equipment_values_for_hero(hero: Variant) -> Dictionary:
	return _equipment_totals(hero, EQUIPMENT_FIELDS)


static func equipped_ids(hero: Variant) -> Array[String]:
	var result: Array[String] = []
	for item_id in hero.equipped_accessories.values():
		result.append(str(item_id))
	return result


static func equipment_bonus(hero: Variant, field: String) -> int:
	if not EQUIPMENT_FIELDS.has(field):
		return 0
	var fields: Array[String] = [field]
	return int(_equipment_totals(hero, fields)[field])


static func hero_values(hero: Variant, include_temporary: bool = true) -> Dictionary:
	if hero == null:
		return {}
	var equipment: Dictionary = _equipment_totals(hero, EQUIPMENT_FIELDS)
	var definition: HeroDefinition = hero.definition
	var accuracy_bonus: int = definition.accuracy_bonus if definition != null else 0
	if definition != null and definition.base_accuracy_percent >= 0:
		accuracy_bonus += definition.base_accuracy_percent - BattleMath.accuracy_total(definition.agility, 0, 0)
	var base: Dictionary = {
		"max_health": hero.max_health, "strength": hero.strength, "agility": hero.agility,
		"perception": hero.perception, "defense": hero.base_defense,
		"base_dodge_percent": definition.base_dodge_percent if definition != null else 0,
		"accuracy_bonus": accuracy_bonus,
		"attack_power_bonus": hero.strength_bonus if hero.strength_phases > 0 else 0,
		"melee_weapon_damage": hero.weapon_damage(ItemDefinition.WeaponKind.MELEE),
		"ranged_weapon_damage": hero.weapon_damage(ItemDefinition.WeaponKind.RANGED),
		"block_rating": 0
	}
	var statuses: Dictionary = hero.overworld_statuses if include_temporary else {}
	return resolve(base, equipment, statuses)


static func participant_values(participant: Variant) -> Dictionary:
	if participant == null:
		return {}
	var base: Dictionary = {
		"max_health": participant._base_max_health,
		"strength": participant.strength, "agility": participant.agility,
		"defense": participant.defense, "base_dodge_percent": participant.base_dodge_percent,
		"accuracy_bonus": participant.accuracy_bonus,
		"attack_power_bonus": int(participant.effects.get("strength_bonus", 0)) if int(participant.effects.get("strength_phases", 0)) > 0 else 0,
		"melee_weapon_damage": participant.weapon_damage(ItemDefinition.WeaponKind.MELEE) + participant.personal_armament_damage(),
		"ranged_weapon_damage": participant.weapon_damage(ItemDefinition.WeaponKind.RANGED) + participant.personal_armament_damage(false, true),
		"block_rating": participant.block_armor
	}
	return resolve(base, {}, participant.statuses)


static func _defense_value(base_defense: int, armor_bonus: int) -> int:
	return maxi(base_defense + armor_bonus, 0)


static func hero_base_defense(hero: Variant) -> int:
	return _defense_value(hero.base_defense, equipment_bonus(hero, "armor_bonus"))


static func _health_limit(base_health: int, bonus: int, statuses: Dictionary) -> int:
	return BattleStatusRules.health_limit(base_health + bonus, statuses)


static func hero_max_health(hero: Variant) -> int:
	return _health_limit(hero.max_health, equipment_bonus(hero, "health_bonus"), hero.overworld_statuses)


static func resolve(base: Dictionary, equipment: Dictionary, statuses: Dictionary = {}) -> Dictionary:
	var strength: int = maxi(int(base.get("strength", 0)) + int(equipment.get("strength_bonus", 0)), 0)
	var agility_raw: int = int(base.get("agility", 0)) + int(equipment.get("agility_bonus", 0)) + BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.AGILITY)
	var agility: int = maxi(agility_raw, 0)
	var defense: int = _defense_value(int(base.get("defense", 0)), int(equipment.get("armor_bonus", 0)) + BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.ARMOR))
	var maximum: int = _health_limit(int(base.get("max_health", 0)), int(equipment.get("health_bonus", 0)), statuses)
	var dodge_base: int = int(base.get("base_dodge_percent", 0)) + int(equipment.get("dodge_bonus_percent", 0))
	var accuracy_bonus: int = int(base.get("accuracy_bonus", 0)) + int(equipment.get("accuracy_bonus_percent", 0))
	var attack_status: int = BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.ATTACK_POWER)
	var melee: float = BattleMath.melee_power(int(base.get("melee_weapon_damage", 0)), int(base.get("attack_power_bonus", 0)), strength)
	var ranged: float = BattleMath.ranged_power(int(base.get("ranged_weapon_damage", 0)), int(base.get("attack_power_bonus", 0)), agility)
	return {
		"max_health": maximum,
		"strength": strength, "agility": agility,
		"perception": maxi(int(base.get("perception", 0)) + int(equipment.get("perception_bonus", 0)), 0),
		"defense": defense,
		"base_dodge_percent": dodge_base,
		"accuracy_bonus": accuracy_bonus,
		"dodge_percent": maxi(dodge_base + agility + BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.DODGE_PERCENT), 0),
		"accuracy_percent": BattleMath.accuracy_total(agility, accuracy_bonus, BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.ACCURACY)),
		"poison_resistance_percent": clampi(int(equipment.get("poison_resistance_percent", 0)), 0, 100),
		"melee_power": melee, "ranged_power": ranged,
		"melee_attack": maxi(floori(melee) + attack_status, 0),
		"ranged_attack": maxi(floori(ranged) + attack_status, 0),
		"block_rating": int(base.get("block_rating", 0))
	}


static func preview_equipment(hero: Variant, slot_id: String, item: ItemDefinition, instance: ItemInstance = null) -> Dictionary:
	if hero == null or not EquipmentSlotRules.accepts(slot_id, item):
		return {}
	var preview = hero.copy_for_battle()
	preview.equipped_accessories[slot_id] = item.item_id
	if instance != null and instance.item_id == item.item_id:
		preview.equipped_instance_ids[slot_id] = instance.instance_id
		preview.item_instances = preview.item_instances.duplicate()
		preview.item_instances[instance.instance_id] = instance
	else:
		preview.equipped_instance_ids.erase(slot_id)
	return hero_values(preview)
