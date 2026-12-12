extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var expected: Array[String] = []
	var expected_placeable: Array[String] = []
	var owners: Dictionary[String, MonsterDefinition] = {}
	for id in ResourceCatalog.list_ids(MonsterCatalog.DIRECTORY):
		var monster := MonsterCatalog.definition(id)
		if monster == null:
			continue
		expected.append(id)
		if monster.battle_bond != null and not owners.has(monster.battle_bond.companion_monster_id):
			owners[monster.battle_bond.companion_monster_id] = monster
	for id in expected:
		if not owners.has(id):
			expected_placeable.append(id)
	assert(MonsterCatalog.list_ids() == expected)
	assert(MonsterCatalog.list_placeable_ids() == expected_placeable)
	var ids := MonsterCatalog.list_ids()
	ids.clear()
	assert(MonsterCatalog.list_ids() == expected)
	var placeable := MonsterCatalog.list_placeable_ids()
	placeable.clear()
	assert(MonsterCatalog.list_placeable_ids() == expected_placeable)
	for id in expected:
		assert(MonsterCatalog.bond_owner(id) == owners.get(id))
		assert(MonsterCatalog.is_bond_companion(id) == owners.has(id))
	var boss := MonsterCatalog.definition("rabbit_symbiont")
	var companion := MonsterCatalog.definition("rabbit_cadaver")
	var skeleton := MonsterCatalog.definition("skeleton")
	assert(MonsterCatalog.get_monster("small_monster") == boss)
	assert(MonsterCatalog.get_monster("skeleton_guard") == skeleton)
	assert(MonsterCatalog.get_monster("missing_monster") == boss)
	assert(MonsterCatalog.bond_owner(companion.monster_id) == boss)
	var bond := boss.battle_bond
	var original_companion := bond.companion_monster_id
	bond.companion_monster_id = skeleton.monster_id
	assert(MonsterCatalog.bond_owner(skeleton.monster_id) == boss)
	assert(MonsterCatalog.bond_owner(original_companion) == null)
	assert(MonsterCatalog.list_placeable_ids().has(original_companion))
	assert(not MonsterCatalog.list_placeable_ids().has(skeleton.monster_id))
	boss.battle_bond = null
	assert(MonsterCatalog.bond_owner(skeleton.monster_id) == null)
	assert(MonsterCatalog.list_placeable_ids().has(skeleton.monster_id))
	boss.battle_bond = bond
	bond.companion_monster_id = original_companion
	assert(MonsterCatalog.list_placeable_ids() == expected_placeable)
	assert(MonsterCatalog.normalize_legacy_encounter([companion]) == [boss])
	assert(not MonsterCatalog.valid_encounter([companion]))
	assert(MonsterCatalog.valid_encounter([boss]))
	var original_id := boss.monster_id
	boss.monster_id = "temporary_test_id"
	assert(not MonsterCatalog.list_ids().has(original_id))
	assert(MonsterCatalog.bond_owner(original_companion) == null)
	boss.monster_id = original_id
	assert(MonsterCatalog.list_ids() == expected)
	assert(MonsterCatalog.list_placeable_ids() == expected_placeable)
	assert(MonsterCatalog.bond_owner(original_companion) == boss)
	print("Monster catalog: indexed lists, legacy IDs, encounter rules and invalidation OK")
	quit()
