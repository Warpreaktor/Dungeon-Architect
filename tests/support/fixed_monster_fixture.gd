extends RefCounted


static func definition(id: String) -> MonsterDefinition:
	var result := MonsterCatalog.get_monster(id).duplicate() as MonsterDefinition
	result.variant_base_donor_ids = []
	result.variant_resolved = true
	result.guaranteed_card_ids = result.personal_ability_ids.duplicate()
	result.base_action_slots = maxi(result.base_action_slots, result.personal_ability_ids.size())
	result.random_card_count = 0
	return result
