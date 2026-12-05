extends SceneTree


func _initialize() -> void:
	_check_random_selection()
	_check_fallback()
	_check_round_execution()
	print("Monster round AI: random actions, targets, fallback and round execution OK")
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
	definition.personal_ability_ids = ["luma_life_thread", "skeleton_rusty_slash", "basic_strike"]
	var battle := _battle(definition)
	var actor := battle.get_enemy()
	var seed: int = 0
	var probe := RandomNumberGenerator.new()
	while true:
		probe.seed = seed
		if probe.randi_range(0, 2) == 0:
			break
		seed += 1
	battle.rng.seed = seed
	assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id)["ability_id"] == "skeleton_rusty_slash")
	# No eligible ally; the configured reserve ability is used without a redraw.
	definition.personal_ability_ids.append("luma_silence")
	actor.personal_ability_ids.append("luma_silence")
	definition.ai_rest_ability_id = "luma_silence"
	actor.resource_amounts["energy"] = 10
	actor.energy_cooldowns["skeleton_rusty_slash"] = 2
	actor.energy_cooldowns["basic_strike"] = 2
	for i in range(20):
		assert(MonsterAiPlanner.choose_round_action(definition, battle.create_context(), battle.enemy_id) == {"ability_id": "luma_silence", "target_id": battle.enemy_id})
	actor.energy_cooldowns["luma_silence"] = 2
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
