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
	assert(lost_spirit.uses_tiered_loadout() and lost_spirit.action_slot_capacity() == 4)
	_test_legacy_map_and_resource_changes()
	print("Monster tiers: OK")
	quit()


func _test_legacy_map_and_resource_changes() -> void:
	var skeleton := MonsterCatalog.definition("skeleton")
	var spirit := MonsterCatalog.definition("lost_spirit")
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var legacy := dungeon.to_dict()
	var loaded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(legacy)))
	assert(loaded != null)
	var entity: Dictionary = loaded.entities_at(3, 2)[0]
	assert(DungeonMap.monster_party_ids(entity) == ["skeleton"])
	assert(not entity["properties"].has("tier"))
	assert(MonsterCatalog.map_representative(entity) == skeleton)
	assert(MonsterCatalog.map_representative({"properties": {"monster_id": "skeleton_guard"}}) == skeleton)
	assert(loaded.set_monster_party(str(entity["id"]), ["skeleton", "lost_spirit"]))
	var before := loaded.to_dict().duplicate(true)
	var loot := LootProfileCatalog.for_source(entity)
	var old_tier := skeleton.tier
	var old_rank := skeleton.rank
	var old_icon := MonsterTierIcon.compose(skeleton)
	assert(MonsterCatalog.map_representative(entity) == spirit)
	skeleton.tier = spirit.tier + 1
	assert(MonsterCatalog.map_representative(entity) == skeleton)
	assert(skeleton.rank == old_rank and skeleton.rank == MonsterDefinition.Rank.COMMON)
	assert(LootProfileCatalog.for_source(entity) == loot)
	assert(MonsterTierIcon.compose(skeleton) != old_icon)
	assert(loaded.to_dict() == before)
	assert(not entity["properties"].has("tier"))
	var reloaded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(before)))
	assert(MonsterCatalog.map_representative(reloaded.entities_at(3, 2)[0]) == skeleton)
	skeleton.tier = old_tier
	assert(MonsterCatalog.map_representative(entity) == spirit)
	assert(MonsterTierIcon.compose(skeleton) == old_icon)
