extends SceneTree


func _initialize() -> void:
	var expected := {
		ContentCatalog.HERO: HeroCatalog.list_ids(),
		ContentCatalog.MONSTER: MonsterCatalog.list_ids(),
		ContentCatalog.ITEM: ItemCatalog.all_ids(),
		ContentCatalog.ABILITY: AbilityCatalog.list_ids()
	}
	assert(ContentCatalog.categories().size() == 5)
	for category in expected:
		var ids: Array[String] = expected[category]
		assert(ContentCatalog.list_ids(category) == ids)
		assert(ContentCatalog.list_resources(category).size() == ids.size())
		for resource_id in ids:
			var resource := ContentCatalog.get_resource(category, resource_id)
			assert(resource != null)
			assert(resource.resource_path.begins_with("res://"))
			assert(resource.resource_path.get_file() == resource_id + ".tres")
			assert(ContentCatalog.get_resource(category, resource_id) == resource)
	assert(ContentCatalog.list_ids("unknown").is_empty())
	assert(ContentCatalog.get_resource("unknown", "volcha") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.HERO, "unknown") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.MONSTER, "unknown") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.ITEM, "key_yellow") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.ABILITY, "weapon_strike:dagger") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.HERO, "petushan") == HeroCatalog.get_hero("petushan"))
	assert(ContentCatalog.get_resource(ContentCatalog.MONSTER, "skeleton") == MonsterCatalog.definition("skeleton"))
	assert(ContentCatalog.get_resource(ContentCatalog.ITEM, "sword") == ItemCatalog.get_item("sword"))
	assert(ContentCatalog.get_resource(ContentCatalog.ABILITY, "petushan_peck_while_hot") == AbilityCatalog.get_ability("petushan_peck_while_hot"))
	_test_character_abilities()
	_test_embedded_effects()
	print("Content catalog: %d heroes, %d monsters, %d items, %d abilities, %d effects OK" % [
		ContentCatalog.list_ids(ContentCatalog.HERO).size(),
		ContentCatalog.list_ids(ContentCatalog.MONSTER).size(),
		ContentCatalog.list_ids(ContentCatalog.ITEM).size(),
		ContentCatalog.list_ids(ContentCatalog.ABILITY).size(),
		ContentCatalog.list_ids(ContentCatalog.EFFECT).size()])
	quit()


func _test_character_abilities() -> void:
	for category in [ContentCatalog.HERO, ContentCatalog.MONSTER]:
		for owner_id in ContentCatalog.list_ids(category):
			var owner := ContentCatalog.get_resource(category, owner_id)
			var original_ids: Array[String] = owner.personal_ability_ids.duplicate()
			var ids := ContentCatalog.ability_ids_for(category, owner_id)
			assert(ids == original_ids)
			var definitions := ContentCatalog.abilities_for(category, owner_id)
			assert(definitions.size() == ids.size())
			for index in ids.size():
				assert(definitions[index] == ContentCatalog.get_resource(ContentCatalog.ABILITY, ids[index]))
			ids.clear()
			assert(owner.personal_ability_ids == original_ids)
	assert(ContentCatalog.ability_ids_for(ContentCatalog.ITEM, "dagger").is_empty())
	assert(ContentCatalog.abilities_for(ContentCatalog.HERO, "unknown").is_empty())
	var greb := ContentCatalog.get_resource(ContentCatalog.HERO, "petushan") as HeroDefinition
	assert(greb != null)
	assert(ContentCatalog.ability_ids_for(ContentCatalog.HERO, "petushan").size() == greb.personal_ability_ids.size())
	assert(greb.is_personal_ability_locked(greb.personal_ability_ids[2]))


func _test_embedded_effects() -> void:
	var all_ids := ContentCatalog.list_ids(ContentCatalog.EFFECT)
	var expected_ids: Array[String] = []
	for ability_id in ContentCatalog.list_ids(ContentCatalog.ABILITY):
		var ability := ContentCatalog.get_resource(ContentCatalog.ABILITY, ability_id) as AbilityDefinition
		var effects := ContentCatalog.effects_for(ability_id)
		assert(effects.size() == ability.effects.size())
		for index in effects.size():
			assert(effects[index] == ability.effects[index])
			if effects[index] == null:
				continue
			var id := ContentCatalog.effect_id(ability_id, index)
			expected_ids.append(id)
			assert(ContentCatalog.get_resource(ContentCatalog.EFFECT, id) == ability.effects[index])
	assert(not expected_ids.is_empty())
	assert(all_ids == expected_ids)
	assert(ContentCatalog.list_resources(ContentCatalog.EFFECT).size() == all_ids.size())
	assert(ContentCatalog.get_resource(ContentCatalog.EFFECT, "petushan_peck_while_hot:999") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.EFFECT, "petushan_peck_while_hot:00") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.EFFECT, "petushan_peck_while_hot:-1") == null)
	assert(ContentCatalog.get_resource(ContentCatalog.EFFECT, "unknown:0") == null)
	assert(ContentCatalog.effects_for("unknown").is_empty())
