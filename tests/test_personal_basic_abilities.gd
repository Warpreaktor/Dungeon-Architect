extends SceneTree

const STARTER_ABILITIES := {
	"volcha": "volcha_wolf_lunge",
	"burolom": "burolom_control_pass",
	"petushan": "petushan_peck_while_hot",
	"luma": "luma_wandering_spark"
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for hero_id in STARTER_ABILITIES:
		var definition: HeroDefinition = HeroCatalog.get_hero(hero_id)
		var basic_id: String = STARTER_ABILITIES[hero_id]
		var basic: AbilityDefinition = AbilityCatalog.get_ability(basic_id)
		assert(basic != null and not basic.passive)
		assert(basic.resource_cost("energy") == 0)
		var hero := HeroState.new(definition)
		var saved := hero.get_saved_action_slots()
		assert(saved.has(basic_id))
		assert(saved.find(basic_id) == 0)
		hero.energy = 0
		var state := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 42428)
		var actor := state.get_hero()
		assert(actor.current_energy() == 0)
		assert(AbilityCatalog.can_prepare(actor, basic_id))
		assert(AbilityCatalog.round_hero_ability_ids(actor).has(basic_id))
		assert(AbilityCatalog.round_hero_unavailable_reason(actor, basic_id).is_empty())
		assert(not AbilityCatalog.known_ability_ids(actor).has("basic_strike"))
		assert(not AbilityExecutor.execute(state.create_context(), "hero", "enemy", "basic_strike").success)
		assert(not AbilityCatalog.round_hero_ability_ids(actor).has("basic_strike"))
		assert(AbilityCatalog.equipped_weapon_ability_id(actor).is_empty())
		assert(AbilityCatalog.round_hero_ability_ids(actor).all(func(id: String) -> bool:
			return not MonsterWeaponStrike.is_weapon_strike(id)))
		var target := state.get_enemy()
		target.max_health = 10000
		target._base_max_health = 10000
		target.health = 10000
		var result := AbilityExecutor.execute(state.create_context(), "hero", "enemy", basic_id)
		assert(result.success, str([hero_id, result]))
		assert(actor.current_energy() == 0)
		assert(not result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "resource_spent"))
		assert(state.default_chain("hero").has(basic_id))

		var empty: Array[String] = []
		empty.resize(hero.action_slot_capacity())
		empty.fill("")
		assert(hero.save_action_slots(empty))
		assert(hero.get_saved_action_slots() == empty)
		var empty_state := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 42428)
		var empty_actor := empty_state.get_hero()
		assert(AbilityCatalog.knows_ability(empty_actor, basic_id))
		assert(AbilityCatalog.can_prepare(empty_actor, basic_id))
		assert(AbilityCatalog.round_hero_ability_ids(empty_actor).is_empty())
		assert(not AbilityCatalog.round_hero_unavailable_reason(empty_actor, basic_id).is_empty())
		assert(empty_state.default_chain("hero").is_empty())
		assert(empty_state.perform_basic_attack() == 0)
		assert(empty_state.get_enemy().health == empty_state.get_enemy().max_health)
		assert(not AbilityCatalog.round_hero_ability_ids(empty_actor).has("basic_strike"))
		var restored: HeroState = HeroState.from_snapshot(hero.to_snapshot())
		assert(restored != null and restored.get_saved_action_slots() == empty)

		empty[0] = basic_id
		assert(hero.save_action_slots(empty))
		var prepared := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 42428)
		assert(prepared.default_chain("hero") == [basic_id])
		assert(prepared.get_hero().current_energy() == 0)

	var monster := BattleState.begin(MonsterCatalog.get_monster("hunter"), null, 344)
	var enemy: BattleParticipant = monster.get_enemy()
	assert(AbilityCatalog.known_ability_ids(enemy).has("basic_strike"))
	assert(AbilityCatalog.get_ability("basic_strike") != null)
	var other := AbilityCatalog.get_ability("volcha_strike_and_rebound")
	assert(other != null and other.resource_cost("energy") > 0)
	assert(AbilityCatalog.get_ability("luma_star_spear").resource_cost("energy") > 0)
	print("DA-4.27.8: personal zero-cost starters, removable slots, no hero fallback, monster attacks OK")
	quit()
