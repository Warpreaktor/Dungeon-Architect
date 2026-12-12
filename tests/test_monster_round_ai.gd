extends SceneTree


func _initialize() -> void:
	_check_random_selection()
	_check_fallback()
	_check_round_execution()
	_check_status_targets()
	_check_support_targets()
	_check_area_targets()
	_check_effect_fallback()
	_check_effect_round_execution()
	_check_status_execution()
	_check_policy_weights()
	_check_policy_targets()
	_check_policy_effects()
	_check_policy_fallback()
	_check_policy_serialization()
	_check_policy_weapon()
	_check_policy_round_execution()
	_check_modifier_order_and_validation()
	_check_modifier_effect_validation()
	_check_modifier_memory_and_execution()
	_check_modifier_skip()
	_check_catalog_migration()
	_check_catalog_weapon_fallback()
	_check_catalog_group_rounds()
	_check_boss_fury()
	_check_bond_ai()
	_check_boss_modifiers()
	_check_boss_rounds()
	_check_energy_independence()
	_check_encounter_simulations()
	print("Monster round AI: random actions, effect semantics, policies, modifiers, memory, catalog migration, bosses and round execution OK")
	quit()


func _definition() -> MonsterDefinition:
	var definition := MonsterDefinition.new()
	definition.monster_id = "test_monster"
	definition.max_health = 100
	definition.max_energy = 20
	definition.agility = 100
	definition.personal_ability_ids = ["skeleton_rusty_slash", "basic_strike"]
	definition.ai_basic_ability_id = "skeleton_rusty_slash"
	return definition


func _battle(definition: MonsterDefinition, seed: int = 170) -> BattleState:
	if definition.monster_id == "test_monster":
		definition.guaranteed_card_ids = definition.personal_ability_ids.duplicate()
		definition.random_card_count = 0
	var heroes: Array[HeroState] = [HeroState.new(HeroCatalog.get_hero("volcha")), HeroState.new(HeroCatalog.get_hero("petushan"))]
	return BattleState.begin_for_party(definition, heroes, seed)


func _check_random_selection() -> void:
	var definition := _definition()
	var battle := _battle(definition)
	var replay := _battle(definition)
	var counts: Dictionary = {}
	var targets: Dictionary = {}
	var actor := battle.get_enemy()
	var energy := actor.current_energy()
	var original_chain := actor.action_chain.duplicate()
	for i in range(800):
		var decision := MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id)
		assert(decision == MonsterAiPlanner.choose_round_action(definition, replay.create_context(), replay.enemy_id))
		var ability_id: String = decision["ability_id"]
		var target_id: String = decision["target_id"]
		counts[ability_id] = int(counts.get(ability_id, 0)) + 1
		targets[target_id] = int(targets.get(target_id, 0)) + 1
	for id in definition.personal_ability_ids:
		assert(int(counts.get(id, 0)) > 300 and int(counts.get(id, 0)) < 500)
	for id in battle.hero_ids():
		assert(int(targets.get(id, 0)) > 300 and int(targets.get(id, 0)) < 500)
	assert(actor.current_energy() == energy and actor.action_chain == original_chain)
	battle.get_participant("hero_2").health = 0
	actor.energy_cooldowns["skeleton_rusty_slash"] = 2
	for i in range(20):
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id) == {"ability_id": "basic_strike", "target_id": "hero"})


func _check_fallback() -> void:
	var definition := _definition()
	definition.personal_ability_ids.append("luma_silence")
	definition.ai_rest_ability_id = "luma_silence"
	var battle := _battle(definition)
	var actor := battle.get_enemy()
	actor.resource_amounts["energy"] = 0
	assert(not AbilityCatalog.can_prepare(actor, "luma_silence"))
	actor.energy_cooldowns["basic_strike"] = 2
	for i in range(20):
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == "skeleton_rusty_slash")
	actor.energy_cooldowns["skeleton_rusty_slash"] = 2
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).is_empty())


func _check_round_execution() -> void:
	var definition := _definition()
	var battle := _battle(definition)
	var actor := battle.get_enemy()
	actor.action_chain = []
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == battle.enemy_id)
	var result := battle.run_round_turn()
	assert(result.success)
	var action_events: Array = result.events.filter(func(event: Dictionary) -> bool: return event.get("type") == "action_start")
	var target_events: Array = result.events.filter(func(event: Dictionary) -> bool: return event.get("type") == "enemy_target_selected")
	assert(action_events.size() == 1 and target_events.size() == 1)
	assert(action_events[0].ability_id == target_events[0].ability_id)
	assert(target_events[0].target_id in battle.hero_ids())
	assert(result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "attack"))
	assert(not result.events.any(func(event: Dictionary) -> bool: return event.get("type") in ["failed", "cycle_completed"]))
	assert(actor.action_chain.is_empty() and actor.action_cursor == 0)
	definition.ai_basic_ability_id = ""
	assert(not MonsterAiPlanner.uses_round_selection(definition))


func _effect_context() -> BattleContext:
	var participants: Dictionary = {}
	for id in ["actor", "ally_a", "ally_b", "enemy_a", "enemy_b", "enemy_c"]:
		var participant := BattleParticipant.from_monster(_definition(), id)
		participant.team_id = "enemies" if id.begins_with("enemy") else "allies"
		participants[id] = participant
	var rng := RandomNumberGenerator.new()
	rng.seed = 713
	return BattleContext.new(participants, rng)


func _effect_ability(effect: AbilityEffectDefinition, target: AbilityDefinition.Target) -> AbilityDefinition:
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_effect_semantics"
	ability.display_name = "Effect semantics"
	ability.target = target
	ability.effects = [effect]
	return ability


func _status_effect(policy: AbilityEffectDefinition.Stack) -> AbilityEffectDefinition:
	var effect := AbilityEffectDefinition.new()
	effect.kind = AbilityEffectDefinition.Kind.APPLY_STATUS
	effect.status_id = "test_status"
	effect.status_clock = AbilityEffectDefinition.Clock.OWNER_PHASE
	effect.duration_ticks = 2
	effect.stack_policy = policy
	effect.max_stacks = 2
	return effect


