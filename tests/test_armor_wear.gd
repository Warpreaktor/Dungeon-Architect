extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var wear: int = ItemCatalog.get_item("armor_iron_cuirass").durability_profile.wear_damage
	assert(wear > 0)
	var seed := _seed_for_zone("torso")
	_test_contact(seed, wear)
	_test_no_contact(seed)
	_test_shield(seed, wear)
	_test_broken_slot_and_trap(seed, wear)
	_test_all_slots(wear)
	_test_mixed_block(seed, wear)
	_test_multihit(wear)
	_test_protection_matrix(seed, wear)
	_test_periodic_damage(seed, wear)
	_test_combined_wear(wear)
	_test_effect_overrides(seed, wear)
	_test_override_rejection()
	_test_area_overrides(wear)
	_test_multihit_override_resource()
	print("Armor wear: targeted slots, deterministic contact, snapshot and trap OK")
	quit()


func _seed_for_zone(zone_id: String) -> int:
	var rng := RandomNumberGenerator.new()
	for seed in range(10000):
		rng.seed = seed
		if BattleMath.RULES.hit_zones.choose_zone(rng).zone_id == zone_id:
			return seed
	assert(false, "No matching zone")
	return -1


func _session(with_armor: bool = true, with_shield: bool = false) -> GameSession:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "armor_wear_roundtrip"
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ["petushan", "volcha"])
	assert(session != null)
	if with_armor:
		assert(session._receive_item("armor_iron_cuirass", 2) == 2)
		assert(session._receive_item("helmet_iron_shishak", 1) == 1)
	if with_shield:
		assert(session._receive_item("shield", 2, [3, 4]) == 2)
	return session


func _attack(target: BattleParticipant, seed: int, amount: int = 10, pierce: float = 0.0, miss: bool = false) -> Dictionary:
	var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	actor.accuracy_bonus = -100 if miss else 100
	target.base_dodge_percent = 100 if miss else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return AbilityExecutor.apply_damage(actor, target, amount, "basic_strike", rng, pierce)


func _test_contact(seed: int, wear: int) -> void:
	var session := _session()
	var body_id := session.equipment_instance_id("body")
	var head_id := session.equipment_instance_id("head")
	var spare_id := session.inventory_instance_id(session.inventory_slot_ids().find("armor_iron_cuirass"))
	var body := session.item_instance(body_id)
	var head := session.item_instance(head_id)
	var spare := session.item_instance(spare_id)
	var before := body.to_dict()
	var head_before := head.to_dict()
	var spare_before := spare.to_dict()
	var target := BattleParticipant.from_hero(session.hero)
	var repeat_target := BattleParticipant.from_hero(session.hero)
	var hit := _attack(target, seed)
	assert(hit == _attack(repeat_target, seed))
	assert(hit.armor_absorbed > 0 and hit.armor_wear.instance_id == body_id and hit.armor_wear.slot == "body")
	assert(hit.armor_wear.amount == wear and not hit.armor_wear.has("roll"))
	assert(hit.armor_wear.durability_after == before.durability - wear)
	assert(not hit.armor_damaged)
	assert(body.to_dict() == before and head.to_dict() == head_before and spare.to_dict() == spare_before)
	var second := _attack(target, seed)
	assert(second.armor_wear.durability_after == before.durability - 2 * wear)
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	assert(body.durability == before.durability - 2 * wear)
	assert(head.to_dict() == head_before and spare.to_dict() == spare_before)
	var third := _attack(target, seed)
	assert(third.armor_wear.durability_after == before.durability - 3 * wear)
	target.commit_hero_result(session.hero)
	assert(body.durability == before.durability - 3 * wear)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {session.map_data.map_id: session.map_data})
	assert(restored != null and restored.item_instance(body_id).to_dict() == body.to_dict())
	assert(restored.item_instance(spare_id).to_dict() == spare_before)
	assert(BattleCombatLog.format_event(hit, "Hero", "Enemy").contains("прочность"))


