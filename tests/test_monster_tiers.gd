extends SceneTree


func _initialize() -> void:
	for monster_id in MonsterCatalog.list_ids():
		var definition: MonsterDefinition = MonsterCatalog.get_monster(monster_id)
		assert(definition != null)
		assert(definition.tier >= 1)
	assert(MonsterCatalog.get_monster("skeleton").tier == 1)
	assert(MonsterCatalog.get_monster("fallen_hero").tier == 2)
	var lost_spirit: MonsterDefinition = MonsterCatalog.get_monster("lost_spirit")
	assert(lost_spirit.tier == 3)
	assert(lost_spirit.rank == MonsterDefinition.Rank.ELITE)
	print("Monster tiers: OK")
	quit()