func _check_status_targets() -> void:
	var context := _effect_context()
	var a := context.get_participant("enemy_a")
	var b := context.get_participant("enemy_b")
	var c := context.get_participant("enemy_c")
	c.is_targetable = false
	var effect := _status_effect(AbilityEffectDefinition.Stack.REFRESH)
	var ability := _effect_ability(effect, AbilityDefinition.Target.ENEMY)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_a", "enemy_b"])
	a.apply_status(effect, 0)
	assert(context.target_ids("actor", ability) == ["enemy_a", "enemy_b"])
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_b"])
	assert(BattleStatusRules.can_apply(a.statuses, effect))
	assert(not BattleStatusRules.can_apply(a.statuses, effect, false))
	var damage := AbilityEffectDefinition.new()
	ability.effects.push_front(damage)
	effect.requires_hit = true
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_b"])
	b.apply_status(effect, 0)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	effect.stack_policy = AbilityEffectDefinition.Stack.ONCE
	assert(not BattleStatusRules.can_apply(a.statuses, effect))
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	effect.stack_policy = AbilityEffectDefinition.Stack.ADD
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_a", "enemy_b"])
	a.apply_status(effect, 1)
	var capped: Dictionary = a.statuses.duplicate(true)
	a.apply_status(effect, 2)
	assert(a.statuses == capped and int(a.statuses[effect.status_id].stacks) == effect.max_stacks)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_b"])
	for i in range(effect.duration_ticks):
		a.advance_status_clock(effect.status_clock)
	assert(not a.statuses.has(effect.status_id))
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_a", "enemy_b"])
	# Legacy stack_mode uses the same policy as application.
	effect.stack_policy = AbilityEffectDefinition.Stack.REFRESH
	effect.stack_mode = AbilityEffectDefinition.Stack.ADD
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_a", "enemy_b"])
	var actor := context.get_participant("actor")
	var ally := context.get_participant("ally_a")
	effect = _status_effect(AbilityEffectDefinition.Stack.REFRESH)
	ability = _effect_ability(effect, AbilityDefinition.Target.ALLY)
	ally.apply_status(effect, 0)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["ally_b"])
	ability.target = AbilityDefinition.Target.FRIENDLY
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["actor", "ally_b"])
	effect.recipient = AbilityEffectDefinition.Recipient.SELF
	ability.target = AbilityDefinition.Target.SELF
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["actor"])
	actor.apply_status(effect, 0)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	# An active self buff does not hide an opportunity to debuff an enemy.
	ability.target = AbilityDefinition.Target.ENEMY
	var debuff := _status_effect(AbilityEffectDefinition.Stack.REFRESH)
	debuff.status_id = "target_status"
	ability.effects.append(debuff)
	b.apply_status(debuff, 0)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_a"])
	b.health = 0
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", AbilityCatalog.get_ability("basic_strike")) == ["enemy_a"])


func _check_support_targets() -> void:
	var context := _effect_context()
	for participant in context.participants.values():
		participant.energy_enabled = true
		participant.max_energy = 20
		participant.resource_amounts["energy"] = 20
	var actor := context.get_participant("actor")
	var a := context.get_participant("ally_a")
	var b := context.get_participant("ally_b")
	var heal := AbilityEffectDefinition.new()
	heal.kind = AbilityEffectDefinition.Kind.HEAL
	heal.amount = 2
	var ability := _effect_ability(heal, AbilityDefinition.Target.ALLY)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	a.health = 50
	b.health = 75
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["ally_a", "ally_b"])
	heal.heal_if_health_at_most_percent = 50
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["ally_a"])
	var status := _status_effect(AbilityEffectDefinition.Stack.REFRESH)
	b.apply_status(status, 0)
	var remove := AbilityEffectDefinition.new()
	remove.kind = AbilityEffectDefinition.Kind.REMOVE_STATUS
	remove.status_id = status.status_id
	ability = _effect_ability(remove, AbilityDefinition.Target.ALLY)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["ally_b"])
	b.remove_status(status.status_id)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	ability = AbilityCatalog.get_ability("luma_life_thread")
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	a.change_energy(-1)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["ally_a"])
	ability = AbilityCatalog.get_ability("luma_light_cocoon")
	actor.energy_barrier_hp = 1
	b.energy_barrier_hp = 1
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["ally_a"])
	ability = AbilityCatalog.get_ability("luma_silence")
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	actor.change_energy(-1)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["actor"])
	actor.energy_meditation_pending = 1
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())
	ability = AbilityCatalog.get_ability("luma_star_devourer")
	context.get_participant("enemy_a").change_energy(-20)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_b", "enemy_c"])
	ability = AbilityCatalog.get_ability("luma_star_birth")
	actor.energy_delayed_attacks["enemy_a"] = {"turns": 2}
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_b", "enemy_c"])
	ability = AbilityCatalog.get_ability("luma_resonance_seal")
	context.get_participant("enemy_b").energy_resonance_charges = 1
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_a", "enemy_c"])


func _check_area_targets() -> void:
	var context := _effect_context()
	var actor := context.get_participant("actor")
	actor.accuracy_bonus = 100
	var ability := AbilityCatalog.get_ability("luma_sun_shards")
	actor.personal_ability_ids.append(ability.ability_id)
	var status := ability.effects[1]
	for id in ["enemy_a", "enemy_b"]:
		context.get_participant(id).apply_status(status, 0)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_c"])
	var outcome := AbilityExecutor.execute(context, "actor", "enemy_c", ability.ability_id)
	assert(outcome.success)
	var attacks: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.get("type") == "attack")
	assert(attacks.size() == 3)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability).is_empty())


func _check_effect_fallback() -> void:
	var definition := _definition()
	definition.personal_ability_ids = ["skeleton_grave_stare", "basic_strike"]
	definition.ai_basic_ability_id = "basic_strike"
	var context := _effect_context()
	var actor := context.get_participant("actor")
	actor.personal_ability_ids = definition.personal_ability_ids.duplicate()
	var ability := AbilityCatalog.get_ability("skeleton_grave_stare")
	var effect := ability.effects[0]
	var a := context.get_participant("enemy_a")
	var b := context.get_participant("enemy_b")
	context.get_participant("enemy_c").is_targetable = false
	a.apply_status(effect, 0)
	context.focused_attacker_id = "actor"
	context.focused_target_id = "enemy_a"
	var counts: Dictionary = {}
	var statuses := a.statuses.duplicate(true)
	var energy := actor.current_energy()
	for i in range(100):
		var decision := MonsterAiPlanner.choose_round_action(definition, context, "actor")
		counts[decision.ability_id] = int(counts.get(decision.ability_id, 0)) + 1
		if decision.ability_id == ability.ability_id:
			assert(decision.target_id == "enemy_b")
	assert(counts.size() == 2)
	assert(a.statuses == statuses and b.statuses.is_empty() and actor.current_energy() == energy)
	b.apply_status(effect, 0)
	for i in range(100):
		assert(MonsterAiPlanner.choose_round_action(definition, context, "actor").ability_id == "basic_strike")
	b.advance_status_clock(effect.effective_status_clock())
	b.advance_status_clock(effect.effective_status_clock())
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", ability) == ["enemy_b"])


func _check_effect_round_execution() -> void:
	var definition := _definition()
	definition.personal_ability_ids = ["skeleton_grave_stare", "basic_strike"]
	definition.ai_basic_ability_id = "basic_strike"
	var battle := _battle(definition)
	var ability := AbilityCatalog.get_ability("skeleton_grave_stare")
	var effect := ability.effects[0]
	battle.get_participant("hero").apply_status(effect, 0)
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == battle.enemy_id)
	var seed: int = 0
	var probe := RandomNumberGenerator.new()
	while true:
		probe.seed = seed
		if probe.randi_range(0, 1) == 0:
			break
		seed += 1
	battle.rng.seed = seed
	var outcome := battle.run_round_turn()
	assert(outcome.success)
	var selected: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.get("type") == "enemy_target_selected")
	assert(selected.size() == 1 and selected[0].target_id == "hero_2" and selected[0].ability_id == ability.ability_id)
	assert(battle.get_participant("hero_2").statuses.has(effect.status_id))


