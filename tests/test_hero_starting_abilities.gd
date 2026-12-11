extends SceneTree


const STARTING_ABILITIES: Dictionary = {
	"petushan": ["petushan_peck_while_hot", "petushan_not_in_brow_but_eye"],
	"volcha": ["volcha_wolf_lunge", "volcha_strike_and_rebound"],
	"burolom": ["burolom_control_pass", "burolom_deep_drill"],
	"luma": ["luma_wandering_spark", "luma_star_spear"]
}


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	assert(HeroCatalog.list_ids().size() == STARTING_ABILITIES.size())
	for hero_id: String in HeroCatalog.list_ids():
		assert(STARTING_ABILITIES.has(hero_id))
		var definition: HeroDefinition = HeroCatalog.get_hero(hero_id)
		var expected: Array = STARTING_ABILITIES[hero_id]
		assert(definition.unlocked_personal_ability_count == expected.size())
		assert(definition.personal_ability_ids.slice(0, expected.size()) == expected)
		var hero := HeroState.new(definition)
		var saved: Array[String] = hero.get_saved_action_slots()
		assert(saved.slice(0, expected.size()) == expected)
		assert(saved.size() == hero.action_slot_capacity())
		for i in definition.personal_ability_ids.size():
			var ability_id: String = definition.personal_ability_ids[i]
			assert(definition.is_personal_ability_locked(ability_id) == (i >= expected.size()))
			assert(hero.can_select_action(ability_id) == (i < expected.size()))
			var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
			assert(ability != null and ability.validation_error().is_empty())
		if hero_id in ["petushan", "volcha"]:
			assert(not hero.equip_item(ItemCatalog.get_item("dagger")))
		var actor := BattleParticipant.from_hero(hero)
		actor.action_chain = saved.duplicate()
		for ability_id: String in expected:
			assert(AbilityCatalog.knows_ability(actor, ability_id))
			assert(AbilityCatalog.can_prepare(actor, ability_id))
			assert(not AbilityCatalog.is_personal_ability_locked(actor, ability_id))
			assert(AbilityCatalog.round_hero_ability_ids(actor).has(ability_id))
		for ability_id: String in definition.personal_ability_ids.slice(expected.size()):
			assert(AbilityCatalog.is_personal_ability_locked(actor, ability_id))
			assert(not AbilityCatalog.round_hero_ability_ids(actor).has(ability_id))
			assert(not AbilityCatalog.can_prepare(actor, ability_id))
		var state := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero)
		assert(state != null)
		var battle_actor: BattleParticipant = state.get_hero()
		for ability_id: String in expected:
			assert(AbilityCatalog.round_hero_ability_ids(battle_actor).has(ability_id))
	print("Hero starting abilities: all level-1 cards unlocked and prepared")
	quit()
