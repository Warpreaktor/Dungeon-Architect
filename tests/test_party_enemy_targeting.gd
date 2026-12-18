extends SceneTree


func _fighter(id: String, team: String, agility: int, cards: Array[String]) -> BattleParticipant:
	var fighter := BattleParticipant.new()
	fighter.participant_id = id
	fighter.team_id = team
	fighter.max_health = 1000
	fighter.health = 1000
	fighter.agility = agility
	fighter.strength = 1
	fighter.energy_enabled = team == "heroes"
	fighter.max_energy = 100 if fighter.energy_enabled else 0
	fighter.resource_amounts["energy"] = fighter.max_energy
	fighter.personal_ability_ids = ["basic_strike", "guard"]
	fighter.action_chain = cards.duplicate()
	return fighter


func _battle(seed: int) -> BattleState:
	var state := BattleState.new()
	state.rng.seed = seed
	state.party_hero_ids = ["hero", "hero_2"]
	state.participants["hero"] = _fighter("hero", "heroes", 6, ["guard"])
	state.participants["hero_2"] = _fighter("hero_2", "heroes", 5, ["guard"])
	state.participants["enemy"] = _fighter("enemy", "enemies", 4, ["basic_strike"])
	state.participants["enemy_support"] = _fighter("enemy_support", "enemies", 3, ["basic_strike"])
	return state


func _take_turn(state: BattleState) -> Dictionary:
	var actor_id: String = state.prepare_next_round()
	return state.run_round_turn(actor_id if actor_id in state.hero_ids() else "", "guard" if actor_id in state.hero_ids() else "")


func _target_trace(state: BattleState, turns: int) -> Array[String]:
	var targets: Array[String] = []
	for index in range(turns):
		var turn: Dictionary = _take_turn(state)
		assert(bool(turn.get("success", false)))
		for event in turn["events"]:
			if str(event.get("type", "")) == "enemy_target_selected" and event.get("ability_id") == "basic_strike":
				var target_id: String = str(event["target_id"])
				assert(target_id in state.living_hero_ids())
				targets.append(target_id)
	return targets


