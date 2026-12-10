extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_weapon_breakage()
	_test_armor_breakage()
	_test_armor_repair_lifecycle()
	_test_combat_durability_notifications()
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
	var weapon := ItemCatalog.get_item(actor.equipped_weapon_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rng_state := rng.state
	for index in range(weapon.base_durability() + 1):
		assert(actor._equipment.wear_weapon(weapon.item_id, weapon.weapon_kind, true, rng).is_empty())
		assert(actor.has_serviceable_weapon())
		assert(actor.weapon_damage(weapon.weapon_kind) == weapon.weapon_damage)
	assert(rng.state == rng_state)
	assert(actor.compact_durability_text().is_empty())
	assert(actor.durability_details().is_empty())
	assert(not actor.has_broken_equipment())
	assert(AbilityCatalog.get_ability(MonsterWeaponStrike.ability_id(weapon.item_id)).unavailable_reason(actor).is_empty())


func _test_armor_repair_lifecycle() -> void:
	var session := _session()
	var hero := session.hero
	var baseline := CharacterStats.hero_values(hero)
	var item := ItemCatalog.get_item("armor_iron_cuirass")
	var reward := session._materialize_reward({"item_id": item.item_id, "quantity": 1}, session.trap_random)
	var draft := ItemInstance.from_dict(reward.instances[0])
	var options := {"quality_id": "masterwork", "rarity": ItemInstance.Rarity.RARE,
		"affix_ids": ["vigor", "warding"], "modifiers": {
			"health_bonus": ItemMagicCatalog.affix("vigor").maximum_value,
			"armor_bonus": ItemMagicCatalog.affix("warding").maximum_value}}
	var enchanted := draft.configured_copy(options, true)
	assert(enchanted != null)
	reward.instances[0] = enchanted.to_dict()
	assert(session._receive_reward(reward, session.player_pos) == 1)
	var id := session.equipment_instance_id("body")
	var armor := session.item_instance(id)
	assert(armor.to_dict() == enchanted.to_dict())
	assert(session._receive_item(item.item_id, 1) == 1)
	var other := session.party[1]
	session.inventory_member = other
	assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find(item.item_id), "equipment", "body"))
	var other_id := session.equipment_instance_id("body", other)
	var other_before := session.item_instance(other_id).to_dict()
	var full_stats := CharacterStats.hero_values(hero)
	assert(full_stats.defense > baseline.defense and full_stats.max_health > baseline.max_health)
	assert(session.damage_item_durability(id, armor.durability - 1) > 0)
	assert(hero.critical_equipment().size() == 1 and hero.critical_equipment()[0].durability == 1)
	assert(other.critical_equipment().is_empty())
	hero.health = hero.effective_max_health()
	var combat := CombatSession.for_encounter([MonsterCatalog.get_monster("skeleton")], hero, 42, session.party)
	session.active_combat = combat
	var fighter := combat.battle_state.get_hero()
	var attacker := combat.battle_state.get_enemy()
	var changed: Array[String] = []
	session.item_durability_changed.connect(func(instance_id: String) -> void:
		changed.append(instance_id)
		assert(hero.defense == CharacterStats.hero_base_defense(hero))
		assert(hero.health <= hero.effective_max_health()))
	var rng := RandomNumberGenerator.new()
	for seed_value in range(10000):
		rng.seed = seed_value
		if BattleMath.RULES.hit_zones.choose_zone(rng).zone_id == "torso":
			rng.seed = seed_value
			break
	var hit := AbilityExecutor.apply_damage(attacker, fighter, 1, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(hit.armor_absorbed == 1 and hit.armor_wear.durability_after == 0)
	assert(fighter.max_health == baseline.max_health and fighter.effective_defense() == baseline.defense)
	assert(armor.durability == 1 and changed.is_empty())
	combat.sync_hero_results()
	combat.sync_hero_results()
	assert(changed == [id] and armor.durability == 0)
	assert(hero.critical_equipment().size() == 1 and hero.critical_equipment()[0].durability == 0)
	assert(CharacterStats.hero_values(hero) == baseline and session.equipment_instance_id("body", hero) == id)
	assert(session.item_instance(other_id).to_dict() == other_before)
	session.active_combat = null
	var first := session.map_data
	var second := DungeonMap.create_blank(8, 8)
	second.map_id = "equipment_repair_floor"
	assert(second.place_entity("player_spawn", 2, 2))
	assert(session.enter_map(second))
	var maps := {first.map_id: first, second.map_id: second}
	var saved: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var loaded := GameSession.from_progress_snapshot(saved, maps)
	assert(loaded != null and loaded.equipment_instance_id("body", loaded.hero) == id)
	var broken := loaded.item_instance(id)
	assert(JSON.parse_string(JSON.stringify(broken.to_dict())) == JSON.parse_string(JSON.stringify(armor.to_dict())))
	assert(CharacterStats.hero_values(loaded.hero) == baseline)
	var preview := loaded.preview_item_repair(id)
	assert(preview.status == ItemDurabilityService.RepairStatus.AVAILABLE)
	assert(loaded.hero.critical_equipment() == hero.critical_equipment())
	assert(loaded.repair_item_durability(id) == preview.restored)
	assert(loaded.hero.critical_equipment().is_empty())
	assert(broken.durability == preview.target_maximum and broken.durability_limit == preview.target_maximum)
	assert(CharacterStats.hero_values(loaded.hero) == full_stats and loaded.hero.health == baseline.max_health)
	assert(loaded.item_instance(other_id).to_dict() == other_before)
	var repaired := broken.to_dict()
	assert(loaded.enter_map(first))
	saved = JSON.parse_string(JSON.stringify(loaded.progress_snapshot()))
	loaded = GameSession.from_progress_snapshot(saved, maps)
	assert(loaded != null and loaded.item_instance(id).to_dict() == repaired)
	var trap := loaded.damage_equipped_armor(loaded.hero, preview.target_maximum)
	assert(trap.instance_id == id and trap.durability_after == 0)
	assert(CharacterStats.hero_values(loaded.hero) == baseline)
	assert(loaded.item_instance(other_id).to_dict() == other_before)


func _test_combat_durability_notifications() -> void:
	var session := _session()
	assert(session._receive_item("shield", 1, [1]) == 1)
	assert(session._receive_item("sword", 1) == 1)
	var shield_id := session.equipment_instance_id("off_hand")
	var weapon_id := session.equipment_instance_id("main_hand")
	var weapon := session.item_instance(weapon_id)
	var definition := ItemCatalog.get_item(weapon.item_id)
	var changed: Array[String] = []
	session.item_durability_changed.connect(func(instance_id: String) -> void: changed.append(instance_id))
	var combat := CombatSession.for_encounter([MonsterCatalog.get_monster("skeleton")], session.hero, 41, session.party)
	session.active_combat = combat
	var fighter := combat.battle_state.get_hero()
	var attacker := combat.battle_state.get_enemy()
	fighter.prepare_block(BattleMath.RULES.unarmed_block_armor)
	var hit := AbilityExecutor.apply_damage(attacker, fighter, fighter.block_armor + 1, "basic_strike", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(hit.shield_durability_after == 0)
	var rng := RandomNumberGenerator.new()
	for seed_value in range(10000):
		rng.seed = seed_value
		if rng.randi_range(1, 100) <= ItemDurabilityService.wear_parameters(definition).x:
			rng.seed = seed_value
			break
	var wear := fighter._equipment.wear_weapon(definition.item_id, definition.weapon_kind, false, rng)
	assert(wear.amount > 0 and changed.is_empty())
	combat.sync_hero_results()
	assert(changed.size() == 2 and changed.has(shield_id) and changed.has(weapon_id))
	assert(session.item_instance(shield_id).durability == 0 and weapon.durability == wear.durability_after)
	combat.sync_hero_results()
	assert(changed.size() == 2)
	session.active_combat = null
	combat.item_durability_changed.emit(shield_id)
	assert(changed.size() == 2)
	assert(session.repair_item_durability(shield_id) > 0 and changed.size() == 3 and changed.back() == shield_id)