func _check_status_execution() -> void:
	var context := _effect_context()
	var actor := context.get_participant("actor")
	var target := context.get_participant("enemy_a")
	var effect := _status_effect(AbilityEffectDefinition.Stack.ADD)
	var ability := _effect_ability(effect, AbilityDefinition.Target.ENEMY)
	actor.personal_ability_ids.append(ability.ability_id)
	for i in range(effect.max_stacks + 1):
		var outcome := AbilityExecutor.execute_definition(context, "actor", "enemy_a", ability)
		assert(outcome.success)
		var applied: bool = outcome.events.any(func(event: Dictionary) -> bool: return event.get("type") == "status_applied")
		assert(applied == (i < effect.max_stacks))
	assert(int(target.statuses[effect.status_id].stacks) == effect.max_stacks)
	effect.stack_policy = AbilityEffectDefinition.Stack.ONCE
	var outcome := AbilityExecutor.execute_definition(context, "actor", "enemy_a", ability)
	assert(outcome.success and not outcome.events.any(func(event: Dictionary) -> bool: return event.get("type") == "status_applied"))
	effect.stack_policy = AbilityEffectDefinition.Stack.REFRESH
	outcome = AbilityExecutor.execute_definition(context, "actor", "enemy_a", ability)
	assert(outcome.success and outcome.events.any(func(event: Dictionary) -> bool: return event.get("type") == "status_applied"))
	assert(int(target.statuses[effect.status_id].stacks) == 1)


func _policy_rule(id: String, weight: float = 1.0) -> MonsterAiAbilityRule:
	var rule := MonsterAiAbilityRule.new()
	rule.ability_id = id
	rule.weight = weight
	return rule


func _policy_definition() -> MonsterDefinition:
	var definition := _definition()
	definition.ai_policy = MonsterAiPolicy.new()
	definition.ai_policy.basic_ability_id = "basic_strike"
	return definition


func _check_policy_weights() -> void:
	var definition := _policy_definition()
	var heavy := _policy_rule("skeleton_rusty_slash", 3.0)
	definition.ai_policy.ability_rules = [heavy]
	var battle := _battle(definition)
	var replay := _battle(definition)
	var heavy_count: int = 0
	for i in range(1200):
		var decision := MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id)
		assert(decision == MonsterAiPlanner.choose_round_action(definition, replay.create_context(), replay.enemy_id))
		if decision.ability_id == heavy.ability_id:
			heavy_count += 1
	assert(heavy_count > 840 and heavy_count < 960)
	print("Weighted selections: %d/1200 (3:1)" % heavy_count)
	heavy.weight = 0.0
	for i in range(30):
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == "basic_strike")
	heavy.weight = 3.0
	battle.get_enemy().energy_cooldowns[heavy.ability_id] = 2
	for i in range(30):
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == "basic_strike")


func _check_policy_targets() -> void:
	var definition := _policy_definition()
	var rule := _policy_rule("basic_strike")
	definition.ai_policy.ability_rules = [rule, _policy_rule("skeleton_rusty_slash", 0.0)]
	var context := _effect_context()
	var a := context.get_participant("enemy_a")
	var b := context.get_participant("enemy_b")
	var c := context.get_participant("enemy_c")
	a.health = 10
	b.health = 75
	c.health = 90
	for target in [a, b, c]:
		target.energy_enabled = true
		target.max_energy = 20
		target.resource_amounts["energy"] = 20
	a.change_energy(-4)
	b.change_energy(-15)
	c.change_energy(-10)
	var cases := {
		MonsterAiAbilityRule.TargetStrategy.LOWEST_HP: "enemy_a",
		MonsterAiAbilityRule.TargetStrategy.HIGHEST_HP: "enemy_c",
		MonsterAiAbilityRule.TargetStrategy.LOWEST_ENERGY: "enemy_b",
		MonsterAiAbilityRule.TargetStrategy.HIGHEST_ENERGY: "enemy_a",
	}
	for strategy in cases:
		rule.target_strategy = strategy
		for i in range(12):
			assert(MonsterAiPlanner.choose_round_action(definition, context, "actor").target_id == cases[strategy])
	rule.target_strategy = MonsterAiAbilityRule.TargetStrategy.LOWEST_HP
	a.is_targetable = false
	assert(MonsterAiPlanner.choose_round_action(definition, context, "actor").target_id == "enemy_b")
	b.health = c.health
	var tied: Dictionary = {}
	for i in range(80):
		tied[MonsterAiPlanner.choose_round_action(definition, context, "actor").target_id] = true
	assert(tied.size() == 2 and tied.has("enemy_b") and tied.has("enemy_c"))
	c.health = 0
	assert(MonsterAiPlanner.choose_round_action(definition, context, "actor").target_id == "enemy_b")
	a.is_targetable = true
	context.focused_attacker_id = "actor"
	context.focused_target_id = "enemy_b"
	assert(MonsterAiPlanner.choose_round_action(definition, context, "actor").target_id == "enemy_b")


func _check_policy_effects() -> void:
	var definition := _policy_definition()
	var ability := AbilityCatalog.get_ability("skeleton_grave_stare")
	var rule := _policy_rule(ability.ability_id)
	definition.ai_policy.ability_rules = [rule, _policy_rule("basic_strike", 0.0)]
	var context := _effect_context()
	var actor := context.get_participant("actor")
	actor.personal_ability_ids = [ability.ability_id, "basic_strike"]
	for id in ["enemy_a", "enemy_b", "enemy_c"]:
		context.get_participant(id).apply_status(ability.effects[0], 0)
	assert(MonsterAiPlanner.choose_round_action(definition, context, "actor").ability_id == "basic_strike")
	rule.allow_status_refresh = true
	assert(MonsterAiPlanner.choose_round_action(definition, context, "actor").ability_id == ability.ability_id)
	var status := _status_effect(AbilityEffectDefinition.Stack.ONCE)
	var custom := _effect_ability(status, AbilityDefinition.Target.ENEMY)
	for id in ["enemy_a", "enemy_b", "enemy_c"]:
		context.get_participant(id).apply_status(status, 0)
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", custom, rule).is_empty())
	rule.allow_redundant_effects = true
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", custom, rule).is_empty())
	custom.effects.push_front(AbilityEffectDefinition.new())
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", custom, rule).size() == 3)
	context.get_participant("enemy_a").is_targetable = false
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", custom, rule) == ["enemy_b", "enemy_c"])
	status.stack_policy = AbilityEffectDefinition.Stack.ADD
	for id in ["enemy_b", "enemy_c"]:
		context.get_participant(id).apply_status(status, 1)
	rule.allow_redundant_effects = false
	assert(MonsterAiPlanner.useful_target_ids(context, "actor", custom, rule).is_empty())


