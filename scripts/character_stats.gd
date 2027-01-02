class_name CharacterStats
extends RefCounted

const BASE_VISION_RADIUS := 1
const EQUIPMENT_FIELDS: Array[String] = ItemMagicCatalog.EQUIPMENT_FIELDS
const EQUIPMENT_LABELS: Dictionary = {
	"armor_bonus": "Броня", "health_bonus": "HP", "strength_bonus": "Сила",
	"agility_bonus": "Ловкость", "perception_bonus": "Чутьё",
	"dodge_bonus_percent": "Уклонение", "accuracy_bonus_percent": "Меткость",
	"poison_resistance_percent": "Сопротивление яду",
	"vision_bonus": "Обзор", "energy_bonus": "Максимум энергии",
	"action_slot_bonus": "Боевые слоты", "potion_slot_bonus": "Ячейки зелий"
}
const COMPARISON_FIELDS: Array[String] = [
	"max_health", "strength", "agility", "perception", "defense",
	"dodge_percent", "accuracy_percent", "poison_resistance_percent",
	"melee_attack", "ranged_attack", "magical_attack", "block_rating",
	"vision_radius", "max_energy", "action_slot_capacity", "potion_slot_capacity"
]
const COMPARISON_LABELS: Dictionary = {
	"max_health": "Максимум HP", "strength": "Сила", "agility": "Ловкость",
	"perception": "Чутьё", "defense": "Броня", "dodge_percent": "Уклонение",
	"accuracy_percent": "Меткость", "poison_resistance_percent": "Сопротивление яду",
	"melee_attack": "Базовый ближний урон", "ranged_attack": "Базовый дальний урон",
	"magical_attack": "Базовая магическая мощность", "block_rating": "Активный блок",
	"vision_radius": EQUIPMENT_LABELS["vision_bonus"], "max_energy": EQUIPMENT_LABELS["energy_bonus"],
	"action_slot_capacity": EQUIPMENT_LABELS["action_slot_bonus"], "potion_slot_capacity": EQUIPMENT_LABELS["potion_slot_bonus"]
}
const DAMAGE_FIELDS: Array[String] = ["melee_attack", "ranged_attack", "magical_attack"]
const PERCENT_FIELDS: Array[String] = ["dodge_percent", "accuracy_percent", "poison_resistance_percent"]


static func equipment_values(ids: Array[String]) -> Dictionary:
	var totals: Dictionary = {}
	for key in EQUIPMENT_FIELDS:
		totals[key] = 0
	for item_id in ids:
		var item: ItemDefinition = ItemCatalog.get_item(item_id)
		if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
			continue
		var values := ItemMagicCatalog.effective_values(item)
		for key in totals:
			totals[key] += values[key]
	return totals


static func _slot_item_id(hero: Variant, slot_id: String) -> String:
	return EquipmentSlotRules.equipped_item_id(hero, slot_id)


static func _slot_instance(hero: Variant, slot_id: String, item_id: String) -> ItemInstance:
	var instance: ItemInstance = hero.item_instances.get(str(hero.equipped_instance_ids.get(slot_id, ""))) as ItemInstance
	return instance if instance != null and instance.item_id == item_id else null


static func is_slot_equipped(hero: Variant, slot_id: String) -> bool:
	var item_id := _slot_item_id(hero, slot_id)
	var item := ItemCatalog.get_item(item_id)
	if not EquipmentSlotRules.accepts(slot_id, item):
		return false
	return true


static func slot_item_value(hero: Variant, slot_id: String, field: String) -> int:
	if not is_slot_equipped(hero, slot_id):
		return 0
	var item_id: String = _slot_item_id(hero, slot_id)
	var definition: ItemDefinition = ItemCatalog.get_item(item_id)
	return ItemMagicCatalog.effective_value(definition, _slot_instance(hero, slot_id, item_id), field) if definition != null else 0


