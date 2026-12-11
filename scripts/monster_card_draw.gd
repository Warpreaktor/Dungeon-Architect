class_name MonsterCardDraw
extends RefCounted


static func draw(definition: MonsterDefinition, participant: BattleParticipant, rng: RandomNumberGenerator) -> Array[String]:
	var result: Array[String] = []
	if definition == null or participant == null or rng == null:
		return result
	var found_weapon := MonsterWeaponStrike.draw_weapon(definition, rng)
	participant.equipped_weapon_id = found_weapon
	var weapon: ItemDefinition = ItemCatalog.get_item(found_weapon)
	if weapon != null and weapon.two_handed:
		participant.equipped_shield_id = ""
	for id in definition.base_ability_ids():
		var ability := AbilityCatalog.get_ability(id)
		if ability != null and ability.validation_error().is_empty() and not result.has(id):
			result.append(id)
	var candidates: Array[String] = []
	for id in definition.random_ability_ids():
		var ability := AbilityCatalog.get_ability(id)
		if ability != null and ability.validation_error().is_empty() and not ability.passive and ability.unavailable_reason(participant, true).is_empty():
			candidates.append(id)
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var replacement := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = replacement
	var count := clampi(definition.random_card_count, 0, candidates.size())
	result.append_array(candidates.slice(0, count))
	if result.is_empty() and definition.personal_ability_ids.is_empty():
		result.append(AbilityCatalog.UNARMED_ABILITY_ID)
	return MonsterWeaponStrike.replace_default_card(definition, participant, result)