func _check_policy_fallback() -> void:
	var definition := _policy_definition()
	definition.personal_ability_ids.append("lobar_brace")
	definition.ai_policy.fallback_ability_id = "lobar_brace"
	definition.ai_policy.ability_rules = [_policy_rule("basic_strike", 0.0), _policy_rule("skeleton_rusty_slash", 0.0), _policy_rule("lobar_brace", 0.0)]
	var battle := _battle(definition)
	var actor := battle.get_enemy()
	actor.resource_amounts["energy"] = 0
	assert(MonsterAiPlanner.uses_round_selection(definition))
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == "basic_strike")
	actor.energy_cooldowns["basic_strike"] = 2
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == "lobar_brace")
	actor.energy_cooldowns["lobar_brace"] = 2
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).is_empty())
	definition.ai_policy.basic_ability_id = ""
	assert(not MonsterAiPlanner.uses_round_selection(definition))
	definition.ai_policy = null
	assert(MonsterAiPlanner.uses_round_selection(definition))


func _check_policy_serialization() -> void:
	var definition := _policy_definition()
	var rule := _policy_rule("basic_strike", 2.5)
	rule.target_strategy = MonsterAiAbilityRule.TargetStrategy.HIGHEST_ENERGY
	rule.allow_status_refresh = true
	rule.allow_redundant_effects = true
	definition.ai_policy.ability_rules = [rule]
	definition.ai_policy.modifiers = [MonsterAiModifier.new(), MonsterAiModifier.new()]
	var path := "user://test_monster_ai_policy.tres"
	assert(ResourceSaver.save(definition, path) == OK)
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MonsterDefinition
	assert(loaded != null and loaded.ai_policy != null)
	var saved := loaded.ai_policy.rule_for(rule.ability_id)
	assert(saved != null and saved.weight == rule.weight and saved.target_strategy == rule.target_strategy)
	assert(saved.allow_status_refresh and saved.allow_redundant_effects)
	assert(loaded.ai_policy.basic_ability_id == "basic_strike")
	assert(loaded.ai_policy.modifiers.size() == 2 and loaded.ai_policy.modifiers[0] is MonsterAiModifier)
	assert(DirAccess.remove_absolute(path) == OK)


func _check_policy_weapon() -> void:
	var definition := MonsterCatalog.get_monster("skeleton").duplicate(true) as MonsterDefinition
	definition.weapon_spawn_chance_percent = 100
	definition.ai_policy = MonsterAiPolicy.new()
	definition.ai_policy.basic_ability_id = definition.weapon_replaced_ability_id
	var primary := _policy_rule(definition.weapon_replaced_ability_id)
	primary.target_strategy = MonsterAiAbilityRule.TargetStrategy.LOWEST_HP
	definition.ai_policy.ability_rules = [primary]
	for id in definition.personal_ability_ids:
		if id != primary.ability_id:
			definition.ai_policy.ability_rules.append(_policy_rule(id, 0.0))
	definition.ai_policy.ability_rules.append(_policy_rule("basic_strike", 0.0))
	var battle := _battle(definition)
	var actor := battle.get_enemy()
	var strike := AbilityCatalog.equipped_weapon_ability_id(actor)
	assert(not strike.is_empty())
	battle.get_participant("hero_2").health = 1
	for i in range(20):
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id) == {"ability_id": strike, "target_id": "hero_2"})
	var override := _policy_rule(strike)
	override.target_strategy = MonsterAiAbilityRule.TargetStrategy.HIGHEST_HP
	definition.ai_policy.ability_rules.append(override)
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id) == {"ability_id": strike, "target_id": "hero"})


func _check_policy_round_execution() -> void:
	var definition := _policy_definition()
	var rule := _policy_rule("basic_strike")
	rule.target_strategy = MonsterAiAbilityRule.TargetStrategy.LOWEST_HP
	definition.ai_policy.ability_rules = [rule, _policy_rule("skeleton_rusty_slash", 0.0)]
	var battle := _battle(definition)
	battle.get_participant("hero_2").health = 5
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == battle.enemy_id)
	var result := battle.run_round_turn()
	assert(result.success)
	var selected: Array = result.events.filter(func(event: Dictionary) -> bool: return event.get("type") == "enemy_target_selected")
	assert(selected.size() == 1 and selected[0].target_id == "hero_2" and selected[0].ability_id == rule.ability_id)
	assert(result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "attack"))


class HookProbe extends MonsterAiModifier:
	var label: String = ""
	var replace_abilities: bool = false
	var abilities: Array[String] = []
	var replace_targets: bool = false
	var targets: Array[String] = []
	var target_ability: String = ""
	var replacement: Dictionary = {}

	func _trace(context: MonsterAiContext, stage: String) -> void:
		if not context.memory.data.has("trace"):
			context.memory.data["trace"] = []
		context.memory.data.trace.append(label + ":" + stage)

	func modify_abilities(context: MonsterAiContext, candidates: Array[String]) -> Array[String]:
		_trace(context, "abilities")
		return abilities.duplicate() if replace_abilities else candidates

	func modify_targets(context: MonsterAiContext, ability: AbilityDefinition, candidates: Array[String]) -> Array[String]:
		_trace(context, "targets")
		return targets.duplicate() if replace_targets and (target_ability.is_empty() or target_ability == ability.ability_id) else candidates

	func before_execute(context: MonsterAiContext, decision: Dictionary) -> Dictionary:
		_trace(context, "before")
		context.memory.data[label + "_input"] = decision.duplicate()
		context.memory.data["round"] = context.round_number
		context.memory.data["turn"] = context.turn_number
		return replacement.duplicate() if not replacement.is_empty() else decision

	func after_execute(context: MonsterAiContext, decision: Dictionary, result: Dictionary) -> void:
		_trace(context, "after")
		context.memory.data[label + "_result"] = result.duplicate(true)
		context.memory.data[label + "_executed"] = decision.duplicate()
		assert(context.memory.last_decision == decision)
		assert(context.memory.last_result == result)
		assert(context.memory.data["round"] == context.round_number)
		assert(context.memory.data["turn"] == context.turn_number)
		result.clear()
		decision.clear()


