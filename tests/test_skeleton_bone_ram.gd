extends SceneTree

const ID := "skeleton_bone_ram"


func _initialize() -> void:
	call_deferred("_run")


func _seed_for_zone(zone_id: String) -> int:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1000):
		rng.seed = seed_value
		if BattleMath.RULES.hit_zones.choose_zone(rng).zone_id == zone_id:
			return seed_value
	assert(false)
	return -1


func _session() -> GameSession:
	var map := DungeonMap.create_blank(10, 10)
	map.map_id = "ram_armor"
	assert(map.place_entity("player_spawn", 2, 2))
	return GameSession.start_for_party(map, ["volcha"])


func _hit(actor: BattleParticipant, target: BattleParticipant, effect: AbilityEffectDefinition, seed_value: int, damage: int = 4, miss: bool = false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	actor.accuracy_bonus = -100 if miss else 100
	target.base_dodge_percent = 100 if miss else 0
	return AbilityExecutor.apply_damage(actor, target, damage, ID, rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, miss, effect)


func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())
	var effect := ability.effects[0]
	assert(effect.equipment_damage_only and effect.equipment_wear_multiplier == 1.5)
	assert(ability.get_description().contains("1,5"))
	assert(DescriptionTemplate.unresolved_tokens(ability.get_description()).is_empty())
	var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	assert(not ability.uses_weapon_damage(actor))
	var bare := BattleParticipant.from_hero(_session().hero)
	var hp := bare.health
	var empty_hit := _hit(actor, bare, effect, 0, 9999)
	assert(empty_hit.hp_damage == 0 and empty_hit.damage == 0 and bare.health == hp)
	assert(not empty_hit.has("armor_wear"))
	assert(MonsterAiPlanner.useful_target_ids(BattleContext.new({"enemy":actor, "hero":bare}), "enemy", ability).is_empty())
	var session := _session()
	for id in ["armor_iron_cuirass", "helmet_iron_shishak", "boots_bast_shoes", "gloves_cloth_wraps", "belt_rope", "ring_copper_wire", "sword"]:
		assert(session._receive_item(id, 1) == 1)
	assert(session._receive_item("armor_iron_cuirass", 1) == 1)
	var target := BattleParticipant.from_hero(session.hero)
	hp = target.health
	var before: Dictionary = {}
	for instance in session.hero.item_instances.values():
		before[instance.instance_id] = instance.to_dict()
	for zone in BattleMath.RULES.hit_zones.zones:
		var id := session.equipment_instance_id(zone.equipment_slot_id)
		var hit := _hit(actor, target, effect, _seed_for_zone(zone.zone_id), 100)
		var wear := ItemCatalog.get_item(session.item_instance(id).item_id).durability_profile.wear_damage
		assert(hit.hp_damage == 0 and target.health == hp and hit.damage == 0)
		assert(hit.armor_wear.instance_id == id and hit.armor_wear.amount == ceili(wear * effect.equipment_wear_multiplier))
		assert(hit.armor_damaged)
		before[id].durability -= int(hit.armor_wear.amount)
	assert(not _hit(actor, target, effect, 2, 4, true).has("armor_wear"))
	target.energy_barrier_hp = 100
	assert(not _hit(actor, target, effect, 2).has("armor_wear"))
	target.commit_hero_result(session.hero)
	target.commit_hero_result(session.hero)
	for id in before:
		assert(session.item_instance(id).to_dict() == before[id])
	assert(MonsterAiPlanner.useful_target_ids(BattleContext.new({"enemy":actor,"hero":target}), "enemy", ability) == ["hero"])
	var saved := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot())), {session.map_data.map_id: session.map_data})
	assert(saved != null)
	for id in before:
		assert(saved.item_instance(id).to_dict() == before[id])
	var shield_session := _session()
	assert(shield_session._receive_item("shield", 1) == 1)
	var shield_id := shield_session.equipment_instance_id("off_hand")
	var shield := shield_session.item_instance(shield_id)
	var shield_before := shield.durability
	var shielded := BattleParticipant.from_hero(shield_session.hero)
	hp = shielded.health
	shielded.prepare_block(2)
	var hit := _hit(actor, shielded, effect, 0)
	assert(hit.hp_damage == 0 and shielded.health == hp)
	assert(hit.shield_wear == mini(shield_before, 6))
	assert(hit.shield_durability_after == maxi(0, shield_before - 6))
	assert(shielded.block_armor == 0)
	shielded.commit_hero_result(shield_session.hero)
	assert(shield.durability == maxi(0, shield_before - 6))
	var after := _hit(actor, shielded, effect, 0, 9999)
	assert(after.hp_damage == 0 and after.shield_wear == 0 and shielded.health == hp)
	# Check the actual execution path, including the normal hit roll and zero energy cost.
	var battle := BattleState.begin(MonsterCatalog.get_monster("skeleton"), session.hero, 123)
	var result := battle.execute_ability(battle.enemy_id, battle.hero_id, ID)
	assert(result.success)
	var attacks: Array = result.events.filter(func(e: Dictionary) -> bool: return e.get("type") == "attack")
	assert(attacks.size() == 1 and attacks[0].hp_damage == 0)
	print("Bone ram: armor slots, shield x1.5, misses, barrier, zero HP damage, AI and persistence OK")
	quit()
