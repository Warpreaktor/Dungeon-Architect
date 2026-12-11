extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	for hero_id in HeroCatalog.list_ids():
		var hero := HeroState.new(HeroCatalog.get_hero(hero_id))
		var saved: Array[String] = hero.get_saved_action_slots()
		var actor: BattleParticipant = BattleParticipant.from_hero(hero)
		actor.action_chain = saved
		assert(AbilityCatalog.round_hero_ability_ids(actor).size() == saved.size() - saved.count(""))
		assert(AbilityCatalog.equipped_weapon_ability_id(actor).is_empty())
		assert(not AbilityCatalog.known_ability_ids(actor).has(AbilityCatalog.UNARMED_ABILITY_ID))
		for item_id in ItemCatalog.equipment_ids():
			var item: ItemDefinition = ItemCatalog.get_item(item_id)
			if item.equipment_slot != ItemDefinition.EquipmentSlot.WEAPON:
				continue
			assert(not hero.equip_item(item))
			var strike_id := MonsterWeaponStrike.ability_id(item_id)
			assert(AbilityCatalog.get_ability(strike_id) != null)
			assert(not AbilityCatalog.knows_ability(actor, strike_id))
			assert(not AbilityCatalog.can_prepare(actor, strike_id))
			assert(not AbilityCatalog.round_hero_ability_ids(actor).has(strike_id))
			assert(not AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))}), "hero", "enemy", strike_id).success)
		assert(hero.get_saved_action_slots() == saved)
		assert(hero.equipped_weapon_id.is_empty())

	var skeleton := MonsterCatalog.get_monster("skeleton").duplicate(true) as MonsterDefinition
	skeleton.weapon_spawn_chance_percent = 100
	var armed := BattleState.begin(skeleton, null, 514)
	var enemy: BattleParticipant = armed.get_enemy()
	assert(not enemy.equipped_weapon_id.is_empty())
	var weapon_id := AbilityCatalog.equipped_weapon_ability_id(enemy)
	assert(not weapon_id.is_empty())
	assert(AbilityCatalog.known_ability_ids(enemy).has(weapon_id))
	assert(AbilityCatalog.get_ability(weapon_id) != null)
	assert(AbilityCatalog.can_prepare(enemy, weapon_id))
	quit()
