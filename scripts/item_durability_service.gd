class_name ItemDurabilityService
extends RefCounted

const RULES: EquipmentDurabilityRules = preload("res://data/durability/rules.tres")

enum RepairStatus { AVAILABLE, NOT_FOUND, NOT_TRACKED, NOT_REPAIRABLE, INVALID_POLICY, EXHAUSTED, FULL, NO_GAIN }


static func tracks(item: ItemDefinition) -> bool:
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable:
		return false
	if item.durability_profile != null:
		return item.durability_profile.enabled
	return item.equipment_slot == ItemDefinition.EquipmentSlot.SHIELD


static func nominal_maximum(item: ItemDefinition, instance: ItemInstance = null) -> int:
	if not tracks(item):
		return 0
	var maximum := ItemMagicCatalog.quality_value(item, instance, "max_durability")
	if item.equipment_slot == ItemDefinition.EquipmentSlot.SHIELD:
		maximum = maxi(maximum, ItemMagicCatalog.effective_value(item, instance, "defense_bonus"))
	return maxi(0, maximum)


static func maximum(item: ItemDefinition, instance: ItemInstance = null) -> int:
	if not tracks(item):
		return 0
	if instance != null and instance.durability_limit >= 0:
		return instance.durability_limit
	return nominal_maximum(item, instance)


static func initialize(instance: ItemInstance, item: ItemDefinition, current: int = -1) -> void:
	instance.durability_limit = -1
	var limit := nominal_maximum(item, instance)
	# Старые щиты могли иметь прочность выше базового максимума.
	if tracks(item) and item.equipment_slot == ItemDefinition.EquipmentSlot.SHIELD and current > limit:
		instance.durability_limit = current
		limit = current
	instance.durability = limit if current < 0 else clampi(current, 0, limit)


static func set_current(instance: ItemInstance, item: ItemDefinition, current: int) -> void:
	instance.durability = clampi(current, 0, maximum(item, instance))


static func sync_shield(instance: ItemInstance, current: int) -> void:
	var item := ItemCatalog.get_item(instance.item_id)
	if not tracks(item) or item.equipment_slot != ItemDefinition.EquipmentSlot.SHIELD:
		return
	if instance.durability_limit < 0 and current > nominal_maximum(item, instance):
		instance.durability_limit = current
	set_current(instance, item, current)


static func reconfigure(instance: ItemInstance, item: ItemDefinition, current: int, fresh: bool) -> void:
	if fresh:
		initialize(instance, item)
		return
	set_current(instance, item, current)


static func is_broken(instance: ItemInstance, item: ItemDefinition) -> bool:
	return instance != null and tracks(item) and instance.durability <= 0


static func is_critical(instance: ItemInstance, item: ItemDefinition) -> bool:
	if instance == null or not tracks(item) or instance.item_id != item.item_id:
		return false
	var limit := maximum(item, instance)
	var rules: EquipmentDurabilityRules = RULES
	return is_broken(instance, item) or instance.durability * 100 < limit * rules.critical_percent


