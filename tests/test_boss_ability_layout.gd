extends SceneTree


func _initialize() -> void:
	assert(AbilityCatalog.validate_catalog().is_empty())
	for monster_id in MonsterCatalog.list_ids():
		var monster: MonsterDefinition = MonsterCatalog.get_monster(monster_id)
		if monster.rank != MonsterDefinition.Rank.BOSS:
			continue
		for ability_id in monster.personal_ability_ids:
			if ability_id == AbilityCatalog.UNARMED_ABILITY_ID:
				continue
			var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
			assert(ability != null and ability.resource_path.begins_with("res://abilities/bosses/"))
	var boss: MonsterDefinition = MonsterCatalog.get_monster("rabbit_symbiont")
	var bond: BattleBondDefinition = boss.battle_bond
	for ability_id in [bond.command_ability_id, bond.heal_ability_id, bond.split_ability_id,
			bond.ranged_ability_id, bond.rejoin_ability_id, bond.protect_ability_id,
			bond.mounted_attack_ability_id, bond.solo_attack_ability_id]:
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		assert(ability != null and ability.resource_path.begins_with("res://abilities/bosses/rabbit_symbiont/"))
	var portrait: Texture2D = boss.portrait
	assert(portrait != null and portrait.get_size() == Vector2(1254.0, 1254.0))
	var separate: AtlasTexture = load("res://assets/monsters/rabbit_separated_portrait.tres") as AtlasTexture
	assert(separate != null and separate.atlas == portrait)
	assert(Rect2(Vector2.ZERO, portrait.get_size()).encloses(separate.region))
	print("Boss ability layout and combat portraits OK")
	quit()
