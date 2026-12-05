extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_weapon_breakage()
	_test_armor_breakage()
	_test_shield_breakage()
	_test_monster_weapon()
	print("Equipment breakage: OK")
	quit()


func _session() -> GameSession:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "equipment_breakage"
	assert(map.place_entity("player_spawn", 2, 2))
	return GameSession.start_for_party(map, ["petushan", "volcha"])


func _seed(chance: int) -> int:
	var rng := RandomNumberGenerator.new()
	for seed in range(10000):
		rng.seed = seed
		BattleMath.RULES.hit_zones.choose_zone(rng)
		if rng.randi_range(1, 100) <= chance:
			return seed
	assert(false)
	return -1


func _target() -> BattleParticipant:
	var target := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	target.defense = 0
	target.agility = 0
	target.base_dodge_percent = 0
	target.max_health = 1000
	target._base_max_health = 1000
	target.health = 1000
	return target


func _test_weapon_breakage() -> void:
	var session := _session()
	assert(session._receive_item("sword", 2) == 2)
	var hero := session.hero
	var weapon_id := session.equipment_instance_id("main_hand")
	var weapon := session.item_instance(weapon_id)
	var definition := ItemCatalog.get_item(weapon.item_id)
	var spare_index := session.inventory_slot_ids().find(weapon.item_id)
	var spare_id := session.inventory_instance_id(spare_index)
	var spare_before := session.item_instance(spare_id).to_dict()
	var original_stats := CharacterStats.hero_values(hero)
	var original_damage := hero.weapon_damage(definition.weapon_kind)
	assert(original_damage > 0)
	assert(session.damage_item_durability(weapon_id, weapon.durability - 1) > 0)
	assert(CharacterStats.hero_values(hero) == original_stats)
	var actor := BattleParticipant.from_hero(hero)
	actor.accuracy_bonus = 100
	actor.resource_amounts["energy"] = 0
	var target := _target()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(ItemDurabilityService.wear_parameters(definition).x)
	var context := BattleContext.new({"hero": actor, "enemy": target}, rng)
	var attack_id := MonsterWeaponStrike.ability_id(weapon.item_id)
	assert(AbilityCatalog.round_hero_ability_ids(actor).has(attack_id))
	assert(actor.has_serviceable_weapon())
	var last := AbilityExecutor.execute(context, "hero", "enemy", attack_id)
	assert(last.success)
	var wear: Array = last.events.filter(func(event: Dictionary) -> bool: return event.type == "weapon_wear")
	assert(wear.size() == 1 and wear[0].durability_after == 0)
	assert(not actor.has_serviceable_weapon() and actor.equipped_weapon_id == weapon.item_id)
	assert(actor.weapon_damage(definition.weapon_kind) == 0 and weapon.durability == 1)
	assert(not AbilityCatalog.round_hero_ability_ids(actor).has(attack_id))
	assert(AbilityCatalog.round_hero_ability_ids(actor).has(AbilityCatalog.UNARMED_ABILITY_ID))
	var requirement := AbilityRequirementDefinition.new()
	for kind in [AbilityRequirementDefinition.Kind.WEAPON, AbilityRequirementDefinition.Kind.SPECIFIC_WEAPON, AbilityRequirementDefinition.Kind.TWO_HANDED_WEAPON]:
		requirement.kind = kind
		requirement.weapon_item_id = weapon.item_id
		assert(not requirement.is_met(actor))
	var before := target.health
	assert(not AbilityExecutor.execute(context, "hero", "enemy", attack_id).success and target.health == before)
	assert(AbilityExecutor.execute(context, "hero", "enemy", AbilityCatalog.UNARMED_ABILITY_ID).success)
	assert(actor.current_energy() == 0)
	actor.commit_hero_result(hero)
	actor.commit_hero_result(hero)
	assert(weapon.durability == 0 and session.equipment_instance_id("main_hand") == weapon_id)
	assert(session.item_instance(spare_id).to_dict() == spare_before)
	assert(hero.weapon_damage(definition.weapon_kind) == 0)
	assert(session.transfer_inventory_item("bag", spare_index, "equipment", "main_hand"))
	assert(session.inventory_instance_id(spare_index) == weapon_id and session.equipment_instance_id("main_hand") == spare_id)
	assert(hero.weapon_damage(definition.weapon_kind) == original_damage)
	assert(session.repair_item_durability(weapon_id) > 0)
	assert(session.transfer_inventory_item("bag", spare_index, "equipment", "main_hand"))
	assert(hero.weapon_damage(definition.weapon_kind) == original_damage)
	assert(weapon.durability < ItemDurabilityService.nominal_maximum(definition, weapon))