func _check_modifier_order_and_validation() -> void:
	var definition := _policy_definition()
	var first := HookProbe.new()
	first.label = "first"
	first.replace_abilities = true
	first.abilities = ["missing_ability", "skeleton_rusty_slash", "skeleton_rusty_slash"]
	first.replace_targets = true
	first.targets = ["hero_2", "hero_2", "enemy", "missing_target"]
	first.replacement = {"ability_id": "basic_strike", "target_id": "hero"}
	var second := HookProbe.new()
	second.label = "second"
	second.replacement = {"ability_id": "missing_ability", "target_id": "hero"}
	definition.ai_policy.modifiers = [first, null, second]
	var battle := _battle(definition)
	var memory := battle.get_enemy().ai_memory
	var decision := MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id, 3)
	assert(decision == first.replacement)
	assert(memory.data.first_input == {"ability_id": "skeleton_rusty_slash", "target_id": "hero_2"})
	assert(memory.data.second_input == first.replacement)
	assert(memory.data.trace == ["first:abilities", "second:abilities", "first:targets", "second:targets", "first:before", "second:before"])
	assert(memory.action_count == 0 and memory.last_result.is_empty())
	assert(memory.data.round == 3)
	first.replacement = {"ability_id": "luma_wandering_spark", "target_id": "hero"}
	second.replacement = {"ability_id": "basic_strike", "target_id": "enemy"}
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id) == {"ability_id": "skeleton_rusty_slash", "target_id": "hero_2"})
	battle.get_enemy().energy_cooldowns["basic_strike"] = 2
	first.replacement = {"ability_id": "basic_strike", "target_id": "hero"}
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == "skeleton_rusty_slash")
	battle.get_participant("hero").health = 0
	battle.get_enemy().energy_cooldowns.clear()
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).target_id == "hero_2")
	first.target_ability = "skeleton_rusty_slash"
	first.targets = ["hero", "enemy"]
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id) == {"ability_id": "basic_strike", "target_id": "hero_2"})


func _check_modifier_effect_validation() -> void:
	var definition := _policy_definition()
	definition.personal_ability_ids.append("skeleton_grave_stare")
	var modifier := HookProbe.new()
	modifier.replace_abilities = true
	modifier.abilities = ["basic_strike"]
	modifier.replacement = {"ability_id": "skeleton_grave_stare", "target_id": "hero"}
	definition.ai_policy.modifiers = [modifier]
	var battle := _battle(definition)
	var effect := AbilityCatalog.get_ability("skeleton_grave_stare").effects[0]
	battle.get_hero().apply_status(effect, 0)
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == "basic_strike")
	var rule := _policy_rule("skeleton_grave_stare")
	rule.allow_status_refresh = true
	definition.ai_policy.ability_rules = [rule]
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id) == modifier.replacement)


func _check_modifier_memory_and_execution() -> void:
	var definition := _policy_definition()
	var first := HookProbe.new()
	first.label = "first"
	first.replacement = {"ability_id": "basic_strike", "target_id": "hero_2"}
	var second := HookProbe.new()
	second.label = "second"
	definition.ai_policy.modifiers = [first, second]
	var battle := _battle(definition)
	var other := battle.add_enemy(definition)
	assert(other != null)
	var main := battle.get_enemy()
	assert(main.ai_memory != other.ai_memory)
	assert(battle.start_round_combat().success)
	var first_id := battle.prepare_next_round()
	assert(first_id in battle.enemy_ids())
	var first_actor := battle.get_participant(first_id)
	var second_actor := other if first_actor == main else main
	var result := battle.run_round_turn()
	assert(result.success)
	assert(first_actor.ai_memory.action_count == 1 and second_actor.ai_memory.action_count == 0)
	assert(second_actor.ai_memory.data.is_empty())
	assert(first_actor.ai_memory.last_decision == first.replacement)
	assert(first_actor.ai_memory.last_result.success)
	assert(first_actor.ai_memory.last_result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "attack"))
	assert(first_actor.ai_memory.data.first_result == first_actor.ai_memory.data.second_result)
	assert(first_actor.ai_memory.data.trace == ["first:abilities", "second:abilities", "first:targets", "second:targets", "first:before", "second:before", "first:after", "second:after"])
	assert(result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "action_start" and event.ability_id == "basic_strike"))
	assert(battle.prepare_next_round() == second_actor.participant_id)
	assert(battle.run_round_turn().success)
	assert(first_actor.ai_memory.action_count == 1 and second_actor.ai_memory.action_count == 1)
	assert(first_actor.ai_memory.data.turn == 1 and second_actor.ai_memory.data.turn == 2)
	first_actor.ai_memory.data.trace.clear()
	assert(not second_actor.ai_memory.data.trace.is_empty())
	var new_battle := _battle(definition)
	assert(new_battle.get_enemy().ai_memory.data.is_empty())
	assert(new_battle.get_enemy().ai_memory.action_count == 0)


func _check_modifier_skip() -> void:
	var definition := _policy_definition()
	var modifier := HookProbe.new()
	modifier.label = "skip"
	modifier.replace_targets = true
	definition.ai_policy.modifiers = [modifier]
	var battle := _battle(definition)
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == battle.enemy_id)
	var result := battle.run_round_turn()
	assert(result.success and result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "turn_skipped"))
	assert(battle.get_enemy().ai_memory.action_count == 0)
	assert(not battle.get_enemy().ai_memory.data.trace.has("skip:before"))
	assert(not battle.get_enemy().ai_memory.data.trace.has("skip:after"))


func _check_catalog_migration() -> void:
	for monster_id in MonsterCatalog.list_ids():
		var definition := MonsterCatalog.definition(monster_id)
		if MonsterCatalog.is_exclusive_encounter(definition) or MonsterCatalog.is_bond_companion(monster_id):
			assert(MonsterAiPlanner.uses_round_selection(definition), monster_id)
			continue
		var battle := _battle(definition, 4275)
		definition = battle.enemy_definition
		assert(definition.ai_policy != null and MonsterAiPlanner.uses_round_selection(definition), monster_id)
		var basic := definition.ai_policy.basic_ability_id
		assert(definition.personal_ability_ids.has(basic), monster_id)
		var actor := battle.get_enemy()
		var expected := MonsterWeaponStrike.replace_default_card(definition, actor, [basic])[0]
		assert(AbilityCatalog.can_prepare(actor, expected), monster_id)
		actor.action_chain.clear()
		var seen: Dictionary = {}
		var targets: Dictionary = {}
		for i in range(160):
			var context := battle.create_context()
			var decision := MonsterAiPlanner.choose_round_action(definition, context, battle.enemy_id)
			assert(not decision.is_empty(), monster_id)
			assert(AbilityCatalog.can_prepare(actor, decision.ability_id), monster_id)
			assert(MonsterAiPlanner.useful_target_ids(context, battle.enemy_id, AbilityCatalog.get_ability(decision.ability_id)).has(decision.target_id), monster_id)
			seen[decision.ability_id] = true
			if decision.target_id in battle.hero_ids():
				targets[decision.target_id] = true
		assert(seen.has(expected) and targets.size() == battle.hero_ids().size(), monster_id)
		for ability_id in MonsterWeaponStrike.replace_default_card(definition, actor, definition.personal_ability_ids):
			if AbilityCatalog.can_prepare(actor, ability_id) and not MonsterAiPlanner.useful_target_ids(battle.create_context(), battle.enemy_id, AbilityCatalog.get_ability(ability_id)).is_empty():
				assert(seen.has(ability_id), "%s: %s" % [monster_id, ability_id])
		actor.resource_amounts["energy"] = 0
		battle.get_participant("hero_2").health = 0
		for i in range(20):
			var decision := MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id)
			assert(not decision.is_empty(), monster_id)
			assert(AbilityCatalog.get_ability(decision.ability_id).resource_cost("energy", actor) == 0, monster_id)
			assert(decision.target_id != "hero_2", monster_id)


