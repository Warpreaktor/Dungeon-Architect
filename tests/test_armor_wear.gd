extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var armor := ItemCatalog.get_item("armor_iron_cuirass")
	var params := ItemDurabilityService.wear_parameters(armor)
	assert(params.x > 0 and params.y > 0)
	var seed := _seed_for_roll(1, params.x)
	_test_contact(seed, params)
	_test_no_contact(seed, params)
	_test_shield(seed, params)
	_test_priority_and_trap(seed, params)
	_test_threshold(seed)
	_test_mixed_block(seed, params)
	_test_multihit(params)
	print("Armor wear: OK")
	quit()


func _seed_for_roll(low: int, high: int) -> int:
	var rng := RandomNumberGenerator.new()
	for seed in range(10000):
		rng.seed = seed
		BattleMath.RULES.hit_zones.choose_zone(rng)
		var roll := rng.randi_range(1, 100)
		if roll >= low and roll <= high:
			return seed
	assert(false, "No matching seed")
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


func _test_contact(seed: int, params: Vector2i) -> void:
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
	assert(hit.armor_wear.amount == params.y and hit.armor_wear.chance == params.x)
	assert(hit.armor_wear.durability_after == before.durability - params.y)
	assert(not hit.armor_damaged)
	assert(body.to_dict() == before and head.to_dict() == head_before and spare.to_dict() == spare_before)
	var second := _attack(target, seed)
	assert(second.armor_wear.durability_after == before.durability - 2 * params.y)
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	assert(body.durability == before.durability - 2 * params.y)
	assert(head.to_dict() == head_before and spare.to_dict() == spare_before)
	var third := _attack(target, seed)
	assert(third.armor_wear.durability_after == before.durability - 3 * params.y)
	target.commit_hero_result(session.hero)
	assert(body.durability == before.durability - 3 * params.y)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {session.map_data.map_id: session.map_data})
	assert(restored != null and restored.item_instance(body_id).to_dict() == body.to_dict())
	assert(restored.item_instance(spare_id).to_dict() == spare_before)
	assert(BattleCombatLog.format_event(hit, "Hero", "Enemy").contains("прочность"))


func _test_no_contact(seed: int, params: Vector2i) -> void:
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
	if params.x < 100:
		var no_loss := _attack(target, _seed_for_roll(params.x + 1, 100))
		assert(no_loss.armor_wear.amount == 0)
	target.commit_hero_result(session.hero)
	assert(body.to_dict() == before)


func _test_shield(seed: int, params: Vector2i) -> void:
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
	assert(hit.armor_wear.amount == params.y and hit.shield_broken == shield.item_id and hit.armor_damaged)
	assert(hit.shield_durability_after == 0 and target.equipped_shield_id == shield.item_id and not target.has_serviceable_shield() and shield.durability == before)
	target.commit_hero_result(session.hero)
	assert(body.durability == body_before - params.y)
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


func _test_priority_and_trap(seed: int, params: Vector2i) -> void:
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
	assert(second.armor_wear.instance_id == head.instance_id and second.armor_wear.amount == params.y)
	target.commit_hero_result(session.hero)
	assert(body.durability == 0 and head.durability == initial_head - params.y and shield.durability == initial_shield)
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


func _test_threshold(seed: int) -> void:
	var session := _session()
	var target := BattleParticipant.from_hero(session.hero)
	var item := ItemCatalog.get_item("armor_iron_cuirass")
	var old_profile := item.durability_profile
	var local_profile := old_profile.duplicate() as ItemDurabilityProfile
	local_profile.minimum_absorbed_damage = 2
	item.durability_profile = local_profile
	var hit := _attack(target, seed, 1)
	item.durability_profile = old_profile
	assert(hit.armor_absorbed == 1 and not hit.has("armor_wear"))


func _test_mixed_block(seed: int, params: Vector2i) -> void:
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
	assert(fully_absorbed.shield_durability_after == shield_before and fully_absorbed.armor_wear.amount == params.y)
	target.prepare_block(2)
	var hit := _attack(target, seed, raw)
	assert(hit.armor_absorbed > 0 and hit.shield_blocked == 1 and hit.armor_wear.amount == params.y)
	assert(hit.shield_durability_after == shield_before - 1 and hit.shield_broken.is_empty())
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	assert(armor.durability == armor_before - 2 * params.y and shield.durability == shield_before - 1)


func _test_multihit(params: Vector2i) -> void:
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
	var item := ItemCatalog.get_item(body.item_id)
	var old_profile := item.durability_profile
	var local_profile := old_profile.duplicate() as ItemDurabilityProfile
	local_profile.wear_chance_percent = 100
	item.durability_profile = local_profile
	var outcome := AbilityExecutor.execute_definition(context, "enemy", "hero", ability)
	item.durability_profile = old_profile
	assert(outcome.success)
	var hits: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(hits.size() == 3)
	for hit in hits:
		assert(hit.armor_wear.instance_id == body.instance_id and hit.armor_wear.amount == params.y)
	target.commit_hero_result(session.hero)
	assert(body.durability == body_before - 3 * params.y and head.durability == head_before)