static func critical_equipment(hero: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if hero == null:
		return result
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		if slot_id not in ["main_hand", "off_hand"] and not EquipmentSlotIds.ARMOR_WEAR_SLOT_IDS.has(slot_id):
			continue
		var instance_id := str(hero.equipped_instance_ids.get(slot_id, ""))
		var instance := hero.item_instances.get(instance_id) as ItemInstance
		if instance == null or instance_id.is_empty() or instance.instance_id != instance_id:
			continue
		var item := ItemCatalog.get_item(instance.item_id)
		if instance.item_id != EquipmentSlotRules.equipped_item_id(hero, slot_id) or not EquipmentSlotRules.accepts(slot_id, item) or not is_critical(instance, item):
			continue
		result.append({"slot_id": slot_id, "instance_id": instance_id, "item_id": instance.item_id,
			"durability": instance.durability, "maximum": maximum(item, instance)})
	return result


static func wear_parameters(item: ItemDefinition, armored_contact: bool = false) -> Vector2i:
	if not tracks(item) or item.durability_profile == null:
		return Vector2i.ZERO
	var profile := item.durability_profile
	var chance := clampi(profile.wear_chance_percent, 0, 100)
	var damage := maxi(profile.wear_damage, 0)
	if armored_contact:
		chance = clampi(chance + maxi(profile.armor_contact_chance_bonus_percent, 0), 0, 100)
		damage += maxi(profile.armor_contact_damage_bonus, 0)
	return Vector2i(chance, damage)


static func equipped_armor_instance(hero: Variant, slot_id: String) -> ItemInstance:
	if hero == null or not EquipmentSlotIds.ARMOR_WEAR_SLOT_IDS.has(slot_id):
		return null
	var instance_id: String = str(hero.equipped_instance_ids.get(slot_id, ""))
	var instance := hero.item_instances.get(instance_id) as ItemInstance
	if instance == null or instance_id.is_empty() or instance.instance_id != instance_id or instance.item_id != str(hero.equipped_accessories.get(slot_id, "")):
		return null
	var item := ItemCatalog.get_item(instance.item_id)
	if not EquipmentSlotRules.accepts(slot_id, item) or not tracks(item) or is_broken(instance, item):
		return null
	return instance


static func equipped_armor_slot(hero: Variant) -> String:
	for slot_id in EquipmentSlotRules.ARMOR_WEAR_SLOT_IDS:
		var instance := equipped_armor_instance(hero, slot_id)
		if instance == null:
			continue
		return slot_id
	return ""


static func remaining_after_damage(current: int, amount: int) -> int:
	return maxi(0, maxi(current, 0) - maxi(amount, 0))


static func damage(instances: Dictionary, instance_id: String, amount: int) -> int:
	var instance := instances.get(instance_id) as ItemInstance
	if instance == null or instance.instance_id != instance_id or amount <= 0:
		return 0
	var item := ItemCatalog.get_item(instance.item_id)
	if not tracks(item):
		return 0
	var before := clampi(instance.durability, 0, maximum(item, instance))
	set_current(instance, item, remaining_after_damage(before, amount))
	return before - instance.durability


static func repair_info(instance: ItemInstance, item: ItemDefinition) -> Dictionary:
	var limit := maximum(item, instance)
	var current := clampi(instance.durability, 0, limit) if instance != null else 0
	var info := {"instance_id": instance.instance_id if instance != null else "",
		"status": RepairStatus.NOT_FOUND, "current": current, "maximum": limit,
		"target_maximum": 0, "restored": 0}
	if instance == null or item == null or instance.item_id != item.item_id:
		return info
	if not tracks(item):
		info.status = RepairStatus.NOT_TRACKED
		return info
	var profile := item.durability_profile
	if profile == null or not profile.repairable:
		info.status = RepairStatus.NOT_REPAIRABLE
		return info
	if profile.repair_maximum_loss <= 0:
		info.status = RepairStatus.INVALID_POLICY
		return info
	var target := maxi(0, mini(limit, nominal_maximum(item, instance)) - profile.repair_maximum_loss)
	info.target_maximum = target
	if target == 0:
		info.status = RepairStatus.EXHAUSTED
	elif current == limit:
		info.status = RepairStatus.FULL
	elif target <= current:
		info.status = RepairStatus.NO_GAIN
	else:
		info.status = RepairStatus.AVAILABLE
		info.restored = target - current
	return info


static func repair_preview(instances: Dictionary, instance_id: String) -> Dictionary:
	var instance := instances.get(instance_id) as ItemInstance
	if instance == null or instance.instance_id != instance_id or instance_id.is_empty():
		var info := repair_info(null, null)
		info.instance_id = instance_id
		return info
	return repair_info(instance, ItemCatalog.get_item(instance.item_id))


static func repair_target(instance: ItemInstance, item: ItemDefinition) -> int:
	return int(repair_info(instance, item).target_maximum)


static func can_repair(instance: ItemInstance, item: ItemDefinition) -> bool:
	return repair_info(instance, item).status == RepairStatus.AVAILABLE


static func repair(instances: Dictionary, instance_id: String) -> int:
	var info := repair_preview(instances, instance_id)
	if info.status != RepairStatus.AVAILABLE:
		return 0
	var instance := instances[instance_id] as ItemInstance
	instance.durability_limit = int(info.target_maximum)
	set_current(instance, ItemCatalog.get_item(instance.item_id), instance.durability_limit)
	return int(info.restored)