func _check_catalog_weapon_fallback() -> void:
	for monster_id in MonsterCatalog.list_ids():
		var source := MonsterCatalog.definition(monster_id)
		if not MonsterAiPlanner.uses_round_selection(source) or source.weapon_replaced_ability_id.is_empty():
			continue
		var definition := source.duplicate(true) as MonsterDefinition
		definition.weapon_spawn_chance_percent = 100
		assert(definition.ai_policy.basic_ability_id == definition.weapon_replaced_ability_id)
		var battle := _battle(definition, 42)
		var actor := battle.get_enemy()
		var strike := AbilityCatalog.equipped_weapon_ability_id(actor)
		assert(not strike.is_empty())
		for ability_id in AbilityCatalog.known_ability_ids(actor):
			definition.ai_policy.ability_rules.append(_policy_rule(ability_id, 0.0))
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == strike)
		var instances := actor._equipment.durability_instances()
		assert(not instances.is_empty())
		ItemDurabilityService.set_current(instances[0], ItemCatalog.get_item(instances[0].item_id), 0)
		assert(not actor.has_serviceable_weapon())
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == definition.weapon_replaced_ability_id)
		actor.equipped_weapon_id = ""
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == definition.weapon_replaced_ability_id)


func _check_catalog_group_rounds() -> void:
	var definitions: Array[MonsterDefinition] = []
	for monster_id in MonsterCatalog.list_ids():
		var definition := MonsterCatalog.definition(monster_id)
		if MonsterAiPlanner.uses_round_selection(definition) and not MonsterCatalog.is_exclusive_encounter(definition) and not MonsterCatalog.is_bond_companion(monster_id):
			definitions.append(definition)
	var heroes: Array[HeroState] = []
	for hero_id in HeroCatalog.list_ids():
		var hero_definition := HeroCatalog.get_hero(hero_id).duplicate(true) as HeroDefinition
		hero_definition.max_health = 999
		heroes.append(HeroState.new(hero_definition))
	for start in range(0, definitions.size(), MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS):
		var members := definitions.slice(start, start + MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS)
		var battle := BattleState.begin_for_encounter(members, heroes, 4275)
		assert(battle != null)
		for actor_id in battle.hero_ids() + battle.enemy_ids():
			var actor := battle.get_participant(actor_id)
			if actor_id in battle.enemy_ids():
				actor.max_health = 1000
				actor._base_max_health = 1000
				actor.health = 1000
				actor.action_chain.clear()
		assert(battle.start_round_combat().success)
		for round_index in range(2):
			var seen: Dictionary = {}
			for i in range(battle.hero_ids().size() + battle.enemy_ids().size()):
				var actor_id := battle.prepare_next_round()
				assert(not actor_id.is_empty() and not seen.has(actor_id))
				seen[actor_id] = true
				var actor := battle.get_participant(actor_id)
				var result: Dictionary
				if actor_id in battle.hero_ids():
					var selected: String = ""
					var target: String = ""
					for ability_id in AbilityCatalog.round_hero_ability_ids(actor):
						if AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty():
							target = battle.create_context().default_target_id(actor_id, AbilityCatalog.get_ability(ability_id))
							if not target.is_empty():
								selected = ability_id
								break
					result = battle.run_round_turn(target, selected)
				else:
					result = battle.run_round_turn()
					assert(actor.ai_memory.action_count == round_index + 1)
					assert(actor.ai_memory.last_result.get("success", false))
					assert(result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "enemy_target_selected"))
				assert(result.success and not result.events.any(func(event: Dictionary) -> bool: return event.get("type") == "failed"))
			assert(seen.size() == battle.hero_ids().size() + battle.enemy_ids().size())


func _check_boss_fury() -> void:
	var definition := MonsterCatalog.definition("kadavr")
	var battle := _battle(definition, 4276)
	var actor := battle.get_enemy()
	var ultimate := AbilityCatalog.get_ability("kadavr_unleashed")
	actor.action_chain.clear()
	for i in range(50):
		var decision := MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id)
		assert(not decision.is_empty() and decision.ability_id != ultimate.ability_id)
	actor.resource_amounts["fury"] = actor.fury_rules.maximum
	for energy in [0, actor.max_energy]:
		actor.resource_amounts["energy"] = energy
		for i in range(50):
			assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id).ability_id == ultimate.ability_id)
	actor.resource_amounts["energy"] = 0
	actor.agility = 100
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == battle.enemy_id)
	var result := battle.run_round_turn()
	assert(result.success and actor.ai_memory.last_result.success)
	assert(actor.ai_memory.last_decision.ability_id == ultimate.ability_id)
	assert(actor.fury() == 0)
	assert(actor.current_energy() == 0)
	assert(result.events.filter(func(e: Dictionary) -> bool: return e.get("type") == "attack").size() == ultimate.effects[0].hit_count)


func _bond_battle(seed: int = 4276) -> BattleState:
	var heroes: Array[HeroState] = [HeroState.new(HeroCatalog.get_hero("volcha")), HeroState.new(HeroCatalog.get_hero("petushan"))]
	return BattleState.begin_for_encounter([MonsterCatalog.definition("rabbit_symbiont")], heroes, seed)


