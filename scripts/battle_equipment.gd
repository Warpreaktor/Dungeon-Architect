class_name BattleEquipment
extends RefCounted

var _hero: HeroState
var _pending_durability_wear: Dictionary = {}
var _monster_weapon_instances: Dictionary = {}


func _init(hero_snapshot: HeroState = null) -> void:
	_hero = hero_snapshot


func set_snapshot(hero_snapshot: HeroState) -> void:
	_hero = hero_snapshot


func durability_instances() -> Array[ItemInstance]:
	var result: Array[ItemInstance] = []
	var instances: Dictionary = _hero.item_instances if _hero != null else _monster_weapon_instances
	var ids: Array = instances.keys() if _hero == null else []
	if _hero != null:
		for slot in ["main_hand", "off_hand"] + EquipmentSlotRules.ARMOR_WEAR_SLOT_IDS:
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


func weapon_damage(weapon_kind: int) -> int:
	return _hero.weapon_damage(weapon_kind) if _hero != null else 0


func shield_durability(shield_id: String) -> int:
	if _hero == null or shield_id.is_empty():
		return -1
	return _hero.current_shield_durability(shield_id)


func has_shield(shield_id: String) -> bool:
	if shield_id.is_empty():
		return false
	if _hero == null:
		return true
	return shield_durability(shield_id) > 0


func block_armor(shield_id: String, unarmed_armor: int) -> int:
	if _hero != null and has_shield(shield_id):
		var shield: ItemDefinition = ItemCatalog.get_item(shield_id)
		if shield != null:
			return CharacterStats.slot_item_value(_hero, "off_hand", "defense_bonus")
	return unarmed_armor


func absorb(shield_id: String, incoming: int, blocked: int, wear_multiplier: float = 1.0) -> Dictionary:
	if _hero == null or not has_shield(shield_id) or blocked <= 0:
		return {"blocked": blocked, "shield_blocked": 0, "broken": ""}
	var actual: int = _hero.consume_shield_block(incoming, blocked, wear_multiplier)
	var instance := CharacterStats._slot_instance(_hero, "off_hand", shield_id)
	if instance != null and instance.durability != _hero.current_shield_durability(shield_id):
		var snapshot := ItemInstance.from_dict(instance.to_dict())
		if snapshot != null:
			_hero.item_instances = _hero.item_instances.duplicate()
			_hero.item_instances[snapshot.instance_id] = snapshot
			ItemDurabilityService.sync_shield(snapshot, _hero.current_shield_durability(shield_id))
	return {"blocked": actual, "shield_blocked": actual, "broken": _hero.last_shield_broken}


func has_damaged_shield(shield_id: String) -> bool:
	if _hero == null or not has_shield(shield_id):
		return false
	var shield: ItemDefinition = ItemCatalog.get_item(shield_id)
	if shield == null:
		return false
	var full: int = CharacterStats.slot_item_value(_hero, "off_hand", "max_durability")
	return shield_durability(shield_id) < full


func set_monster_weapon(participant_id: String, item_id: String) -> void:
	_monster_weapon_instances.clear()
	var instance := ItemInstance.create("battle:%s:main_hand" % participant_id, ItemCatalog.get_item(item_id))
	if instance != null:
		_monster_weapon_instances[instance.instance_id] = instance


func monster_weapon_damage(weapon: ItemDefinition) -> int:
	for instance in _monster_weapon_instances.values():
		if instance.item_id == weapon.item_id:
			return ItemMagicCatalog.effective_value(weapon, instance, "weapon_damage")
	return weapon.weapon_damage


func has_weapon(equipped_id: String) -> bool:
	var item := ItemCatalog.get_item(equipped_id)
	if item == null or item.equipment_slot != ItemDefinition.EquipmentSlot.WEAPON:
		return false
	if _hero != null:
		return CharacterStats.is_slot_serviceable(_hero, "main_hand")
	for instance in _monster_weapon_instances.values():
		if instance.item_id == equipped_id:
			return not ItemDurabilityService.is_broken(instance, item)
	return true


func wear_weapon(equipped_id: String, weapon_kind: int, armored_contact: bool, rng: RandomNumberGenerator) -> Dictionary:
	if rng == null:
		return {}
	var instances: Dictionary = _hero.item_instances if _hero != null else _monster_weapon_instances
	var instance_id: String = str(_hero.equipped_instance_ids.get("main_hand", "")) if _hero != null else (str(instances.keys()[0]) if not instances.is_empty() else "")
	var instance := instances.get(instance_id) as ItemInstance
	if instance == null or instance.item_id != equipped_id:
		return {}
	var item := ItemCatalog.get_item(instance.item_id)
	if item == null or item.equipment_slot != ItemDefinition.EquipmentSlot.WEAPON or item.weapon_kind != weapon_kind:
		return {}
	if not ItemDurabilityService.tracks(item) or ItemDurabilityService.is_broken(instance, item):
		return {}
	var result := _roll_wear(instances, instance, item, ItemDurabilityService.wear_parameters(item, armored_contact), rng)
	if not result.is_empty():
		result["type"] = "weapon_wear"
		result["armored_contact"] = armored_contact
	return result


func wear_armor(zone: HitZoneDefinition, damage_override: int = -1, wear_multiplier: float = 1.0) -> Dictionary:
	if zone == null:
		return {}
	var instance := ItemDurabilityService.equipped_armor_instance(_hero, zone.equipment_slot_id)
	if instance == null:
		return {}
	var item := ItemCatalog.get_item(instance.item_id)
	var amount: int = damage_override
	if amount == -1:
		amount = item.durability_profile.wear_damage if item.durability_profile != null else 0
	amount = ceili(float(amount) * wear_multiplier)
	if amount <= 0:
		return {}
	var result := _apply_wear(_hero.item_instances, instance, item, amount)
	if int(result.get("amount", 0)) > 0:
		result["type"] = "armor_wear"
		result["slot"] = zone.equipment_slot_id
		result["hit_zone_id"] = zone.zone_id
		return result
	return {}


func _roll_wear(instances: Dictionary, instance: ItemInstance, item: ItemDefinition,
		parameters: Vector2i, rng: RandomNumberGenerator) -> Dictionary:
	if parameters.x <= 0 or parameters.y <= 0:
		return {}
	var roll := rng.randi_range(1, 100)
	var result := _apply_wear(instances, instance, item, parameters.y if roll <= parameters.x else 0)
	if not result.is_empty():
		result["chance"] = parameters.x
		result["roll"] = roll
	return result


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
