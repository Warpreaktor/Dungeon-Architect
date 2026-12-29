class_name MonsterCardDraw
extends RefCounted


static func draw(definition: MonsterDefinition, participant: BattleParticipant, rng: RandomNumberGenerator) -> Array[String]:
	var result: Array[String] = []
	if definition == null or participant == null or rng == null:
		return result
	if definition.uses_tiered_loadout():
		return _draw_tiered(definition, rng)
	for id in definition.base_ability_ids():
		var ability := AbilityCatalog.get_ability(id)
		if definition.personal_ability_ids.has(id) and ability != null and ability.validation_error().is_empty() and not result.has(id):
			result.append(id)
	var candidates: Array[String] = []
	for id in definition.random_ability_ids():
		var ability := AbilityCatalog.get_ability(id)
		if ability != null and ability.validation_error().is_empty() and not ability.passive and ability.unavailable_reason(participant, true).is_empty():
			candidates.append(id)
	_shuffle(candidates, rng)
	var count := clampi(definition.random_card_count, 0, candidates.size())
	result.append_array(candidates.slice(0, count))
	return result


static func _draw_tiered(definition: MonsterDefinition, rng: RandomNumberGenerator) -> Array[String]:
	var result: Array[String] = []
	var base := definition.base_ability_ids()
	if base.is_empty() or not definition.personal_ability_ids.has(base[0]) or not _is_active_card(base[0]):
		return result
	result.append(base[0])
	var candidates := _tiered_candidates(definition, result)
	_shuffle(candidates, rng)
	result.append_array(candidates.slice(0, definition.action_slot_capacity() - result.size()))
	return result


static func _tiered_candidates(definition: MonsterDefinition, excluded: Array[String]) -> Array[String]:
	var candidates: Array[String] = []
	for id in definition.personal_ability_ids:
		if not excluded.has(id) and not candidates.has(id) and _is_active_card(id):
			candidates.append(id)
	return candidates


static func _is_active_card(id: String) -> bool:
	var ability := AbilityCatalog.get_ability(id)
	return ability != null and not ability.passive and ability.validation_error().is_empty()


static func _shuffle(cards: Array[String], rng: RandomNumberGenerator) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var replacement := cards[i]
		cards[i] = cards[j]
		cards[j] = replacement


static func migrate_tiered(definition: MonsterDefinition, saved: Array[String], rng: RandomNumberGenerator) -> Array[String]:
	var result: Array[String] = []
	var base := definition.base_ability_ids()
	if base.is_empty() or not definition.personal_ability_ids.has(base[0]) or not _is_active_card(base[0]):
		return result
	result.append(base[0])
	var candidates := _tiered_candidates(definition, result)
	for id in saved:
		if result.size() >= definition.action_slot_capacity():
			break
		if candidates.has(id):
			result.append(id)
			candidates.erase(id)
	_shuffle(candidates, rng)
	result.append_array(candidates.slice(0, definition.action_slot_capacity() - result.size()))
	return result
