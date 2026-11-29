class_name ItemDurabilityService
extends RefCounted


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


static func equipped_armor_slot(hero: Variant, require_armor_bonus: bool = false) -> String:
	if hero == null:
		return ""
	for slot_id in EquipmentSlotRules.ARMOR_WEAR_SLOT_IDS:
		var instance_id: String = str(hero.equipped_instance_ids.get(slot_id, ""))
		var instance := hero.item_instances.get(instance_id) as ItemInstance
		if instance == null or instance.instance_id != instance_id or instance.item_id != str(hero.equipped_accessories.get(slot_id, "")):
			continue
		var item := ItemCatalog.get_item(instance.item_id)
		if not EquipmentSlotRules.accepts(slot_id, item) or not tracks(item) or is_broken(instance, item):
			continue
		if require_armor_bonus and ItemMagicCatalog.effective_value(item, instance, "armor_bonus") <= 0:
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


static func repair_target(instance: ItemInstance, item: ItemDefinition) -> int:
	if instance == null or not tracks(item) or item.durability_profile == null or not item.durability_profile.repairable:
		return 0
	return maxi(0, mini(maximum(item, instance), nominal_maximum(item, instance)) - maxi(item.durability_profile.repair_maximum_loss, 0))


static func can_repair(instance: ItemInstance, item: ItemDefinition) -> bool:
	return instance != null and repair_target(instance, item) > maxi(instance.durability, 0)


static func repair(instances: Dictionary, instance_id: String) -> int:
	var instance := instances.get(instance_id) as ItemInstance
	if instance == null or instance.instance_id != instance_id:
		return 0
	var item := ItemCatalog.get_item(instance.item_id)
	if not can_repair(instance, item):
		return 0
	var before := instance.durability
	var target := repair_target(instance, item)
	instance.durability_limit = target
	set_current(instance, item, target)
	return instance.durability - before
