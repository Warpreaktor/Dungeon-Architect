class_name BattleEquipment
extends RefCounted

var _hero: HeroState
var _pending_weapon_wear: Dictionary = {}
var _monster_weapon_instances: Dictionary = {}


func _init(hero_snapshot: HeroState = null) -> void:
	_hero = hero_snapshot


func set_snapshot(hero_snapshot: HeroState) -> void:
	_hero = hero_snapshot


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


func absorb(shield_id: String, incoming: int, blocked: int) -> Dictionary:
	if _hero == null or not has_shield(shield_id) or blocked <= 0:
		return {"blocked": blocked, "shield_blocked": 0, "broken": ""}
	var actual: int = _hero.consume_shield_block(incoming, blocked)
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
	var parameters := ItemDurabilityService.wear_parameters(item, armored_contact)
	if parameters.x <= 0 or parameters.y <= 0:
		return {}
	var roll := rng.randi_range(1, 100)
	var lost := 0
	if roll <= parameters.x:
		if _hero != null:
			var snapshot := ItemInstance.from_dict(instance.to_dict())
			if snapshot == null:
				return {}
			_hero.item_instances = instances.duplicate()
			instances = _hero.item_instances
			instances[instance_id] = snapshot
			instance = snapshot
		lost = ItemDurabilityService.damage(instances, instance_id, parameters.y)
		if _hero != null:
			_pending_weapon_wear[instance_id] = int(_pending_weapon_wear.get(instance_id, 0)) + lost
	return {"type": "weapon_wear", "instance_id": instance_id, "item_id": item.item_id,
		"armored_contact": armored_contact, "chance": parameters.x, "roll": roll,
		"amount": lost, "durability_after": instance.durability,
		"durability_max": ItemDurabilityService.maximum(item, instance)}


func commit_weapon_wear(destination: HeroState) -> void:
	for instance_id in _pending_weapon_wear:
		ItemDurabilityService.damage(destination.item_instances, str(instance_id), int(_pending_weapon_wear[instance_id]))
	_pending_weapon_wear.clear()