static func _equipment_totals(hero: Variant, fields: Array) -> Dictionary:
	var totals: Dictionary = {}
	for field in fields:
		totals[field] = 0
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id: String = _slot_item_id(hero, slot_id)
		if item_id.is_empty():
			continue
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		if definition == null or not is_slot_equipped(hero, slot_id):
			continue
		var instance: ItemInstance = _slot_instance(hero, slot_id, item_id)
		var values := ItemMagicCatalog.effective_values(definition, instance, fields)
		for field in fields:
			totals[field] += values[field]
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
		"melee_weapon_damage_range": hero.personal_armament.damage_range(),
		"ranged_weapon_damage_range": hero.personal_armament.damage_range(false, true),
		"magical_weapon_damage_range": hero.personal_armament.damage_range(true),
		"preferred_attack": "ranged_attack" if hero.personal_armament.definition != null and hero.personal_armament.definition.physical_source == PersonalArmamentDefinition.PhysicalSource.RANGED else "melee_attack",
		"block_rating": 0
	}
	var statuses: Dictionary = hero.overworld_statuses if include_temporary else {}
	var values := resolve(base, equipment, statuses)
	values["vision_radius"] = hero_vision_radius(hero, int(equipment["vision_bonus"]), include_temporary)
	values["potion_slot_capacity"] = hero.potion_slot_capacity()
	values["action_slot_capacity"] = hero_action_slot_capacity(hero, int(equipment["action_slot_bonus"]))
	values["max_energy"] = _energy_limit(definition.max_energy, int(equipment["energy_bonus"]))
	return values


static func hero_vision_radius(hero: HeroState, equipment_vision: int, include_temporary: bool = true) -> int:
	if hero == null or hero.health <= 0:
		return BASE_VISION_RADIUS
	return BASE_VISION_RADIUS + maxi(equipment_vision, 0) + (hero.vision_bonus if include_temporary and hero.has_vision_effect() else 0)


static func hero_action_slot_capacity(hero: HeroState, equipment_slots: int) -> int:
	var limit := BattleChainPlanner.MAX_HERO_ACTIONS
	return clampi(clampi(hero.definition.base_action_slots, 1, limit) + clampi(hero.bonus_action_slots, 0, limit) + clampi(equipment_slots, 0, limit), 1, limit)


static func participant_values(participant: Variant) -> Dictionary:
	if participant == null:
		return {}
	var base: Dictionary = {
		"max_health": participant._base_max_health,
		"strength": participant.strength, "agility": participant.agility,
		"defense": participant.defense, "base_dodge_percent": participant.base_dodge_percent,
		"accuracy_bonus": participant.accuracy_bonus,
		"attack_power_bonus": int(participant.effects.get("strength_bonus", 0)) if int(participant.effects.get("strength_phases", 0)) > 0 else 0,
		"melee_weapon_damage_range": participant.personal_armament_damage_range(),
		"ranged_weapon_damage_range": participant.personal_armament_damage_range(false, true),
		"magical_weapon_damage_range": participant.personal_armament_damage_range(true),
		"preferred_attack": "ranged_attack" if participant.has_ranged_armament() else "melee_attack",
		"block_rating": participant.block_armor
	}
	var equipment: Dictionary = {}
	if participant._hero_snapshot != null:
		var remaining_fields: Array = ItemMagicCatalog.SPECIALIZATION_FIELDS + ["poison_resistance_percent", "perception_bonus"]
		equipment = _equipment_totals(participant._hero_snapshot, remaining_fields)
		base["perception"] = participant._hero_snapshot.perception
	var values := resolve(base, equipment, participant.statuses)
	values["max_energy"] = participant.max_energy
	values["action_slot_capacity"] = participant.action_slot_capacity
	if participant._hero_snapshot != null:
		values["potion_slot_capacity"] = participant._hero_snapshot.potion_slot_capacity()
		values["vision_radius"] = hero_vision_radius(participant._hero_snapshot, int(equipment["vision_bonus"]))
	return values


static func _defense_value(base_defense: int, armor_bonus: int) -> int:
	return maxi(base_defense + armor_bonus, 0)


static func hero_base_defense(hero: Variant) -> int:
	return _defense_value(hero.base_defense, equipment_bonus(hero, "armor_bonus"))


static func _health_limit(base_health: int, bonus: int, statuses: Dictionary) -> int:
	return BattleStatusRules.health_limit(base_health + bonus, statuses)


static func hero_max_health(hero: Variant) -> int:
	return _health_limit(hero.max_health, equipment_bonus(hero, "health_bonus"), hero.overworld_statuses)


static func _energy_limit(base_energy: int, bonus: int) -> int:
	return maxi(base_energy + bonus, 0)


static func hero_max_energy(hero: HeroState) -> int:
	return _energy_limit(hero.definition.max_energy, equipment_bonus(hero, "energy_bonus")) if hero.definition != null else 0