func _check_bond_ai() -> void:
	var battle := _bond_battle()
	var bond := battle.battle_bond
	var commander := battle.get_participant(battle.bond_commander_id)
	var guardian := battle.get_participant(battle.bond_guardian_id)
	var commander_definition := battle.enemy_definition_for(commander.participant_id)
	var guardian_definition := battle.enemy_definition_for(guardian.participant_id)
	var seen: Dictionary = {}
	for i in range(80):
		var decision := MonsterAiPlanner.choose_round_action(commander_definition, battle.create_context(), commander.participant_id)
		assert(not decision.is_empty())
		assert(decision.ability_id in [bond.command_ability_id, bond.split_ability_id])
		seen[decision.ability_id] = true
	assert(seen.size() == 2)
	guardian.health -= 5
	seen.clear()
	for i in range(80):
		var decision := MonsterAiPlanner.choose_round_action(commander_definition, battle.create_context(), commander.participant_id)
		if decision.ability_id == bond.heal_ability_id:
			assert(decision.target_id == guardian.participant_id)
			seen[decision.ability_id] = true
	assert(seen.has(bond.heal_ability_id))
	assert(battle.execute_ability(commander.participant_id, "hero_2", bond.command_ability_id).success)
	assert(battle.bond_marked_target_id == "hero_2")
	for i in range(80):
		var decision := MonsterAiPlanner.choose_round_action(guardian_definition, battle.create_context(), guardian.participant_id)
		if decision.ability_id == guardian_definition.ai_policy.basic_ability_id:
			assert(decision.target_id == "hero_2")
	assert(battle.execute_ability(guardian.participant_id, guardian.participant_id, bond.protect_ability_id).success)
	for i in range(30):
		assert(MonsterAiPlanner.choose_round_action(guardian_definition, battle.create_context(), guardian.participant_id).ability_id == guardian_definition.ai_policy.basic_ability_id)
	assert(battle.execute_ability(commander.participant_id, commander.participant_id, bond.split_ability_id).success)
	assert(not battle.bond_mounted)
	seen.clear()
	for i in range(100):
		var decision := MonsterAiPlanner.choose_round_action(commander_definition, battle.create_context(), commander.participant_id)
		assert(decision.ability_id in [bond.command_ability_id, bond.ranged_ability_id, bond.rejoin_ability_id])
		seen[decision.ability_id] = true
	assert(seen.size() == 3)
	assert(battle.execute_ability(commander.participant_id, commander.participant_id, bond.rejoin_ability_id).success)
	assert(battle.bond_mounted)
	guardian.health = 0
	battle.update_outcome()
	assert(not battle.bond_mounted and commander.is_alive())
	for i in range(40):
		var decision := MonsterAiPlanner.choose_round_action(commander_definition, battle.create_context(), commander.participant_id)
		assert(decision.ability_id == bond.ranged_ability_id)
	var other := _bond_battle()
	var other_guardian := other.get_participant(other.bond_guardian_id)
	other.get_participant(other.bond_commander_id).health = 0
	other.update_outcome()
	assert(other.bond_marked_target_id.is_empty())
	for i in range(40):
		assert(MonsterAiPlanner.choose_round_action(guardian_definition, other.create_context(), other_guardian.participant_id).ability_id == guardian_definition.ai_policy.basic_ability_id)
	assert(not other.execute_ability(other_guardian.participant_id, other_guardian.participant_id, bond.protect_ability_id).success)


func _check_boss_modifiers() -> void:
	var definition := _policy_definition()
	var profile := MonsterTacticProfile.new()
	profile.profile_id = "wounded"
	profile.maximum_health_percent = 50
	profile.card_ids = ["basic_strike"]
	definition.ai_profiles = [profile]
	definition.ai_policy.modifiers = [MonsterAiTacticModifier.new()]
	var battle := _battle(definition)
	var actor := battle.get_enemy()
	actor.health = actor.max_health / 2
	for i in range(30):
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), actor.participant_id).ability_id == "basic_strike")
	assert(actor.ai_memory.data.tactic_profile_id == profile.profile_id)
	actor.health = actor.max_health
	MonsterAiPlanner.choose_round_action(definition, battle.create_context(), actor.participant_id)
	assert(not actor.ai_memory.data.has("tactic_profile_id"))
	var priority := MonsterAiPriorityModifier.new()
	priority.ability_id = "basic_strike"
	priority.maximum_actor_health_percent = 50
	priority.resource_id = "test_rage"
	priority.minimum_resource = 5
	var wounded := MonsterAiWoundedTargetModifier.new()
	definition.ai_policy.modifiers = [wounded, priority]
	definition.ai_policy.ability_rules = [_policy_rule("basic_strike", 0.0), _policy_rule("skeleton_rusty_slash", 1.0)]
	battle.get_participant("hero_2").health -= 2
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), actor.participant_id) == {"ability_id": "skeleton_rusty_slash", "target_id": "hero_2"})
	actor.health = actor.max_health / 2
	actor.resource_amounts["test_rage"] = 5
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), actor.participant_id) == {"ability_id": "basic_strike", "target_id": "hero_2"})
	actor.resource_amounts["test_rage"] = 4
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), actor.participant_id).ability_id != "basic_strike")
	var paired := _bond_battle()
	var commander := paired.get_participant(paired.bond_commander_id)
	var guardian := paired.get_participant(paired.bond_guardian_id)
	var support := MonsterAiPriorityModifier.new()
	support.ability_id = paired.battle_bond.heal_ability_id
	support.requires_wounded_ally = true
	support.maximum_ally_health_percent = 50
	var ai := MonsterAiContext.new(paired.create_context(), commander.participant_id, 1, 1, paired.enemy_definition_for(commander.participant_id))
	var ordinary := {"ability_id": paired.battle_bond.command_ability_id, "target_id": "hero"}
	assert(support.before_execute(ai, ordinary) == ordinary)
	guardian.health = guardian.max_health / 2
	assert(support.before_execute(ai, ordinary) == {"ability_id": support.ability_id, "target_id": guardian.participant_id})
	var protection := MonsterAiPriorityModifier.new()
	protection.ability_id = paired.battle_bond.protect_ability_id
	protection.requires_wounded_ally = true
	protection.maximum_ally_health_percent = 50
	var guard_ai := MonsterAiContext.new(paired.create_context(), guardian.participant_id, 1, 1, paired.enemy_definition_for(guardian.participant_id))
	var attack := {"ability_id": guard_ai.definition.ai_policy.basic_ability_id, "target_id": "hero"}
	assert(protection.before_execute(guard_ai, attack) == attack)
	commander.health = commander.max_health / 2
	assert(protection.before_execute(guard_ai, attack) == {"ability_id": protection.ability_id, "target_id": guardian.participant_id})
	assert(paired.execute_ability(guardian.participant_id, guardian.participant_id, protection.ability_id).success)
	assert(protection.before_execute(guard_ai, attack) == attack)
	guardian.health = 0
	paired.update_outcome()
	assert(support.before_execute(ai, ordinary) == ordinary)


func _check_boss_rounds() -> void:
	var battle := _bond_battle(110)
	for id in battle.hero_ids():
		var hero := battle.get_participant(id)
		hero.health = 999
		hero.max_health = 999
		hero._base_max_health = 999
	for id in battle.enemy_ids():
		var actor := battle.get_participant(id)
		actor.health = 999
		actor.max_health = 999
		actor._base_max_health = 999
	assert(battle.start_round_combat().success)
	for i in range(24):
		var actor_id := battle.prepare_next_round()
		var actor := battle.get_participant(actor_id)
		var result: Dictionary
		if actor_id in battle.hero_ids():
			var chosen := ""
			var target := ""
			for ability_id in AbilityCatalog.round_hero_ability_ids(actor):
				if AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty():
					target = battle.create_context().default_target_id(actor_id, AbilityCatalog.get_ability(ability_id))
					if not target.is_empty():
						chosen = ability_id
						break
			result = battle.run_round_turn(target, chosen)
		else:
			result = battle.run_round_turn()
			assert(actor.ai_memory.last_result.success)
			var ability_id: String = actor.ai_memory.last_decision.ability_id
			var bond := battle.battle_bond
			var expected_event: String = ""
			if ability_id == bond.command_ability_id:
				expected_event = "bond_marked"
			elif ability_id in [bond.split_ability_id, bond.rejoin_ability_id]:
				expected_event = "bond_form_changed"
			elif ability_id == bond.protect_ability_id:
				expected_event = "bond_protected"
			if not expected_event.is_empty():
				assert(actor.ai_memory.last_result.events.any(func(e: Dictionary) -> bool: return e.get("type") == expected_event))
		assert(result.success and not result.events.any(func(e: Dictionary) -> bool: return e.get("type") == "failed"))
	for id in battle.enemy_ids():
		assert(battle.get_participant(id).ai_memory.action_count == 6)


