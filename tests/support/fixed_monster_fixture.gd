extends RefCounted


static func definition(id: String) -> MonsterDefinition:
	var result := MonsterCatalog.get_monster(id).duplicate() as MonsterDefinition
	result.variant_base_donor_ids = []
	result.guaranteed_card_ids = result.personal_ability_ids.duplicate()
	result.random_card_count = 0
	return result
