extends SceneTree


func _initialize() -> void:
	var definition: HeroDefinition = HeroCatalog.get_hero("petushan")
	var allowed: Array[String] = ["petushan_peck_while_hot", "petushan_not_in_brow_but_eye"]
	assert(definition.unlocked_personal_ability_count == allowed.size())
	assert(definition.personal_ability_ids.slice(0, allowed.size()) == allowed)
	for id in definition.personal_ability_ids:
		assert(definition.is_personal_ability_locked(id) == not allowed.has(id))

	var hero := HeroState.new(definition)
	assert(hero.equip_item(ItemCatalog.get_item("dagger")))
	assert(hero.get_saved_action_slots() == [allowed[0], allowed[1], ""])
	assert(not hero.save_action_slots([allowed[0], definition.personal_ability_ids[2], ""]))
	var actor := BattleParticipant.from_hero(hero)
	actor.action_chain = hero.get_saved_action_slots()
	for id in allowed:
		assert(AbilityCatalog.can_prepare(actor, id))
	for id in definition.personal_ability_ids.slice(allowed.size()):
		assert(not AbilityCatalog.can_prepare(actor, id))
		assert(AbilityCatalog.unavailable_reason(actor, id) == "Приём заблокирован")

	var enemy := BattleParticipant.from_monster(MonsterCatalog.get_monster("hunter"))
	var context := BattleContext.new({"hero": actor, "enemy": enemy})
	var unavailable: String = definition.personal_ability_ids[2]
	assert(not AbilityExecutor.execute(context, "hero", "enemy", unavailable).success)
	assert(AbilityCatalog.round_hero_ability_ids(actor).has(allowed[0]))
	assert(AbilityCatalog.round_hero_ability_ids(actor).has(allowed[1]))
	assert(not AbilityCatalog.round_hero_ability_ids(actor).has(unavailable))

	var peck := AbilityCatalog.get_ability(allowed[0])
	var eye := AbilityCatalog.get_ability(allowed[1])
	assert(peck.effects[0].target_health_below_percent == 50)
	assert(is_equal_approx(peck.effects[0].vs_low_health_multiplier, 1.25))
	assert(is_equal_approx(peck.effects[0].effective_damage_multiplier(), 1.0))
	assert(eye.effects[0].effective_damage_multiplier() == 0.4)
	assert(eye.effects[1].effective_status_modifier() == -20)
	assert(eye.effects[1].duration_ticks == 2)
	assert(DescriptionTemplate.unresolved_tokens(peck.get_description()).is_empty())
	assert(peck.get_description().contains("25%"))

	actor.strength = 14
	enemy.max_health = 100
	enemy.health = 50
	var baseline: int = AbilityExecutor.preview_damage(actor, peck, peck.effects[0], enemy)
	enemy.health = 49
	assert(AbilityExecutor.preview_damage(actor, peck, peck.effects[0], enemy) == floori(float(baseline) * 1.25))
	enemy.health = 51
	assert(AbilityExecutor.preview_damage(actor, peck, peck.effects[0], enemy) == baseline)
	enemy.max_health = 101
	enemy.health = 51
	assert(AbilityExecutor.preview_damage(actor, peck, peck.effects[0], enemy) == baseline)
	enemy.health = 50
	assert(AbilityExecutor.preview_damage(actor, peck, peck.effects[0], enemy) == floori(float(baseline) * 1.25))
	print("Greb starting abilities and wounded-target bonus: OK")
	quit()
