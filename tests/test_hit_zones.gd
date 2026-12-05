extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := BattleMath.RULES.hit_zones
	assert(profile != null and profile.validation_error().is_empty())
	_test_slots(profile)
	_test_distribution(profile)
	_test_custom_profile(profile)
	_test_attack_events(profile)
	_test_multihit(profile)
	print("Hit zones: validation, weighted sampling, hit events and multihit OK")
	quit()


func _test_slots(profile: HitZoneProfile) -> void:
	var expected := {"torso": "body", "legs": "boots", "head": "head", "arms": "gloves", "waist": "belt"}
	assert(profile.zones.size() == expected.size())
	for zone_id in expected:
		var zone := profile.zone_for_id(zone_id)
		assert(zone != null and zone.equipment_slot_id == expected[zone_id] and zone.weight > 0)
	assert(profile.zone_for_id("unknown") == null)
	assert(profile.choose_zone(null) == null)


func _test_distribution(profile: HitZoneProfile) -> void:
	var rng := RandomNumberGenerator.new()
	var repeat := RandomNumberGenerator.new()
	rng.seed = 4281
	repeat.seed = rng.seed
	var counts: Dictionary = {}
	var total: int = 0
	for zone in profile.zones:
		counts[zone.zone_id] = 0
		total += zone.weight
	const SAMPLES: int = 100000
	for index in range(SAMPLES):
		var zone := profile.choose_zone(rng)
		assert(zone != null and zone == profile.choose_zone(repeat))
		counts[zone.zone_id] += 1
	assert(rng.state == repeat.state)
	for zone in profile.zones:
		var expected := float(zone.weight) / float(total)
		var observed := float(counts[zone.zone_id]) / SAMPLES
		assert(absf(observed - expected) < 0.01, "%s: %s vs %s" % [zone.zone_id, observed, expected])
	print("Hit zone distribution (%d rolls): %s" % [SAMPLES, counts])


func _test_custom_profile(profile: HitZoneProfile) -> void:
	var custom := HitZoneProfile.new()
	for zone in profile.zones:
		var copy := zone.duplicate() as HitZoneDefinition
		copy.weight = 1 if zone.zone_id == "legs" else 0
		custom.zones.append(copy)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4281
	assert(custom.validation_error().is_empty())
	for index in range(100):
		assert(custom.choose_zone(rng).zone_id == "legs")
	for zone in profile.zones:
		assert(zone.weight > 0)
	var saved_state := rng.state
	var legs := custom.zone_for_id("legs")
	legs.weight = 0
	assert(not custom.validation_error().is_empty() and custom.choose_zone(rng) == null)
	legs.weight = -1
	assert(not custom.validation_error().is_empty() and custom.choose_zone(rng) == null)
	legs.weight = 1
	legs.equipment_slot_id = "main_hand"
	assert(not custom.validation_error().is_empty() and custom.choose_zone(rng) == null)
	legs.equipment_slot_id = "boots"
	legs.zone_id = "torso"
	assert(not custom.validation_error().is_empty() and custom.choose_zone(rng) == null)
	legs.zone_id = " "
	assert(not custom.validation_error().is_empty() and custom.choose_zone(rng) == null)
	custom.zones.append(null)
	assert(not custom.validation_error().is_empty() and custom.choose_zone(rng) == null)
	assert(rng.state == saved_state)


func _test_attack_events(profile: HitZoneProfile) -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(dungeon, "petushan")
	assert(session._receive_item("armor_iron_cuirass", 1) == 1)
	assert(session._receive_item("helmet_iron_shishak", 1) == 1)
	var naked_hero := HeroState.new(HeroCatalog.get_hero("petushan"))
	var attacker := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	attacker.accuracy_bonus = 100
	var rng := RandomNumberGenerator.new()
	var probe := RandomNumberGenerator.new()
	var seen: Dictionary = {}
	for seed_value in range(100):
		probe.seed = seed_value
		var expected := profile.choose_zone(probe)
		var naked := BattleParticipant.from_hero(naked_hero)
		var equipped := BattleParticipant.from_hero(session.hero)
		rng.seed = seed_value
		var plain := AbilityExecutor.apply_damage(attacker, naked, 1, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
		assert(plain.physical_contact and plain.hit_zone_id == expected.zone_id)
		assert(rng.state == probe.state)
		rng.seed = seed_value
		var protected := AbilityExecutor.apply_damage(attacker, equipped, 1, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
		assert(protected.physical_contact and protected.hit_zone_id == expected.zone_id and protected.armor_absorbed == 1)
		assert(rng.state == probe.state)
		seen[protected.hit_zone_id] = true
	assert(seen.size() == profile.zones.size())
	var target := BattleParticipant.from_hero(naked_hero)
	rng.seed = 4281
	probe.seed = rng.seed
	var expected := profile.choose_zone(probe)
	var ranged := AbilityExecutor.apply_damage(attacker, target, 1, "ranged", rng, 0.0, 0, AbilityDefinition.DamageDelivery.RANGED, false)
	assert(ranged.hit_zone_id == expected.zone_id and rng.state == probe.state)
	var state := rng.state
	var magic := AbilityExecutor.apply_damage(attacker, target, 1, "magic", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MAGIC, false)
	assert(not magic.has("hit_zone_id") and rng.state == state)
	var zero := AbilityExecutor.apply_damage(attacker, target, 0, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(not zero.has("hit_zone_id") and rng.state == state)
	target.energy_barrier_hp = 10
	var barrier := AbilityExecutor.apply_damage(attacker, target, 1, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(not barrier.has("hit_zone_id") and rng.state == state)
	target.energy_barrier_hp = 0
	target.base_dodge_percent = 100
	attacker.accuracy_bonus = -100
	probe.state = rng.state
	probe.randf()
	var miss := AbilityExecutor.apply_damage(attacker, target, 1, "basic_strike", rng)
	assert(miss.dodged and not miss.has("hit_zone_id") and rng.state == probe.state)
	var without_rng := AbilityExecutor.apply_damage(attacker, target, 1, "basic_strike", null)
	assert(not without_rng.has("hit_zone_id"))


func _test_multihit(profile: HitZoneProfile) -> void:
	var actor := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"), "enemy")
	var target := BattleParticipant.from_hero(HeroState.new(HeroCatalog.get_hero("petushan")), "hero")
	actor.accuracy_bonus = 100
	target.base_dodge_percent = 0
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_hit_zone_multihit"
	ability.display_name = "Удар"
	var effect := AbilityEffectDefinition.new()
	effect.amount = 1
	effect.hit_count = 3
	ability.effects = [effect]
	actor.personal_ability_ids.append(ability.ability_id)
	var rng := RandomNumberGenerator.new()
	var probe := RandomNumberGenerator.new()
	rng.seed = 4281
	probe.seed = rng.seed
	var expected: Array[String] = []
	for index in range(effect.hit_count):
		expected.append(profile.choose_zone(probe).zone_id)
	var result := AbilityExecutor.execute_definition(BattleContext.new({"enemy": actor, "hero": target}, rng), "enemy", "hero", ability)
	assert(result.success)
	var attacks: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(attacks.size() == effect.hit_count)
	for index in range(attacks.size()):
		assert(attacks[index].hit_zone_id == expected[index])
	assert(rng.state == probe.state)
