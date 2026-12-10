extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var weapon := ItemCatalog.get_item("sword")
	var normal := ItemDurabilityService.wear_parameters(weapon)
	var armored := ItemDurabilityService.wear_parameters(weapon, true)
	var seed := _seed_for_roll(1, mini(normal.x, armored.x))
	var plain := _attack(seed)
	assert(plain.wear.size() == 1 and plain.wear[0].amount == normal.y)
	assert(plain.wear[0].chance == normal.x and not plain.wear[0].armored_contact)
	var repeat := _attack(seed)
	assert(plain.events == repeat.events and plain.rng_state == repeat.rng_state)
	var three_seed := _seed_for_roll(1, mini(normal.x, armored.x), 3)
	var three := _attack(three_seed, 3)
	assert(three.hits.size() == 3 and three.wear.size() == 1 and three.wear[0].amount == normal.y)
	_assert_rng_draws(plain, seed)
	_assert_rng_draws(three, three_seed)
	var two_effects := _attack(seed, 1, "plain", true)
	assert(two_effects.hits.size() == 2 and two_effects.wear.size() == 1)
	var armor := _attack(three_seed, 3, "armor")
	assert(armor.hits[0].armor_absorbed > 0 and armor.wear[0].armored_contact)
	assert(armor.wear.size() == 1 and armor.wear[0].chance == armored.x and armor.wear[0].amount == armored.y)
	var shield := _attack(three_seed, 3, "shield")
	assert(shield.hits[0].shield_blocked > 0 and shield.hits[1].shield_blocked == 0)
	assert(shield.wear.size() == 1 and shield.wear[0].armored_contact and shield.wear[0].amount == armored.y)
	var naked_block := _attack(seed, 1, "unarmed_block")
	assert(naked_block.hits[0].block_absorbed > 0 and naked_block.wear.size() == 1 and not naked_block.wear[0].armored_contact)
	var bypass := _attack(seed, 1, "pierce")
	assert(bypass.hits[0].armor_absorbed == 0 and not bypass.wear[0].armored_contact)
	var magic := _attack(seed, 1, "magic")
	assert(magic.wear.is_empty() and not magic.hits[0].physical_contact)
	var ranged := _attack(seed, 1, "ranged")
	assert(ranged.wear.is_empty())
	var barrier := _attack(seed, 1, "barrier")
	assert(barrier.wear.is_empty() and not barrier.hits[0].physical_contact)
	var missed := _attack(seed, 3, "dodge")
	assert(missed.wear.is_empty() and missed.hits.all(func(hit: Dictionary) -> bool: return hit.dodged and not hit.physical_contact))
	var unarmed := _attack(seed, 1, "unarmed")
	assert(unarmed.wear.is_empty())
	var unarmed_with_weapon := _attack(seed, 1, "unarmed_action")
	assert(unarmed_with_weapon.wear.is_empty())
	assert(unarmed_with_weapon.hits[0].raw_damage == unarmed.hits[0].raw_damage)
	var immune := _attack(seed, 1, "no_wear")
	assert(immune.wear.is_empty())
	var no_loss := _attack(_seed_for_roll(normal.x + 1, 100))
	assert(no_loss.wear.size() == 1 and no_loss.wear[0].amount == 0)
	var broken := _attack(three_seed, 3, "last_point")
	assert(broken.wear[0].amount == 1 and broken.wear[0].durability_after == 0)
	assert(broken.hits.size() == 3 and broken.hits[0].raw_damage == broken.hits[2].raw_damage)
	assert(_attack(seed, 1, "broken").wear.is_empty())
	var higher_roll := _seed_for_roll(normal.x + 1, armored.x)
	assert(_attack(higher_roll).wear[0].amount == 0)
	assert(_attack(higher_roll, 1, "armor").wear[0].amount == armored.y)
	_test_accumulated_wear(seed, normal.y)
	_test_probability(normal, armored)
	_test_monster(seed)
	_test_legacy_monster_checkpoint()
	print("Weapon wear: OK")
	quit()


func _seed_for_roll(low: int, high: int, hit_count: int = 1) -> int:
	var rng := RandomNumberGenerator.new()
	for seed in range(10000):
		rng.seed = seed
		for index in range(hit_count):
			BattleMath.RULES.hit_zones.choose_zone(rng)
		var roll := rng.randi_range(1, 100)
		if roll >= low and roll <= high:
			return seed
	assert(false, "No matching seed")
	return -1