static func resolve(base: Dictionary, equipment: Dictionary, statuses: Dictionary = {}) -> Dictionary:
	var strength: int = maxi(int(base.get("strength", 0)) + int(equipment.get("strength_bonus", 0)), 0)
	var agility_raw: int = int(base.get("agility", 0)) + int(equipment.get("agility_bonus", 0)) + BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.AGILITY)
	var agility: int = maxi(agility_raw, 0)
	var defense: int = _defense_value(int(base.get("defense", 0)), int(equipment.get("armor_bonus", 0)) + BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.ARMOR))
	var maximum: int = _health_limit(int(base.get("max_health", 0)), int(equipment.get("health_bonus", 0)), statuses)
	var dodge_base: int = int(base.get("base_dodge_percent", 0)) + int(equipment.get("dodge_bonus_percent", 0))
	var accuracy_bonus: int = int(base.get("accuracy_bonus", 0)) + int(equipment.get("accuracy_bonus_percent", 0))
	var attack_status: int = BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.ATTACK_POWER)
	var melee_weapon := DamageRange.resolve(base.get("melee_weapon_damage_range") as DamageRange, int(base.get("melee_weapon_damage", 0)))
	var ranged_weapon := DamageRange.resolve(base.get("ranged_weapon_damage_range") as DamageRange, int(base.get("ranged_weapon_damage", 0)))
	var magical_range := DamageRange.resolve(base.get("magical_weapon_damage_range") as DamageRange, 0).with_bonus(attack_status)
	var bonus := int(base.get("attack_power_bonus", 0))
	var melee_base := BattleMath.melee_power(0, bonus, strength)
	var ranged_base := BattleMath.ranged_power(0, bonus, agility)
	var melee_range := DamageRange.between(floori(melee_base + melee_weapon.minimum) + attack_status, floori(melee_base + melee_weapon.maximum) + attack_status)
	var ranged_range := DamageRange.between(floori(ranged_base + ranged_weapon.minimum) + attack_status, floori(ranged_base + ranged_weapon.maximum) + attack_status)
	return {
		"max_health": maximum,
		"vision_bonus": maxi(int(equipment.get("vision_bonus", 0)), 0),
		"energy_bonus": maxi(int(equipment.get("energy_bonus", 0)), 0),
		"action_slot_bonus": maxi(int(equipment.get("action_slot_bonus", 0)), 0),
		"potion_slot_bonus": maxi(int(equipment.get("potion_slot_bonus", 0)), 0),
		"strength": strength, "agility": agility,
		"perception": maxi(int(base.get("perception", 0)) + int(equipment.get("perception_bonus", 0)), 0),
		"defense": defense,
		"base_dodge_percent": dodge_base,
		"accuracy_bonus": accuracy_bonus,
		"dodge_percent": maxi(dodge_base + agility + BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.DODGE_PERCENT), 0),
		"accuracy_percent": BattleMath.accuracy_total(agility, accuracy_bonus, BattleStatusRules.modifier(statuses, AbilityEffectDefinition.Stat.ACCURACY)),
		"poison_resistance_percent": clampi(int(equipment.get("poison_resistance_percent", 0)), 0, 100),
		"melee_power": melee_base + floori(melee_weapon.average()), "ranged_power": ranged_base + floori(ranged_weapon.average()),
		"melee_attack": floori(melee_range.average()),
		"ranged_attack": floori(ranged_range.average()),
		"melee_attack_range": melee_range,
		"ranged_attack_range": ranged_range,
		"magical_attack": floori(magical_range.average()),
		"magical_attack_range": magical_range,
		"preferred_attack": str(base.get("preferred_attack", "melee_attack")),
		"block_rating": int(base.get("block_rating", 0))
	}


static func attack_range(values: Dictionary, key: String = "") -> DamageRange:
	var field := str(values.get("preferred_attack", "melee_attack")) if key.is_empty() else key
	return DamageRange.resolve(values.get(field + "_range") as DamageRange, int(values.get(field, 0)))


static func battle_event_stats(participant: BattleParticipant) -> Dictionary:
	var values := participant_values(participant)
	var damage := attack_range(values)
	return {
		"agility_after": int(values["agility"]),
		"dodge_after": int(values["dodge_percent"]),
		"accuracy_after": int(values["accuracy_percent"]) - BattleMath.PERCENT_SCALE,
		"attack_min_after": damage.minimum,
		"attack_max_after": damage.maximum,
		"attack_kind_after": str(values["preferred_attack"])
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


static func preview_armament_upgrade(hero: HeroState, upgrade_id: String, level: int) -> Dictionary:
	if hero == null or hero.personal_armament == null or hero.personal_armament.definition == null or hero.personal_armament.definition.upgrade_by_id(upgrade_id) == null:
		return {}
	var preview := hero.copy_for_battle()
	if not preview.personal_armament.set_upgrade_level(upgrade_id, level):
		return {}
	return hero_values(preview)