func _initialize() -> void:
	var first: BattleState = _battle(4276)
	var second: BattleState = _battle(4276)
	assert(bool(first.start_round_combat().get("success", false)))
	assert(bool(second.start_round_combat().get("success", false)))
	var targets: Array[String] = _target_trace(first, 36)
	assert(targets == _target_trace(second, 36))
	assert(targets.has("hero") and targets.has("hero_2"))

	var remaining: BattleState = _battle(4276)
	assert(bool(remaining.start_round_combat().get("success", false)))
	remaining.get_participant("hero").health = 0
	remaining.update_outcome()
	assert(not remaining.is_defeat)
	var remaining_targets := _target_trace(remaining, 12)
	assert(not remaining_targets.is_empty())
	assert(remaining_targets.all(func(id: String) -> bool: return id == "hero_2"))
	assert(remaining.get_participant("hero").health == 0)

	var unavailable: BattleState = _battle(4276)
	assert(bool(unavailable.start_round_combat().get("success", false)))
	_take_turn(unavailable)
	_take_turn(unavailable)
	unavailable.get_participant("enemy").action_chain = ["missing_ability"]
	var failed_turn: Dictionary = _take_turn(unavailable)
	assert(failed_turn["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "attack" and e.get("ability_id") == "basic_strike"))
	assert(not failed_turn["events"].any(func(e: Dictionary) -> bool: return e.get("ability_id") == "missing_ability"))

	var untargetable: BattleState = _battle(4276)
	assert(bool(untargetable.start_round_combat().get("success", false)))
	_take_turn(untargetable)
	_take_turn(untargetable)
	untargetable.get_participant("hero").is_targetable = false
	untargetable.get_participant("hero_2").is_targetable = false
	var without_targets: Dictionary = _take_turn(untargetable)
	assert(not without_targets["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "attack"))
	assert(without_targets["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "block" and e.get("target_id") == "enemy"))

	var guarded: BattleState = _battle(4276)
	guarded.get_participant("enemy").action_chain = ["guard"]
	assert(bool(guarded.start_round_combat().get("success", false)))
	_take_turn(guarded)
	_take_turn(guarded)
	var guard_turn: Dictionary = _take_turn(guarded)
	assert(guard_turn["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "enemy_target_selected" and e.get("target_id") == "enemy"))
	assert(guard_turn["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "block" and e.get("target_id") == "enemy"))

	var adaptive: BattleState = _battle(4276)
	var definition := MonsterDefinition.new()
	definition.monster_id = "test_enemy"
	var wounded := MonsterTacticProfile.new()
	wounded.profile_id = "wounded"
	wounded.maximum_health_percent = 50
	wounded.card_ids = ["guard"]
	definition.ai_profiles.append(wounded)
	adaptive.enemy_definition = definition
	adaptive.initial_enemy_chain = ["basic_strike"]
	adaptive.get_participant("enemy").health = 300
	assert(bool(adaptive.start_round_combat().get("success", false)))
	_take_turn(adaptive)
	_take_turn(adaptive)
	var adapted_turn: Dictionary = _take_turn(adaptive)
	assert(adapted_turn["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "enemy_chain_changed"))
	assert(adapted_turn["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "block"))
	assert(adapted_turn["events"].any(func(e: Dictionary) -> bool: return e.get("type") == "enemy_target_selected" and e.get("target_id") == "enemy"))
	var boss: MonsterDefinition = MonsterCatalog.get_monster("rabbit_symbiont")
	assert(boss != null and boss.battle_bond != null)
	var heroes: Array[HeroState] = [
		HeroState.new(HeroCatalog.get_hero(HeroCatalog.list_ids()[0])),
		HeroState.new(HeroCatalog.get_hero(HeroCatalog.list_ids()[1]))
	]
	var encounter := CombatSession.new(boss, heroes[0], null, 4276, heroes)
	var bonded: BattleState = encounter.battle_state
	var command: AbilityDefinition = AbilityCatalog.get_ability(boss.battle_bond.command_ability_id)
	assert(bonded.create_context().target_ids(bonded.support_enemy_id, command) == ["hero", "hero_2"])
	var marked_target: String = bonded.create_context().choose_target_id(bonded.support_enemy_id, command)
	assert(bool(bonded.execute_ability(bonded.support_enemy_id, marked_target, command.ability_id).get("success")))
	assert(bonded.bond_marked_target_id == marked_target)
	assert(bonded.get_participant(marked_target).statuses.has(boss.battle_bond.marked_status_id))
	_test_bone_crusher(boss)
	quit()


func _test_bone_crusher(boss: MonsterDefinition) -> void:
	var heroes: Array[HeroState] = []
	for index in range(3):
		heroes.append(HeroState.new(HeroCatalog.get_hero(HeroCatalog.list_ids()[index])))
	var encounter := CombatSession.new(boss, heroes[0], null, 4276, heroes)
	var state := encounter.battle_state
	var bond := boss.battle_bond
	var guardian := state.get_enemy()
	var commander := state.get_participant(state.support_enemy_id)
	var marked: String = state.hero_ids()[1]
	assert(bool(state.execute_ability(commander.participant_id, marked, bond.command_ability_id).get("success")))
	for mounted in [true, false, true]:
		if state.bond_mounted != mounted:
			var transition := bond.rejoin_ability_id if mounted else bond.split_ability_id
			assert(bool(state.execute_ability(commander.participant_id, commander.participant_id, transition).get("success")))
		var ability_id: String = bond.mounted_attack_ability_id if mounted else bond.solo_attack_ability_id
		var other_id: String = bond.solo_attack_ability_id if mounted else bond.mounted_attack_ability_id
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		var effect: AbilityEffectDefinition = ability.effects[0]
		assert(guardian.personal_ability_ids.has(ability_id))
		assert(not guardian.personal_ability_ids.has(other_id))
		assert(state.create_context().target_error(guardian.participant_id, marked, AbilityCatalog.get_ability(other_id)) != "")
		var expected := {}
		for id in state.hero_ids():
			var hero := state.get_participant(id)
			hero.health = hero.max_health
			var offset := effect.accuracy_offset_percent + (bond.marked_accuracy_bonus if id == marked else 0)
			expected[id] = AbilityExecutor.attack_dodge_chance(guardian, hero, offset, ability.damage_delivery)
		assert(state.create_context().choose_target_id(guardian.participant_id, ability) == marked)
		var result := state.execute_ability(guardian.participant_id, marked, ability_id)
		assert(bool(result.get("success")))
		var hits: Array = result.get("events", []).filter(func(e: Dictionary) -> bool: return e.get("type") == "attack" and e.get("ability_id") == ability_id)
		assert(hits.size() == (effect.maximum_adjacent_targets() if mounted else 1))
		var seen := {}
		for hit in hits:
			var id: String = hit["target_id"]
			assert(not seen.has(id))
			seen[id] = true
			assert(hit["dodge_chance"] == expected[id])
		assert(seen.has(marked))
	var profile := MonsterCatalog.get_monster(bond.companion_monster_id).combat_visual_profile
	for phase in [&"wind_up", &"strike"]:
		var pose := profile.resolve_pose(phase, bond.solo_attack_ability_id)
		assert(pose != null and pose != profile.idle and pose.texture != null)