func _check_energy_independence() -> void:
	for id in MonsterCatalog.list_ids():
		var definition := MonsterCatalog.definition(id)
		var actor := BattleParticipant.from_monster(definition)
		assert(not actor.energy_enabled)
		assert(actor.max_energy == 0 and actor.current_energy() == 0)
		assert(not actor.resource_amounts.has("energy"))
		assert(not actor.energy_display_text().contains("Энергия"))
		for ability_id in AbilityCatalog.known_ability_ids(actor):
			var ability := AbilityCatalog.get_ability(ability_id)
			assert(ability.resource_cost("energy", actor) == 0, ability_id)
			assert(BattleAbilityTooltip.describe(ability, actor).contains("Стоимость: 0 Энергии") or ability.passive)
		var saved := actor.current_energy()
		assert(actor.change_energy(-999) == 0 and actor.change_energy(999) == 0)
		assert(actor.current_energy() == saved)
	var definition := _definition()
	definition.personal_ability_ids.append("luma_star_spear")
	var battle := _battle(definition)
	var actor := battle.get_enemy()
	var ability := AbilityCatalog.get_ability("luma_star_spear")
	var target := battle.get_participant("hero")
	var full_damage := AbilityExecutor.preview_damage(actor, ability, ability.effects[0], target)
	actor.resource_amounts["energy"] = 0
	assert(AbilityExecutor.preview_damage(actor, ability, ability.effects[0], target) == full_damage)
	var result := battle.execute_ability(actor.participant_id, target.participant_id, ability.ability_id)
	assert(result.success and actor.current_energy() == 0)
	assert(not result.events.any(func(e: Dictionary) -> bool: return e.get("type") == "resource_spent" and e.get("resource_id") == "energy"))
	var other := AbilityCatalog.get_ability("basic_strike").duplicate(true) as AbilityDefinition
	other.resource_costs = {"energy": 99, "test_resource": 2}
	assert(not other.resource_failure(actor).is_empty())
	actor.resource_amounts["test_resource"] = 2
	assert(other.resource_failure(actor).is_empty())
	var priority := MonsterAiPriorityModifier.new()
	priority.ability_id = "basic_strike"
	priority.resource_id = "energy"
	priority.minimum_resource = 0
	var ai := MonsterAiContext.new(battle.create_context(), actor.participant_id, 1, 1, definition)
	var ordinary := {"ability_id": "skeleton_rusty_slash", "target_id": "hero"}
	assert(priority.before_execute(ai, ordinary) == ordinary)


func _simulate_encounter(definitions: Array[MonsterDefinition], hero_count: int, seed: int, empty_energy: bool) -> Dictionary:
	var heroes: Array[HeroState] = []
	for id in HeroCatalog.list_ids().slice(0, hero_count):
		heroes.append(HeroState.new(HeroCatalog.get_hero(id)))
	var battle := BattleState.begin_for_encounter(definitions, heroes, seed)
	assert(battle != null and battle.start_round_combat().success)
	var starting_energy: Dictionary = {}
	for id in battle.enemy_ids():
		var enemy := battle.get_participant(id)
		if empty_energy:
			enemy.resource_amounts["energy"] = 0
		starting_energy[id] = enemy.current_energy()
	var turns := 0
	var enemy_actions := 0
	var trace: Array[Dictionary] = []
	while not battle.is_victory and not battle.is_defeat and turns < 160:
		var actor_id := battle.prepare_next_round()
		if actor_id.is_empty():
			assert(battle.is_victory or battle.is_defeat)
			break
		var actor := battle.get_participant(actor_id)
		assert(actor.is_alive())
		var result: Dictionary
		if actor_id in battle.hero_ids():
			var chosen := ""
			var target := ""
			for ability_id in AbilityCatalog.round_hero_ability_ids(actor):
				if AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty():
					target = battle.create_context().default_target_id(actor_id, AbilityCatalog.get_ability(ability_id))
					if not target.is_empty():
						chosen = ability_id
						break
			result = battle.run_round_turn(target, chosen)
		else:
			var previous_count := actor.ai_memory.action_count
			result = battle.run_round_turn()
			assert(not result.events.any(func(e: Dictionary) -> bool: return e.get("type") == "turn_skipped"))
			assert(actor.ai_memory.action_count == previous_count + 1 and actor.ai_memory.last_result.success)
			assert(not result.events.any(func(e: Dictionary) -> bool: return e.get("type") == "resource_spent" and e.get("resource_id") == "energy" and e.get("actor_id") == actor_id))
			enemy_actions += 1
		assert(result.success and not result.events.any(func(e: Dictionary) -> bool: return e.get("type") == "failed"))
		for id in battle.enemy_ids():
			assert(battle.get_participant(id).current_energy() == starting_energy[id])
		trace.append(result)
		turns += 1
	return {"trace": trace, "enemy_actions": enemy_actions, "turns": turns, "victory": battle.is_victory, "defeat": battle.is_defeat}


func _check_encounter_simulations() -> void:
	var ordinary: Array[MonsterDefinition] = []
	var bosses: Array[MonsterDefinition] = []
	for id in MonsterCatalog.list_ids():
		var definition := MonsterCatalog.definition(id)
		if MonsterCatalog.is_bond_companion(id):
			continue
		if MonsterCatalog.is_exclusive_encounter(definition):
			bosses.append(definition)
		else:
			ordinary.append(definition)
	var cases := 0
	var turns := 0
	var enemy_actions := 0
	for seed in range(427700, 427708):
		for hero_count in range(1, 5):
			for enemy_count in range(1, 5):
				var definitions: Array[MonsterDefinition] = []
				for i in range(enemy_count):
					definitions.append(ordinary[posmod(seed + i, ordinary.size())])
				var first := _simulate_encounter(definitions, hero_count, seed, false)
				var replay := _simulate_encounter(definitions, hero_count, seed, true)
				assert(first == replay, "Encounter seed %d: %d vs %d" % [seed, hero_count, enemy_count])
				cases += 1
				turns += int(first.turns) * 2
				enemy_actions += int(first.enemy_actions) * 2
			for boss in bosses:
				var first := _simulate_encounter([boss], hero_count, seed, false)
				var replay := _simulate_encounter([boss], hero_count, seed, true)
				assert(first == replay, "Boss %s seed %d" % [boss.monster_id, seed])
				cases += 1
				turns += int(first.turns) * 2
				enemy_actions += int(first.enemy_actions) * 2
	print("Encounter simulations: %d runs, %d turns, %d enemy actions" % [cases * 2, turns, enemy_actions])