func _test_no_contact(seed: int) -> void:
	var session := _session()
	var target := BattleParticipant.from_hero(session.hero)
	var body := session.item_instance(session.equipment_instance_id("body"))
	var before := body.to_dict()
	assert(not _attack(target, seed, 10, 1.0).has("armor_wear"))
	assert(not _attack(target, seed, 0).has("armor_wear"))
	var missed := _attack(target, seed, 10, 0.0, true)
	assert(missed.dodged and not missed.has("armor_wear"))
	target.energy_barrier_hp = 100
	assert(not _attack(target, seed).has("armor_wear"))
	target.energy_barrier_hp = 0
	var natural := BattleParticipant.from_hero(_session(false).hero)
	natural.defense = 5
	var natural_hit := _attack(natural, seed)
	assert(natural_hit.armor_absorbed > 0 and not natural_hit.has("armor_wear"))
	var monster := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	monster.defense = 5
	assert(not _attack(monster, seed).has("armor_wear"))
	assert(not _attack(target, _seed_for_zone("legs")).has("armor_wear"))
	target.commit_hero_result(session.hero)
	assert(body.to_dict() == before)


func _test_shield(seed: int, wear: int) -> void:
	var session := _session(true, true)
	var body := session.item_instance(session.equipment_instance_id("body"))
	var shield := session.item_instance(session.equipment_instance_id("off_hand"))
	var spare := session.item_instance(session.inventory_instance_id(session.inventory_slot_ids().find("shield")))
	var spare_before := spare.to_dict()
	var body_before := body.durability
	var before := shield.durability
	var target := BattleParticipant.from_hero(session.hero)
	target.prepare_block(2)
	var hit := _attack(target, seed, 30)
	assert(hit.armor_absorbed > 0 and hit.shield_blocked > 0 and hit.armor_wear.instance_id == body.instance_id)
	assert(hit.armor_wear.amount == wear and hit.shield_broken == shield.item_id and hit.armor_damaged)
	assert(hit.shield_durability_after == 0 and target.equipped_shield_id == shield.item_id and not target.has_serviceable_shield() and shield.durability == before)
	target.commit_hero_result(session.hero)
	assert(body.durability == body_before - wear)
	assert(session.resolve_broken_shield(session.hero) == shield.item_id)
	assert(session.item_instance(shield.instance_id) == shield and shield.durability == 0 and spare.to_dict() == spare_before)
	var shield_only := _session(false, true)
	var other_target := BattleParticipant.from_hero(shield_only.hero)
	other_target.defense = 0
	other_target.prepare_block(2)
	var shield_hit := _attack(other_target, seed, 1)
	assert(shield_hit.shield_blocked == 1 and not shield_hit.has("armor_wear"))
	var shield_id := shield_only.equipment_instance_id("off_hand")
	var initial := shield_only.item_instance(shield_id).durability
	other_target.commit_hero_result(shield_only.hero)
	other_target.commit_hero_result(shield_only.hero)
	assert(shield_only.item_instance(shield_id).durability == initial - 1)


func _test_broken_slot_and_trap(seed: int, wear: int) -> void:
	var session := _session(true, true)
	var body := session.item_instance(session.equipment_instance_id("body"))
	var head := session.item_instance(session.equipment_instance_id("head"))
	var shield := session.item_instance(session.equipment_instance_id("off_hand"))
	var initial_head := head.durability
	var initial_shield := shield.durability
	assert(session.damage_item_durability(body.instance_id, body.durability - 1) > 0)
	var target := BattleParticipant.from_hero(session.hero)
	var first := _attack(target, seed)
	assert(first.armor_wear.instance_id == body.instance_id and first.armor_wear.amount == 1 and first.armor_wear.durability_after == 0)
	var second := _attack(target, seed)
	assert(second.hit_zone_id == "torso" and not second.has("armor_wear"))
	var head_hit := _attack(target, _seed_for_zone("head"))
	assert(head_hit.armor_wear.instance_id == head.instance_id and head_hit.armor_wear.amount == wear)
	target.commit_hero_result(session.hero)
	assert(body.durability == 0 and head.durability == initial_head - wear and shield.durability == initial_shield)
	assert(session.damage_equipped_armor(session.party[1], 3).is_empty())
	assert(session.damage_equipped_armor(HeroState.new(), 3).is_empty())
	assert(session.damage_equipped_armor(session.hero, -1).is_empty())
	var trap := session.damage_equipped_armor(session.hero, head.durability + 100)
	assert(trap.instance_id == head.instance_id and trap.durability_after == 0 and head.durability == 0)
	assert(session.damage_equipped_armor(session.hero, 3).is_empty() and shield.durability == initial_shield)
	var spare_id := session.inventory_instance_id(session.inventory_slot_ids().find("armor_iron_cuirass"))
	var spare := session.item_instance(spare_id)
	session.inventory_member = session.party[1]
	assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find("armor_iron_cuirass"), "equipment", "body"))
	var before := spare.durability
	var result := session.damage_equipped_armor(session.party[1], 2)
	assert(result.instance_id == spare_id and spare.durability == before - 2 and body.durability == 0)


