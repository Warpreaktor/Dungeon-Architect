extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	for hero_id in HeroCatalog.list_ids():
		var hero := HeroState.new(HeroCatalog.get_hero(hero_id))
		var actor := BattleParticipant.from_hero(hero)
		assert(not AbilityCatalog.known_ability_ids(actor).has("guard"))
		assert(not AbilityCatalog.round_hero_ability_ids(actor).has("guard"))
		assert(not AbilityCatalog.can_prepare(actor, "guard"))
		assert(not hero.can_select_action("guard"))
		assert(not hero.equip_item(ItemCatalog.get_item("shield")))
		assert(not hero.equip_item(ItemCatalog.get_item("spiked_shield")))
		assert(not actor.has_serviceable_shield())
		assert(actor.block_armor == 0)
		var battle := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 1024)
		assert(not battle.perform_guard().success)

	var definition := HeroCatalog.get_hero("burolom").duplicate() as HeroDefinition
	definition.unlocked_personal_ability_count = definition.personal_ability_ids.size()
	var burolom := HeroState.new(definition)
	assert(burolom.save_action_slots(["burolom_brace", "burolom_control_pass"]))
	var state := BattleState.begin(MonsterCatalog.get_monster("skeleton"), burolom, 1024)
	assert(state.start_round_combat().success)
	var fighter := state.get_hero()
	var brace := AbilityCatalog.get_ability("burolom_brace")
	assert(brace != null and brace.effects[0].kind == AbilityEffectDefinition.Kind.BLOCK)
	assert(brace.effects[0].amount == 4)
	assert(brace.effects[0].block_attack_bonus_percent == BattleMath.RULES.block_attack_bonus_percent)
	assert(AbilityCatalog.round_hero_ability_ids(fighter).has("burolom_brace"))
	assert(state.execute_ability("hero", "hero", "burolom_brace").success)
	assert(fighter.block_armor == fighter.preview_block_armor(brace.effects[0].amount))
	assert(fighter.block_attack_bonus_percent == brace.effects[0].block_attack_bonus_percent)

	var ordinary := BattleParticipant.from_hero(HeroState.new(HeroCatalog.get_hero("volcha")))
	ordinary.prepare_block(3, 0)
	assert(ordinary.block_armor == 3)
	assert(ordinary.block_attack_bonus_percent == 0)
	var temporary := AbilityEffectDefinition.new()
	temporary.kind = AbilityEffectDefinition.Kind.BLOCK
	temporary.amount = 5
	temporary.block_attack_bonus_percent = 7
	temporary.block_duration_turns = 1
	ordinary.prepare_block(temporary.amount, temporary.block_attack_bonus_percent, temporary.block_duration_turns)
	assert(ordinary.block_armor == 5)
	assert(ordinary.block_attack_bonus_percent == 7)
	assert(not ordinary.advance_block_duration())
	assert(ordinary.block_armor == 5)
	assert(ordinary.advance_block_duration())
	assert(ordinary.block_armor == 0)
	assert(ordinary.block_attack_bonus_percent == 7)

	var monster := BattleParticipant.from_monster(MonsterCatalog.get_monster("lobar"))
	monster.prepare_block(3)
	assert(monster.block_armor == 3)
	assert(monster.block_attack_bonus_percent == BattleMath.RULES.block_attack_bonus_percent)
	assert(AbilityCatalog.get_ability("lobar_brace").effects[0].block_attack_bonus_percent == -1)
	assert(AbilityCatalog.get_ability("guard") != null)

	var luma := HeroState.new(HeroCatalog.get_hero("luma"))
	var barrier := AbilityCatalog.get_ability("luma_light_cocoon")
	assert(barrier != null and barrier.effects[0].kind == AbilityEffectDefinition.Kind.BARRIER)
	assert(not AbilityCatalog.round_hero_ability_ids(BattleParticipant.from_hero(luma)).has(barrier.ability_id))
	assert(not AbilityCatalog.can_prepare(BattleParticipant.from_hero(luma), barrier.ability_id))
	assert(luma.personal_armament != null)
	assert(luma.personal_armament.definition != null)
	print("DA-4.27.11: no universal hero block, explicit personal guard parameters, legacy monster defense OK")
	quit()