func _assert_rng_draws(result: Dictionary, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for hit in result.hits:
		assert(hit.hit_zone_id == BattleMath.RULES.hit_zones.choose_zone(rng).zone_id)
	assert(result.wear[0].roll == rng.randi_range(1, 100))
	assert(result.rng_state == rng.state)


func _session() -> GameSession:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(map)
	assert(session._receive_item("sword", 2) == 2)
	if session.hero.equipped_weapon_id != "sword":
		assert(session.equip_item("sword"))
	return session


func _attack(seed: int, hits: int = 1, mode: String = "plain", second_effect: bool = false) -> Dictionary:
	var session := _session()
	var source := session.hero
	var instance_id := session.equipment_instance_id("main_hand")
	var instance := session.item_instance(instance_id)
	var bag_id := session.inventory_instance_id(session.inventory_slot_ids().find("sword"))
	var other := session.item_instance(bag_id)
	var other_before := other.to_dict()
	if mode == "last_point" or mode == "broken":
		session.damage_item_durability(instance_id, instance.durability - (1 if mode == "last_point" else 0))
	if mode == "no_wear":
		assert(session._receive_item("burolom_drill", 1) == 1)
		assert(session.equip_item("burolom_drill"))
		instance_id = session.equipment_instance_id("main_hand")
		instance = session.item_instance(instance_id)
	var before := instance.to_dict()
	if mode == "unarmed":
		assert(session.unequip_equipment_slot("main_hand"))
	var actor := BattleParticipant.from_hero(source)
	actor.accuracy_bonus = 100 if mode != "dodge" else -100
	var target := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	if mode == "shield":
		var shield_hero := HeroState.new(HeroCatalog.get_hero("petushan"))
		var shield := ItemCatalog.get_item("shield")
		shield_hero.register_shield(shield)
		assert(shield_hero.equip_item(shield))
		target = BattleParticipant.from_hero(shield_hero, "enemy")
		target.team_id = "enemies"
		target.prepare_block(2)
	elif mode == "unarmed_block":
		target.prepare_block(3)
	target.defense = 4 if mode in ["armor", "pierce"] else 0
	target.agility = 0
	target.base_dodge_percent = 100 if mode == "dodge" else 0
	target.health = 1000
	target.max_health = 1000
	target._base_max_health = 1000
	if target._hero_snapshot != null:
		target._hero_snapshot.health = 1000
		target._hero_snapshot.max_health = 1000
	if mode == "barrier":
		target.energy_barrier_hp = 10000
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_weapon_wear"
	ability.display_name = "Удар"
	if mode == "magic":
		ability.damage_delivery = AbilityDefinition.DamageDelivery.MAGIC
	elif mode == "unarmed_action":
		ability.damage_source = AbilityDefinition.DamageSource.UNARMED
	elif mode == "ranged":
		ability.damage_delivery = AbilityDefinition.DamageDelivery.RANGED
	var effect := AbilityEffectDefinition.new()
	effect.amount = 10
	effect.hit_count = hits
	if mode == "pierce":
		effect.armor_pierce_fraction = 1.0
	ability.effects = [effect]
	if second_effect:
		ability.effects.append(effect.duplicate())
	actor.personal_ability_ids.append(ability.ability_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var context := BattleContext.new({"hero": actor, "enemy": target}, rng)
	var result := AbilityExecutor.execute_definition(context, "hero", "enemy", ability)
	assert(result.success, str(result))
	var wear: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "weapon_wear")
	var attacks: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(instance.to_dict() == before and other.to_dict() == other_before)
	var lost: int = 0 if wear.is_empty() else int(wear[0].amount)
	actor.commit_hero_result(source)
	assert(instance.durability == int(before.durability) - lost)
	actor.commit_hero_result(source)
	assert(instance.durability == int(before.durability) - lost and other.to_dict() == other_before)
	var snapshot := session.party_state_snapshot()
	var restored := GameSession.new()
	assert(restored.restore_party_state(snapshot))
	assert(restored.item_instance(instance_id).to_dict() == instance.to_dict())
	return {"events": result.events, "hits": attacks, "wear": wear, "rng_state": rng.state}


func _test_probability(normal: Vector2i, armored: Vector2i) -> void:
	var session := _session()
	var actor := BattleParticipant.from_hero(session.hero)
	var id := session.equipment_instance_id("main_hand")
	var instance := session.item_instance(id)
	var initial := instance.durability
	var rng := RandomNumberGenerator.new()
	var normal_losses := 0
	var armored_losses := 0
	for seed in range(500):
		for protected in [false, true]:
			rng.seed = seed
			var event := actor._equipment.wear_weapon("sword", ItemDefinition.WeaponKind.MELEE, protected, rng)
			var parameters := armored if protected else normal
			assert(event.chance == parameters.x and event.amount == (parameters.y if event.roll <= parameters.x else 0))
			if protected:
				armored_losses += int(event.amount)
			else:
				normal_losses += int(event.amount)
			actor = BattleParticipant.from_hero(session.hero)
	assert(instance.durability == initial and armored_losses > normal_losses)


func _test_monster(seed: int) -> void:
	var monster := MonsterCatalog.get_monster("skeleton").duplicate() as MonsterDefinition
	monster.weapon_spawn_chance_percent = 100
	var state := BattleState.begin(monster, HeroState.new(), 77)
	var actor := state.get_enemy()
	var target := state.get_hero()
	actor.accuracy_bonus = 100
	target.defense = 0
	var id := actor.equipped_weapon_id
	assert(not id.is_empty())
	var weapon := ItemCatalog.get_item(id)
	var damage := actor.weapon_damage(weapon.weapon_kind)
	assert(damage > 0)
	for index in range(weapon.base_durability() + 1):
		state.rng.seed = seed
		target.health = target.max_health
		target._hero_snapshot.health = target.max_health
		var outcome := AbilityExecutor.execute(state.create_context(), actor.participant_id, target.participant_id, MonsterWeaponStrike.ability_id(id))
		assert(outcome.success)
		assert(outcome.events.any(func(event: Dictionary) -> bool: return event.type == "attack" and event.physical_contact))
		assert(not outcome.events.any(func(event: Dictionary) -> bool: return event.type == "weapon_wear"))
		assert(actor.has_serviceable_weapon() and actor.weapon_damage(weapon.weapon_kind) == damage)


func _test_legacy_monster_checkpoint() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	dungeon.map_id = "monster_weapon_checkpoint"
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var session := GameSession.start_for(dungeon, "volcha")
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_encounter())
	var combat := session.active_combat
	var actor := combat.battle_state.get_enemy()
	actor.equipped_weapon_id = "sword"
	var weapon := ItemCatalog.get_item(actor.equipped_weapon_id)
	var instance := ItemInstance.create("battle:enemy:main_hand", weapon, 0)
	var checkpoint: Dictionary = JSON.to_native(BattleCheckpoint.encode(combat), false)
	checkpoint.actors.enemy.monster_items = [instance.to_dict()]
	checkpoint.actors.enemy.wear = {instance.instance_id: weapon.base_durability()}
	var restored := BattleCheckpoint.restore(JSON.from_native(checkpoint), session)
	assert(restored != null)
	var enemy := restored.battle_state.get_enemy()
	assert(enemy.equipped_weapon_id == weapon.item_id and enemy.has_serviceable_weapon())
	assert(enemy.weapon_damage(weapon.weapon_kind) == weapon.weapon_damage)
	assert(enemy._equipment.durability_instances().is_empty())
	assert(enemy._equipment._pending_durability_wear.is_empty())
	var saved: Dictionary = JSON.to_native(BattleCheckpoint.encode(restored), false)
	assert(saved.actors.enemy.monster_items.is_empty() and saved.actors.enemy.wear.is_empty())
	assert(BattleCheckpoint.restore(JSON.from_native(saved), session) != null)


func _test_accumulated_wear(seed: int, damage: int) -> void:
	var session := _session()
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), session.hero, null, 42)
	var state := combat.battle_state
	var actor := state.get_hero()
	var enemy := state.get_enemy()
	actor.accuracy_bonus = 100
	enemy.defense = 0
	enemy.agility = 0
	enemy.base_dodge_percent = 0
	enemy._base_max_health = 1000
	enemy.max_health = 1000
	enemy.health = 1000
	var instance := session.item_instance(session.equipment_instance_id("main_hand"))
	var before := instance.durability
	for index in range(3):
		state.rng.seed = seed
		var result := state.execute_ability("hero", "enemy", MonsterWeaponStrike.ability_id("sword"))
		assert(result.success)
		var wear: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "weapon_wear")
		assert(wear.size() == 1 and wear[0].amount == damage and wear[0].durability_after == before - damage * (index + 1))
		assert(instance.durability == before - (0 if index < 2 else 2 * damage))
		if index == 1:
			combat.sync_hero_results()
			combat.sync_hero_results()
			assert(instance.durability == before - 2 * damage)
	combat.sync_hero_results()
	assert(instance.durability == before - 3 * damage)