func _test_all_slots(wear: int) -> void:
	var session := _session(true, true)
	assert(session._receive_item("boots_bast_shoes", 1) == 1)
	assert(session._receive_item("gloves_cloth_wraps", 1) == 1)
	assert(session._receive_item("belt_rope", 1) == 1)
	assert(session._receive_item("sword", 1) == 1)
	var profile := BattleMath.RULES.hit_zones
	var before: Dictionary = {}
	for instance in session.hero.item_instances.values():
		before[instance.instance_id] = instance.to_dict()
	var target := BattleParticipant.from_hero(session.hero)
	for zone in profile.zones:
		var id := session.equipment_instance_id(zone.equipment_slot_id)
		assert(not id.is_empty())
		var hit := _attack(target, _seed_for_zone(zone.zone_id), 1)
		assert(hit.hit_zone_id == zone.zone_id and hit.armor_wear.hit_zone_id == zone.zone_id)
		assert(hit.armor_wear.slot == zone.equipment_slot_id and hit.armor_wear.instance_id == id)
		assert(hit.armor_wear.amount == wear and not hit.armor_wear.has("roll"))
		assert(hit.armor_wear.durability_after == int(before[id].durability) - wear)
	for id in before:
		assert(session.item_instance(id).to_dict() == before[id])
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	for id in before:
		var expected: Dictionary = before[id].duplicate(true)
		for zone in profile.zones:
			if session.equipment_instance_id(zone.equipment_slot_id) == id:
				expected.durability -= wear
		assert(session.item_instance(id).to_dict() == expected)
	var unprotected := _session(false)
	assert(unprotected._receive_item("boots_bast_shoes", 1) == 1)
	var bare_target := BattleParticipant.from_hero(unprotected.hero)
	bare_target.defense = 0
	var boot_hit := _attack(bare_target, _seed_for_zone("legs"), 1)
	assert(boot_hit.armor_absorbed == 0 and boot_hit.armor_wear.slot == "boots")
	var boots := ItemCatalog.get_item("boots_bast_shoes")
	var saved_profile := boots.durability_profile
	var disabled := saved_profile.duplicate() as ItemDurabilityProfile
	disabled.enabled = false
	boots.durability_profile = disabled
	var no_wear := _attack(bare_target, _seed_for_zone("legs"), 1)
	boots.durability_profile = saved_profile
	assert(no_wear.hit_zone_id == "legs" and not no_wear.has("armor_wear"))
	var custom := saved_profile.duplicate() as ItemDurabilityProfile
	custom.wear_damage = wear + 2
	custom.wear_chance_percent = 0
	boots.durability_profile = custom
	var custom_hit := _attack(bare_target, _seed_for_zone("legs"), 1)
	custom.wear_damage = 0
	var zero_wear := _attack(bare_target, _seed_for_zone("legs"), 1)
	boots.durability_profile = saved_profile
	assert(custom_hit.armor_wear.amount == wear + 2 and not zero_wear.has("armor_wear"))
	var invalid := HitZoneDefinition.new()
	invalid.equipment_slot_id = "main_hand"
	assert(target._equipment.wear_armor(invalid).is_empty())


func _test_mixed_block(seed: int, wear: int) -> void:
	var session := _session(true, true)
	var target := BattleParticipant.from_hero(session.hero)
	var shield := session.item_instance(session.equipment_instance_id("off_hand"))
	var armor := session.item_instance(session.equipment_instance_id("body"))
	var shield_before := shield.durability
	var armor_before := armor.durability
	target.prepare_block(2)
	var raw := BattleMath.passive_armor_absorption(10000, target.effective_defense()) + 1
	var fully_absorbed := _attack(target, seed, 1)
	assert(fully_absorbed.armor_absorbed == 1 and fully_absorbed.shield_blocked == 0)
	assert(fully_absorbed.shield_durability_after == shield_before and fully_absorbed.armor_wear.amount == wear)
	target.prepare_block(2)
	var hit := _attack(target, seed, raw)
	assert(hit.armor_absorbed > 0 and hit.shield_blocked == 1 and not hit.has("armor_wear"))
	assert(hit.shield_durability_after == shield_before - 1 and hit.shield_broken.is_empty())
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	assert(armor.durability == armor_before - wear and shield.durability == shield_before - 1)