func _test_armor_breakage() -> void:
	var session := _session()
	var hero := session.hero
	var baseline := CharacterStats.hero_values(hero)
	assert(session._receive_item("armor_iron_cuirass", 1) == 1)
	var id := session.equipment_instance_id("body")
	var armor := session.item_instance(id)
	var definition := ItemCatalog.get_item(armor.item_id)
	var full := CharacterStats.hero_values(hero)
	assert(full.defense > baseline.defense and full.max_health > baseline.max_health)
	assert(session.damage_item_durability(id, armor.durability - 1) > 0)
	assert(CharacterStats.hero_values(hero) == full)
	hero.health = hero.effective_max_health()
	var actor := BattleParticipant.from_hero(hero)
	var attacker := _target()
	attacker.accuracy_bonus = 100
	var rng := RandomNumberGenerator.new()
	for seed_value in range(10000):
		rng.seed = seed_value
		if BattleMath.RULES.hit_zones.choose_zone(rng).zone_id == "torso":
			rng.seed = seed_value
			break
	var hit := AbilityExecutor.apply_damage(attacker, actor, 1, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(hit.armor_absorbed == 1 and hit.armor_wear.durability_after == 0)
	assert(actor.effective_defense() == baseline.defense and hit.armor_after == baseline.defense)
	assert(actor.max_health == baseline.max_health and actor.health == baseline.max_health and hit.hp_after == baseline.max_health)
	assert(armor.durability == 1)
	actor.commit_hero_result(hero)
	assert(armor.durability == 0 and session.equipment_instance_id("body") == id)
	assert(CharacterStats.hero_values(hero) == baseline)
	assert(CharacterStats.preview_equipment(hero, "body", definition, armor) == baseline)
	assert(session.repair_item_durability(id) > 0)
	assert(CharacterStats.hero_values(hero) == full)
	assert(hero.health == baseline.max_health)
	assert(session.damage_item_durability(id, armor.durability) > 0)
	assert(hero.defense == baseline.defense and hero.effective_max_health() == baseline.max_health)


func _test_shield_breakage() -> void:
	var session := _session()
	assert(session._receive_item("shield", 2, [1, 5]) == 2)
	var hero := session.hero
	var id := session.equipment_instance_id("off_hand")
	var shield := session.item_instance(id)
	var bag_index := session.inventory_slot_ids().find("shield")
	var spare := session.item_instance(session.inventory_instance_id(bag_index))
	var spare_before := spare.to_dict()
	var actor := BattleParticipant.from_hero(hero)
	var attacker := _target()
	actor.prepare_block(BattleMath.RULES.unarmed_block_armor)
	var block := actor.block_armor
	var hit := AbilityExecutor.apply_damage(attacker, actor, block + 1, "basic_strike", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(hit.shield_blocked == block and hit.shield_durability_after == 0 and hit.shield_broken == shield.item_id)
	assert(not actor.has_serviceable_shield() and actor.equipped_shield_id == shield.item_id)
	assert(not AbilityCatalog.round_hero_ability_ids(actor).has("guard"))
	actor.prepare_block(BattleMath.RULES.unarmed_block_armor)
	assert(actor.block_armor == BattleMath.RULES.unarmed_block_armor)
	var next := AbilityExecutor.apply_damage(attacker, actor, block + 1, "basic_strike", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(next.shield_blocked == 0 and next.shield_durability_after == 0)
	actor.commit_hero_result(hero)
	assert(shield.durability == 0 and session.equipment_instance_id("off_hand") == id)
	assert(session.carried_items[shield.item_id] == 2 and spare.to_dict() == spare_before)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {session.map_data.map_id: session.map_data})
	assert(restored != null and restored.equipment_instance_id("off_hand") == id)
	assert(restored.item_instance(id).durability == 0 and not BattleParticipant.from_hero(restored.hero).has_serviceable_shield())
	assert(restored.transfer_inventory_item("bag", bag_index, "equipment", "off_hand"))
	assert(restored.inventory_instance_id(bag_index) == id and restored.item_instance(id).durability == 0)
	assert(BattleParticipant.from_hero(restored.hero).has_serviceable_shield())
	assert(restored.repair_item_durability(id) > 0)
	assert(restored.transfer_inventory_item("bag", bag_index, "equipment", "off_hand"))
	assert(BattleParticipant.from_hero(restored.hero).has_serviceable_shield())


func _test_monster_weapon() -> void:
	var actor := _target()
	actor.equipped_weapon_id = "sword"
	actor._equipment.set_monster_weapon(actor.participant_id, actor.equipped_weapon_id)
	var instances: Dictionary = actor._equipment._monster_weapon_instances
	var instance := instances.values()[0] as ItemInstance
	ItemDurabilityService.damage(instances, instance.instance_id, instance.durability)
	assert(not actor.has_serviceable_weapon() and actor.weapon_damage(ItemDefinition.WeaponKind.MELEE) == 0)
	assert(AbilityCatalog.knows_ability(actor, AbilityCatalog.UNARMED_ABILITY_ID))
	assert(not AbilityCatalog.can_prepare(actor, MonsterWeaponStrike.ability_id("sword")))
