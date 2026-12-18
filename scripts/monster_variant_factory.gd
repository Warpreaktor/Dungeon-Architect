class_name MonsterVariantFactory
extends RefCounted


static func _base_donors(source: MonsterDefinition) -> Array[MonsterDefinition]:
	var result: Array[MonsterDefinition] = []
	for id in source.variant_base_donor_ids:
		var donor := MonsterCatalog.definition(id)
		if donor != null and donor.variant_base_donor_ids.is_empty() and AbilityCatalog.get_ability(MonsterAiPlanner._basic_ability_id(donor)) != null:
			result.append(donor)
	return result


static func _owners() -> Dictionary:
	var result := {}
	for id in HeroCatalog.list_ids():
		var hero := HeroCatalog.get_hero(id)
		if hero == null or hero.hero_id != id:
			continue
		for ability_id in hero.personal_ability_ids:
			if not result.has(ability_id):
				result[ability_id] = hero
	for id in MonsterCatalog.list_ids():
		var monster := MonsterCatalog.definition(id)
		for ability_id in monster.personal_ability_ids:
			if not result.has(ability_id):
				result[ability_id] = monster
	return result


static func _secondary_owner(donor: MonsterDefinition, ability_id: String, owners: Dictionary) -> Resource:
	return donor if ability_id in donor.personal_ability_ids else owners.get(ability_id, donor)


static func _scaled_stat(donor: MonsterDefinition, other: Resource, field: String, multiplier: float) -> int:
	return maxi(1 if field == "max_health" else 0, roundi((float(donor.get(field)) + float(other.get(field))) * 0.5 * multiplier))


static func _candidates(source: MonsterDefinition) -> Array[String]:
	var probe := BattleParticipant.from_monster(source)
	var excluded := {}
	for id in MonsterCatalog.list_ids():
		var bond := MonsterCatalog.definition(id).battle_bond
		if bond != null:
			for ability_id in [bond.command_ability_id, bond.heal_ability_id, bond.split_ability_id, bond.rejoin_ability_id, bond.protect_ability_id, bond.mounted_attack_ability_id, bond.solo_attack_ability_id]:
				excluded[ability_id] = true
	var result: Array[String] = []
	for id in AbilityCatalog.list_ids():
		if excluded.has(id):
			continue
		var ability := AbilityCatalog.get_ability(id)
		if ability != null and not ability.passive and ability.validation_error().is_empty() and ability.unavailable_reason(probe).is_empty():
			result.append(id)
	return result


static func _variant_basic_id(source: MonsterDefinition, donor: MonsterDefinition) -> String:
	var base_id := MonsterAiPlanner._basic_ability_id(donor)
	var ability := AbilityCatalog.get_ability(base_id)
	if ability != null and ability.requirements_met(BattleParticipant.from_monster(source)):
		return base_id
	return MonsterAiPlanner._basic_ability_id(source)


static func _variant(source: MonsterDefinition, donor: MonsterDefinition, extra: String, owners: Dictionary) -> MonsterDefinition:
	var result := source.duplicate() as MonsterDefinition
	result.variant_resolved = true
	var other := _secondary_owner(donor, extra, owners)
	result.max_health = _scaled_stat(donor, other, "max_health", source.variant_health_multiplier)
	result.strength = _scaled_stat(donor, other, "strength", source.variant_attack_multiplier)
	result.agility = _scaled_stat(donor, other, "agility", source.variant_attack_multiplier)
	var cards: Array[String] = [_variant_basic_id(source, donor), extra]
	result.personal_ability_ids = cards
	result.guaranteed_card_ids = [cards[0]]
	result.random_card_count = 1
	result.ai_policy = MonsterAiPolicy.new()
	result.basic_ability_id = result.personal_ability_ids[0]
	return result


static func roll(source: MonsterDefinition, rng: RandomNumberGenerator) -> MonsterDefinition:
	if source == null or source.variant_base_donor_ids.is_empty() or source.variant_resolved:
		return source
	var donors := _base_donors(source)
	var candidates := _candidates(source)
	if donors.is_empty() or candidates.size() < 2:
		return source
	var donor := donors[rng.randi_range(0, donors.size() - 1)]
	candidates.erase(_variant_basic_id(source, donor))
	return _variant(source, donor, candidates[rng.randi_range(0, candidates.size() - 1)], _owners())


static func for_entity(source: MonsterDefinition, run_seed: int, map_id: String, entity_id: String, index: int) -> MonsterDefinition:
	if source == null or source.variant_base_donor_ids.is_empty():
		return source
	var rng := RandomNumberGenerator.new()
	rng.seed = GameSession._floor_generation_seed(run_seed, map_id, "monster_variant:%s:%d" % [entity_id, index])
	return roll(source, rng)


static func bounds(source: MonsterDefinition) -> Dictionary:
	var result := {"min_health": source.max_health, "max_health": source.max_health, "min_strength": source.strength, "max_strength": source.strength, "min_agility": source.agility, "max_agility": source.agility, "abilities": source.personal_ability_ids.duplicate()}
	if source.variant_base_donor_ids.is_empty() or source.variant_resolved:
		return result
	var donors := _base_donors(source)
	var candidates := _candidates(source)
	var owners := _owners()
	var abilities: Array[String] = []
	var first := true
	for donor in donors:
		var base := _variant_basic_id(source, donor)
		for extra in candidates:
			if extra == base:
				continue
			var other := _secondary_owner(donor, extra, owners)
			var stats := {"health": _scaled_stat(donor, other, "max_health", source.variant_health_multiplier), "strength": _scaled_stat(donor, other, "strength", source.variant_attack_multiplier), "agility": _scaled_stat(donor, other, "agility", source.variant_attack_multiplier)}
			for field in stats:
				result["min_" + field] = stats[field] if first else mini(int(result["min_" + field]), stats[field])
				result["max_" + field] = stats[field] if first else maxi(int(result["max_" + field]), stats[field])
			first = false
			if not abilities.has(base):
				abilities.append(base)
			if not abilities.has(extra):
				abilities.append(extra)
	if not first:
		result.abilities = abilities
	return result


static func forecast(source: MonsterDefinition) -> MonsterDefinition:
	if source.variant_base_donor_ids.is_empty() or source.variant_resolved:
		return source
	var limits := bounds(source)
	var result := source.duplicate() as MonsterDefinition
	result.variant_resolved = true
	result.max_health = limits.max_health
	result.strength = limits.max_strength
	result.agility = limits.max_agility
	var cards: Array[String] = []
	cards.assign(limits.abilities)
	result.personal_ability_ids = cards
	return result
