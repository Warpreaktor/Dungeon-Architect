class_name BattleEquipment
extends RefCounted

var _hero: HeroState
var _pending_durability_wear: Dictionary = {}


func _init(hero_snapshot: HeroState = null) -> void:
	_hero = hero_snapshot


func set_snapshot(hero_snapshot: HeroState) -> void:
	_hero = hero_snapshot


func durability_instances() -> Array[ItemInstance]:
	var result: Array[ItemInstance] = []
	if _hero == null:
		return result
	var instances := _hero.item_instances
	var ids: Array = []
	for slot in EquipmentSlotRules.ARMOR_WEAR_SLOT_IDS:
		ids.append(_hero.equipped_instance_ids.get(slot, ""))
	for slot in EquipmentSlotRules.SLOT_IDS:
		var id: String = str(_hero.equipped_instance_ids.get(slot, ""))
		if not ids.has(id):
			ids.append(id)
	for id in ids:
		var instance := instances.get(id) as ItemInstance
		if instance != null and ItemDurabilityService.tracks(ItemCatalog.get_item(instance.item_id)) and not result.has(instance):
			result.append(instance)
	return result


func wear_armor(zone: HitZoneDefinition, damage_override: int = -1, wear_multiplier: float = 1.0) -> Dictionary:
	var damage_range := DamageRange.fixed(damage_override) if damage_override != -1 else null
	return wear_armor_range(zone, damage_range, wear_multiplier)


static func scaled_wear_range(base: DamageRange, wear_multiplier: float) -> DamageRange:
	return DamageRange.between(ceili(float(base.minimum) * wear_multiplier), ceili(float(base.maximum) * wear_multiplier))


func wear_armor_range(zone: HitZoneDefinition, damage_range: DamageRange = null, wear_multiplier: float = 1.0, rng: RandomNumberGenerator = null) -> Dictionary:
	if _hero == null or zone == null:
		return {}
	var instance := ItemDurabilityService.equipped_armor_instance(_hero, zone.equipment_slot_id)
	if instance == null:
		return {}
	var item := ItemCatalog.get_item(instance.item_id)
	var base := DamageRange.resolve(damage_range, item.durability_profile.wear_damage if item.durability_profile != null else 0)
	var amount := scaled_wear_range(base, wear_multiplier).roll(rng)
	if amount <= 0:
		return {}
	var result := _apply_wear(_hero.item_instances, instance, item, amount)
	if int(result.get("amount", 0)) > 0:
		result["type"] = "armor_wear"
		result["slot"] = zone.equipment_slot_id
		result["hit_zone_id"] = zone.zone_id
		return result
	return {}


func _apply_wear(instances: Dictionary, instance: ItemInstance, item: ItemDefinition, amount: int) -> Dictionary:
	var instance_id := instance.instance_id
	var lost := 0
	if amount > 0:
		if _hero != null:
			var snapshot := ItemInstance.from_dict(instance.to_dict())
			if snapshot == null:
				return {}
			_hero.item_instances = instances.duplicate()
			instances = _hero.item_instances
			instances[instance_id] = snapshot
			instance = snapshot
		lost = ItemDurabilityService.damage(instances, instance_id, amount)
		if _hero != null and lost > 0:
			_pending_durability_wear[instance_id] = int(_pending_durability_wear.get(instance_id, 0)) + lost
	return {"instance_id": instance_id, "item_id": item.item_id,
		"amount": lost, "durability_after": instance.durability,
		"durability_max": ItemDurabilityService.maximum(item, instance)}


func commit_durability_wear(destination: HeroState) -> Array[String]:
	var changed: Array[String] = []
	for instance_id in _pending_durability_wear:
		if ItemDurabilityService.damage(destination.item_instances, str(instance_id), int(_pending_durability_wear[instance_id])) > 0:
			changed.append(str(instance_id))
	_pending_durability_wear.clear()
	return changed
