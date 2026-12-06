extends RefCounted


static func definition(id: String) -> MonsterDefinition:
	var result := MonsterCatalog.get_monster(id).duplicate() as MonsterDefinition
	result.variant_base_donor_ids = []
	return result