func _test_multihit(wear: int) -> void:
	var session := _session()
	var target := BattleParticipant.from_hero(session.hero)
	var body := session.item_instance(session.equipment_instance_id("body"))
	var head := session.item_instance(session.equipment_instance_id("head"))
	var body_before := body.durability
	var head_before := head.durability
	var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	actor.accuracy_bonus = 100
	target.base_dodge_percent = 0
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_armor_multihit"
	ability.display_name = "Удар"
	var effect := AbilityEffectDefinition.new()
	effect.amount = 3
	effect.hit_count = 3
	ability.effects = [effect]
	actor.personal_ability_ids.append(ability.ability_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var context := BattleContext.new({"hero": target, "enemy": actor}, rng)
	var probe := RandomNumberGenerator.new()
	probe.seed = rng.seed
	var outcome := AbilityExecutor.execute_definition(context, "enemy", "hero", ability)
	assert(outcome.success)
	var hits: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(hits.size() == effect.hit_count)
	var body_loss := 0
	var head_loss := 0
	for hit in hits:
		var zone := BattleMath.RULES.hit_zones.choose_zone(probe)
		assert(hit.hit_zone_id == zone.zone_id)
		match zone.equipment_slot_id:
			"body":
				assert(hit.armor_wear.instance_id == body.instance_id and hit.armor_wear.amount == wear)
				body_loss += wear
			"head":
				assert(hit.armor_wear.instance_id == head.instance_id and hit.armor_wear.amount == wear)
				head_loss += wear
			_:
				assert(not hit.has("armor_wear"))
	assert(rng.state == probe.state)
	target.commit_hero_result(session.hero)
	assert(body.durability == body_before - body_loss and head.durability == head_before - head_loss)


func _test_protection_matrix(seed: int, wear: int) -> void:
	var reference := BattleParticipant.from_hero(_session(true, true).hero)
	var armor := BattleMath.passive_armor_absorption(10000, reference.effective_defense())
	reference.prepare_block(2)
	var shield := reference.block_armor
	assert(armor > 0 and shield > 0)
	var melee := AbilityDefinition.DamageDelivery.MELEE
	var ranged := AbilityDefinition.DamageDelivery.RANGED
	var magic := AbilityDefinition.DamageDelivery.MAGIC
	# name, raw, barrier, pierce, block, shield equipped, delivery, physical contact, armor contact, miss
	var cases := [
		["passive_absorption", 1, 0, 0.0, false, true, melee, true, true, false],
		["idle_shield", armor + 1, 0, 0.0, false, true, melee, true, true, false],
		["ranged", armor + 1, 0, 0.0, false, true, ranged, true, true, false],
		["ranged_shield", armor + 1, 0, 0.0, true, true, ranged, true, false, false],
		["magic", armor + 1, 0, 0.0, false, true, magic, false, false, false],
		["magic_shield", armor + 1, 0, 0.0, true, true, magic, false, false, false],
		["full_barrier", armor + shield + 1, armor + shield + 1, 0.0, true, true, melee, false, false, false],
		["partial_barrier", armor + 3, 2, 0.0, false, true, melee, true, true, false],
		["partial_barrier_shield", armor + 3, 2, 0.0, true, true, melee, true, false, false],
		["zero", 0, 0, 0.0, true, true, melee, false, false, false],
		["full_pierce", armor + 1, 0, 1.0, true, true, melee, true, false, false],
		["rounded_full_pierce", 1, 0, 0.5, true, true, melee, true, false, false],
		["partial_pierce", 2 * (armor + 1), 0, 0.5, false, true, melee, true, true, false],
		["partial_pierce_passive", 2, 0, 0.5, true, true, melee, true, true, false],
		["pierced_hp_full_shield", 2 * (armor + 1), 0, 0.5, true, true, melee, true, false, false],
		["pierced_hp_partial_shield", 2 * (armor + shield + 1), 0, 0.5, true, true, melee, true, true, false],
		["full_shield", armor + 1, 0, 0.0, true, true, melee, true, false, false],
		["partial_shield", armor + shield + 1, 0, 0.0, true, true, melee, true, true, false],
		["passive_before_shield", 1, 0, 0.0, true, true, melee, true, true, false],
		["unarmed_block", armor + 1, 0, 0.0, true, false, melee, true, true, false],
		["dodge", armor + shield + 1, 2, 0.0, true, true, melee, false, false, true],
	]
	for row in cases:
		var label: String = row[0]
		var session := _session(true, row[5])
		var target := BattleParticipant.from_hero(session.hero)
		var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
		actor.accuracy_bonus = -100 if row[9] else 100
		target.base_dodge_percent = 100 if row[9] else 0
		target.energy_barrier_hp = row[2]
		if row[4]:
			target.prepare_block(2)
		var block_before := target.block_armor
		var hp_before := target.health
		var body := session.item_instance(session.equipment_instance_id("body"))
		var head := session.item_instance(session.equipment_instance_id("head"))
		var body_before := body.durability
		var head_before := head.durability
		var shield_id := session.equipment_instance_id("off_hand")
		var shield_instance := session.item_instance(shield_id)
		var shield_before := shield_instance.durability if shield_instance != null else -1
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var probe := RandomNumberGenerator.new()
		probe.seed = seed
		var hit := AbilityExecutor.apply_damage(actor, target, row[1], "test_protection", rng, row[3], 0, row[6], row[9])
		assert(hit.dodged == row[9], label)
		assert(hit.physical_contact == row[7] and hit.armor_contact == row[8], label)
		assert(hit.has("hit_zone_id") == row[7] and hit.has("armor_wear") == row[8], label)
		if row[9]:
			probe.randf()
		elif row[7]:
			assert(hit.hit_zone_id == BattleMath.RULES.hit_zones.choose_zone(probe).zone_id, label)
		assert(rng.state == probe.state, label)
		var after_barrier: int = 0 if row[9] else maxi(int(row[1]) - int(row[2]), 0)
		var pierced := ceili(float(after_barrier) * float(row[3]))
		var absorbed := mini(after_barrier - pierced, armor)
		var shield_incoming := after_barrier - pierced - absorbed
		var blocked := mini(shield_incoming, block_before)
		var shield_blocked := blocked if row[5] else 0
		var hp_loss := after_barrier - absorbed - blocked
		assert(hit.armor_absorbed == absorbed and hit.block_absorbed == blocked and hit.shield_blocked == shield_blocked, label)
		assert(hit.damage == hp_loss and hit.hp_damage == mini(hp_before, hp_loss), label)
		assert(target.energy_barrier_hp == (int(row[2]) if row[9] else maxi(int(row[2]) - int(row[1]), 0)), label)
		if row[8]:
			assert(hit.armor_wear.instance_id == body.instance_id and hit.armor_wear.amount == wear, label)
		assert(body.durability == body_before and head.durability == head_before, label)
		target.commit_hero_result(session.hero)
		target.commit_hero_result(session.hero)
		assert(body.durability == body_before - (wear if row[8] else 0) and head.durability == head_before, label)
		if shield_instance != null:
			var expected_shield := maxi(shield_before - (shield_incoming if shield_blocked > 0 else 0), 0)
			assert(shield_instance.durability == expected_shield, label)
			assert(hit.shield_durability_after == expected_shield, label)
	print("Armor protection matrix: %d cases OK" % cases.size())


func _test_periodic_damage(seed: int, wear: int) -> void:
	var session := _session(true, true)
	var target := BattleParticipant.from_hero(session.hero)
	var body := session.item_instance(session.equipment_instance_id("body"))
	var shield := session.item_instance(session.equipment_instance_id("off_hand"))
	var before := body.durability
	var shield_before := shield.durability
	assert(_attack(target, seed, 1).armor_wear.amount == wear)
	# A previous contact must not leak into missed or periodic damage events.
	var miss := _attack(target, seed, 1, 0.0, true)
	assert(miss.dodged and not miss.armor_contact and not miss.has("armor_wear"))
	target.prepare_block(2)
	var block_before := target.block_armor
	var health_before := target.health
	for id in ["test_bleeding", "test_poison"]:
		var effect := AbilityEffectDefinition.new()
		effect.kind = AbilityEffectDefinition.Kind.APPLY_STATUS
		effect.status_id = id
		effect.status_clock = AbilityEffectDefinition.Clock.OWNER_PHASE
		effect.duration_ticks = 2
		effect.tick_damage = 1
		target.apply_status(effect, 0)
	var events := target.owner_phase_status_damage_events(target.participant_id)
	assert(events.size() == 2 and target.health == health_before - 2)
	for event in events:
		assert(event.type == "status_tick" and not event.has("armor_wear") and not event.has("hit_zone_id"))
	assert(target.block_armor == block_before)
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	assert(body.durability == before - wear and shield.durability == shield_before)


func _test_combined_wear(wear: int) -> void:
	var source := _session(false)
	assert(source._receive_item("sword", 1) == 1)
	if source.hero.equipped_weapon_id != "sword":
		assert(source.equip_item("sword"))
	var weapon := source.item_instance(source.equipment_instance_id("main_hand"))
	var weapon_before := weapon.durability
	var destination := _session(true, true)
	var body := destination.item_instance(destination.equipment_instance_id("body"))
	var shield := destination.item_instance(destination.equipment_instance_id("off_hand"))
	var body_before := body.durability
	var shield_before := shield.durability
	var actor := BattleParticipant.from_hero(source.hero, "hero")
	var target := BattleParticipant.from_hero(destination.hero, "enemy")
	target.team_id = "enemies"
	actor.accuracy_bonus = 100
	target.base_dodge_percent = 0
	target.prepare_block(2)
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_combined_wear"
	ability.display_name = "Удар"
	ability.damage_source = AbilityDefinition.DamageSource.WEAPON
	var effect := AbilityEffectDefinition.new()
	effect.amount = BattleMath.passive_armor_absorption(10000, target.effective_defense()) + target.block_armor + 1
	effect.hit_count = 2
	ability.effects = [effect]
	actor.personal_ability_ids.append(ability.ability_id)
	var parameters := ItemDurabilityService.wear_parameters(ItemCatalog.get_item("sword"), true)
	var probe := RandomNumberGenerator.new()
	var seed := -1
	for candidate in range(10000):
		probe.seed = candidate
		var all_torso := true
		for index in range(effect.hit_count):
			all_torso = BattleMath.RULES.hit_zones.choose_zone(probe).zone_id == "torso" and all_torso
		if all_torso and probe.randi_range(1, 100) <= parameters.x:
			seed = candidate
			break
	assert(seed >= 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var result := AbilityExecutor.execute_definition(BattleContext.new({"hero": actor, "enemy": target}, rng), "hero", "enemy", ability)
	assert(result.success)
	var hits: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	var weapon_wear: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "weapon_wear")
	assert(hits.size() == effect.hit_count and weapon_wear.size() == 1)
	assert(hits[0].shield_blocked > 0 and hits[0].shield_broken == shield.item_id and hits[1].shield_blocked == 0)
	for hit in hits:
		assert(hit.armor_contact and hit.armor_wear.instance_id == body.instance_id and hit.armor_wear.amount == wear)
	assert(weapon_wear[0].instance_id == weapon.instance_id and weapon_wear[0].amount == parameters.y)
	assert(rng.state == probe.state)
	for index in range(2):
		actor.commit_hero_result(source.hero)
		target.commit_hero_result(destination.hero)
	assert(weapon.durability == weapon_before - parameters.y)
	assert(body.durability == body_before - effect.hit_count * wear)
	assert(shield_before > 0 and shield.durability == 0)


func _single_zone_profile(zone_id: String) -> HitZoneProfile:
	var profile := HitZoneProfile.new()
	profile.zones.append(BattleMath.RULES.hit_zones.zone_for_id(zone_id).duplicate() as HitZoneDefinition)
	return profile


func _test_effect_overrides(seed: int, wear: int) -> void:
	var head_profile := _single_zone_profile("head")
	var empty_profile := _single_zone_profile("legs")
	var cases := [
		[null, -1, "torso", wear],
		[head_profile, -1, "head", wear],
		[null, wear + 2, "torso", wear + 2],
		[head_profile, wear + 2, "head", wear + 2],
		[head_profile, 0, "head", 0],
		[empty_profile, wear + 2, "legs", 0],
	]
	for row in cases:
		var session := _session()
		var target := BattleParticipant.from_hero(session.hero)
		var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
		actor.accuracy_bonus = 100
		target.base_dodge_percent = 0
		var effect := AbilityEffectDefinition.new()
		effect.amount = 1
		effect.hit_zones_override = row[0]
		effect.armor_wear_damage_override = row[1]
		var ability := AbilityDefinition.new()
		ability.ability_id = "test_override"
		ability.display_name = "Удар"
		ability.description = "Износ: {effect_0_armor_wear_damage_override}"
		ability.effects = [effect]
		actor.personal_ability_ids.append(ability.ability_id)
		assert(ability.validation_error().is_empty())
		assert(ability.get_description() == "Износ: %d" % row[1])
		var body := session.item_instance(session.equipment_instance_id("body"))
		var head := session.item_instance(session.equipment_instance_id("head"))
		var body_before := body.durability
		var head_before := head.durability
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var probe := RandomNumberGenerator.new()
		probe.seed = seed
		var profile: HitZoneProfile = row[0] if row[0] != null else BattleMath.RULES.hit_zones
		assert(profile.choose_zone(probe).zone_id == row[2])
		var result := AbilityExecutor.execute_definition(BattleContext.new({"enemy": actor, "hero": target}, rng), "enemy", "hero", ability)
		assert(result.success)
		var hits: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
		assert(hits.size() == 1 and hits[0].hit_zone_id == row[2] and hits[0].armor_contact)
		assert(hits[0].raw_damage == AbilityExecutor.preview_damage(actor, ability, effect, target))
		assert(hits[0].has("armor_wear") == (int(row[3]) > 0))
		if int(row[3]) > 0:
			assert(hits[0].armor_wear.amount == row[3])
		assert(rng.state == probe.state)
		target.commit_hero_result(session.hero)
		target.commit_hero_result(session.hero)
		assert(body.durability == body_before - (int(row[3]) if row[2] == "torso" else 0))
		assert(head.durability == head_before - (int(row[3]) if row[2] == "head" else 0))

	var session := _session(true, true)
	var target := BattleParticipant.from_hero(session.hero)
	var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	var effect := AbilityEffectDefinition.new()
	effect.hit_zones_override = head_profile
	effect.armor_wear_damage_override = wear + 2
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var armor := BattleMath.passive_armor_absorption(10000, target.effective_defense())
	target.prepare_block(2)
	var hit := AbilityExecutor.apply_damage(actor, target, armor + 1, "test", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false, effect)
	assert(hit.hit_zone_id == "head" and hit.shield_blocked == 1 and not hit.has("armor_wear"))
	var magic := AbilityExecutor.apply_damage(actor, target, 1, "test", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MAGIC, false, effect)
	assert(not magic.has("armor_wear") and not magic.has("hit_zone_id"))
	var piercing := AbilityExecutor.apply_damage(actor, target, 1, "test", rng, 1.0, 0, AbilityDefinition.DamageDelivery.RANGED, false, effect)
	assert(piercing.hit_zone_id == "head" and not piercing.has("armor_wear"))
	target.energy_barrier_hp = 1
	var barrier := AbilityExecutor.apply_damage(actor, target, 1, "test", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false, effect)
	assert(not barrier.has("hit_zone_id") and not barrier.has("armor_wear"))
	var head := session.item_instance(session.equipment_instance_id("head"))
	var before := head.durability
	target.commit_hero_result(session.hero)
	assert(head.durability == before)


func _test_override_rejection() -> void:
	var session := _session()
	var actor := BattleParticipant.from_hero(session.hero)
	var target := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	var effect := AbilityEffectDefinition.new()
	var ability := AbilityDefinition.new()
	ability.ability_id = "invalid_wear"
	ability.display_name = "Удар"
	ability.effects = [effect]
	ability.resource_costs = {"energy": 1}
	actor.personal_ability_ids.append(ability.ability_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4284
	var initial_state := rng.state
	var energy := actor.current_energy()
	var hp := target.health
	var context := BattleContext.new({"hero": actor, "enemy": target}, rng)
	for value in [-2, 1000001]:
		effect.armor_wear_damage_override = value
		assert(not ability.validation_error().is_empty())
		assert(not AbilityExecutor.execute_definition(context, "hero", "enemy", ability).success)
	effect.armor_wear_damage_override = -1
	effect.hit_zones_override = HitZoneProfile.new()
	assert(not ability.validation_error().is_empty())
	assert(not AbilityExecutor.execute_definition(context, "hero", "enemy", ability).success)
	effect.hit_zones_override = _single_zone_profile("head")
	effect.kind = AbilityEffectDefinition.Kind.HEAL
	assert(not ability.validation_error().is_empty())
	assert(not AbilityExecutor.execute_definition(context, "hero", "enemy", ability).success)
	assert(actor.current_energy() == energy and target.health == hp and rng.state == initial_state)


func _test_area_overrides(wear: int) -> void:
	var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	actor.accuracy_bonus = 100
	var first := _session()
	var second := _session()
	var target_a := BattleParticipant.from_hero(first.hero, "a")
	var target_b := BattleParticipant.from_hero(second.hero, "b")
	target_a.base_dodge_percent = 0
	target_b.base_dodge_percent = 0
	var effect := AbilityEffectDefinition.new()
	effect.amount = 1
	effect.hit_zones_override = _single_zone_profile("head")
	effect.armor_wear_damage_override = wear + 1
	var torso_effect := AbilityEffectDefinition.new()
	torso_effect.amount = 1
	torso_effect.hit_zones_override = _single_zone_profile("torso")
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_area_override"
	ability.display_name = "Удар"
	ability.affects_all_enemies = true
	ability.effects = [effect, torso_effect]
	actor.personal_ability_ids.append(ability.ability_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4284
	var result := AbilityExecutor.execute_definition(BattleContext.new({"enemy": actor, "a": target_a, "b": target_b}, rng), "enemy", "a", ability)
	assert(result.success)
	var hits: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(hits.size() == 4)
	for index in range(hits.size()):
		assert(hits[index].hit_zone_id == ("head" if index % 2 == 0 else "torso"))
		assert(hits[index].armor_wear.amount == (wear + 1 if index % 2 == 0 else wear))
	for session: GameSession in [first, second]:
		var target := target_a if session == first else target_b
		var head := session.item_instance(session.equipment_instance_id("head"))
		var body := session.item_instance(session.equipment_instance_id("body"))
		var head_before: int = head.durability
		var body_before: int = body.durability
		target.commit_hero_result(session.hero)
		assert(head.durability == head_before - wear - 1 and body.durability == body_before - wear)


func _test_multihit_override_resource() -> void:
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_override_multihit"
	ability.display_name = "Удар"
	var effect := AbilityEffectDefinition.new()
	effect.amount = 1
	effect.hit_count = 3
	effect.hit_zones_override = _single_zone_profile("head")
	effect.armor_wear_damage_override = 3
	ability.effects = [effect]
	var path := "user://test_armor_override_%d.tres" % OS.get_process_id()
	assert(ResourceSaver.save(ability, path) == OK)
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
	assert(DirAccess.remove_absolute(path) == OK)
	assert(loaded != null and loaded.validation_error().is_empty())
	assert(loaded.effects[0].armor_wear_damage_override == effect.armor_wear_damage_override)
	assert(loaded.effects[0].hit_zones_override.zone_for_id("head").equipment_slot_id == "head")
	var session := _session()
	var head := session.item_instance(session.equipment_instance_id("head"))
	var body := session.item_instance(session.equipment_instance_id("body"))
	var body_before := body.durability
	head.durability = effect.armor_wear_damage_override + 1
	var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	actor.accuracy_bonus = 100
	actor.personal_ability_ids.append(loaded.ability_id)
	var target := BattleParticipant.from_hero(session.hero)
	target.base_dodge_percent = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4284
	var result := AbilityExecutor.execute_definition(BattleContext.new({"enemy": actor, "hero": target}, rng), "enemy", "hero", loaded)
	assert(result.success)
	var hits: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(hits.size() == effect.hit_count)
	for hit in hits:
		assert(hit.hit_zone_id == "head")
	assert(hits[0].armor_wear.amount == effect.armor_wear_damage_override and hits[0].armor_wear.durability_after == 1)
	assert(hits[1].armor_wear.amount == 1 and hits[1].armor_wear.durability_after == 0)
	assert(not hits[2].has("armor_wear"))
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	assert(head.durability == 0 and body.durability == body_before)
