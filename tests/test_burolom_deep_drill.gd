extends SceneTree

const UnlockedHeroFixture = preload("res://tests/support/unlocked_hero_fixture.gd")
const ABILITY_ID := "burolom_deep_drill"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ability := AbilityCatalog.get_ability(ABILITY_ID)
	assert(ability != null and ability.validation_error().is_empty())
	assert(ability.effects.size() == 1)
	var effect := ability.effects[0]
	assert(is_equal_approx(effect.damage_multiplier, 0.5))
	assert(effect.adjacent_targets_each_side == 1)
	assert(ability.resource_cost("energy") == 6)
	assert(ability.target == AbilityDefinition.Target.ENEMY)
	assert(ability.damage_delivery == AbilityDefinition.DamageDelivery.MELEE)
	assert(ability.damage_source == AbilityDefinition.DamageSource.WEAPON)
	assert(ability.get_description().contains("ближайшие бойцы"))
	assert(AbilityMechanicsText.mechanics(ability).size() > 0)

	var starting_state := _state(1, false)
	var starting_actor := starting_state.get_hero()
	assert(AbilityCatalog.can_prepare(starting_actor, ABILITY_ID))
	var energy_before := starting_actor.current_energy()
	var used := starting_state.execute_ability("hero", "enemy", ABILITY_ID)
	assert(used.success and starting_actor.current_energy() == energy_before - ability.resource_cost("energy"))

	var profile := HeroCatalog.get_hero("burolom").combat_visual_profile
	var pass_poses := profile.ability_poses.get("burolom_control_pass") as CombatVisualPoseSet
	var drill_poses := profile.ability_poses.get(ABILITY_ID) as CombatVisualPoseSet
	assert(pass_poses != null and drill_poses != null)
	assert(pass_poses.wind_up == profile.wind_up and pass_poses.strike == profile.strike)
	assert(drill_poses.wind_up != drill_poses.strike)
	for phase in [&"wind_up", &"strike"]:
		var pose: CombatVisualPose = profile.resolve_pose(phase, ABILITY_ID)
		assert(pose == drill_poses.pose_for(phase))
		assert(pose.texture != null and pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
		assert(pose.texture.resource_path == "res://assets/combat_poses/burolom/deep_drill_%s.png" % phase)
		assert(pose.texture.get_width() <= 1024 and pose.texture.get_height() <= 1024)
	assert(drill_poses.wind_up.texture != pass_poses.wind_up.texture)

	_check_formation(1, "enemy", ["enemy"])
	_check_formation(2, "enemy", ["enemy", "enemy_support"])
	_check_formation(3, "enemy_support", ["enemy_support", "enemy", "enemy_3"])
	_check_formation(4, "enemy_support", ["enemy_support", "enemy", "enemy_3"])
	_check_formation(4, "enemy", ["enemy", "enemy_support"])
	_check_formation(4, "enemy_4", ["enemy_4", "enemy_3"])
	_check_formation(4, "enemy_3", ["enemy_3", "enemy_support", "enemy_4"])
	_check_dead_neighbor()
	_check_no_chain_reaction()
	_check_validation()
	await _check_area_animation()
	print("Burolom deep drill: two phases, one cost, adjacent area damage and starting access OK")
	quit()


func _state(enemy_count: int, unlocked: bool = true) -> BattleState:
	var definition := UnlockedHeroFixture.definition("burolom") if unlocked else HeroCatalog.get_hero("burolom")
	var state := BattleState.begin(MonsterCatalog.get_monster("hunter"), HeroState.new(definition), 773)
	for index in range(1, enemy_count):
		var id := "enemy_support" if index == 1 else "enemy_%d" % (index + 1)
		state.participants[id] = BattleParticipant.from_monster(MonsterCatalog.get_monster("hunter"), id)
	for id in state.participants:
		var fighter := state.get_participant(str(id))
		if fighter.team_id == "enemies":
			fighter.max_health = 100
			fighter.health = 100
			fighter.defense = 0
			fighter.agility = 0
			fighter.base_dodge_percent = 0
	state.get_hero().accuracy_bonus = 100
	return state


func _check_formation(enemy_count: int, target_id: String, expected: Array[String]) -> void:
	var battle := _state(enemy_count)
	var actor := battle.get_hero()
	var context := battle.create_context()
	var ability := AbilityCatalog.get_ability(ABILITY_ID)
	var actual := context.adjacent_target_ids("hero", target_id, ability, ability.effects[0].adjacent_targets_each_side)
	assert(actual == expected)
	var initial_hp: Dictionary = {}
	for id in battle.enemy_ids():
		initial_hp[id] = battle.get_participant(id).health
	var energy_before := actor.current_energy()
	var result := battle.execute_ability("hero", target_id, ABILITY_ID)
	assert(result.success)
	var hits: Array[String] = []
	var spends := 0
	for event in result.events:
		if event.type == "resource_spent" and event.ability_id == ABILITY_ID:
			spends += 1
			assert(event.amount == ability.resource_cost("energy"))
		if event.type == "attack" and event.ability_id == ABILITY_ID and event.actor_id == "hero":
			hits.append(str(event.target_id))
			assert(event.hp_damage > 0)
			assert(event.hp_after == battle.get_participant(str(event.target_id)).health)
	assert(hits == expected)
	assert(spends == 1 and actor.current_energy() == energy_before - ability.resource_cost("energy"))
	for id in initial_hp:
		if expected.has(id):
			assert(battle.get_participant(id).health < initial_hp[id])
		else:
			assert(battle.get_participant(id).health == initial_hp[id])


func _check_dead_neighbor() -> void:
	var battle := _state(4)
	battle.get_participant("enemy_support").health = 0
	var context := battle.create_context()
	assert(context.adjacent_target_ids("hero", "enemy_3", AbilityCatalog.get_ability(ABILITY_ID), 1) == ["enemy_3", "enemy", "enemy_4"])
	var result := battle.execute_ability("hero", "enemy_3", ABILITY_ID)
	assert(result.success)
	var hit_ids: Array[String] = []
	for event in result.events:
		if event.type == "attack" and event.actor_id == "hero":
			hit_ids.append(str(event.target_id))
	assert(hit_ids == ["enemy_3", "enemy", "enemy_4"])


func _check_no_chain_reaction() -> void:
	var battle := _state(3)
	battle.get_participant("enemy_support").health = 1
	var result := battle.execute_ability("hero", "enemy_support", ABILITY_ID)
	assert(result.success)
	var hit_ids: Array[String] = []
	for event in result.events:
		if event.type == "attack" and event.actor_id == "hero":
			hit_ids.append(str(event.target_id))
	assert(hit_ids == ["enemy_support", "enemy", "enemy_3"])


func _check_validation() -> void:
	var effect := AbilityEffectDefinition.new()
	effect.adjacent_targets_each_side = 1
	assert(effect.validation_error().is_empty())
	effect.hit_count = 2
	assert(not effect.validation_error().is_empty())
	effect.hit_count = 1
	effect.repeat_targets = true
	assert(not effect.validation_error().is_empty())
	effect.repeat_targets = false
	effect.kind = AbilityEffectDefinition.Kind.HEAL
	assert(not effect.validation_error().is_empty())


func _check_area_animation() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("burolom"))
	var monsters: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton"), MonsterCatalog.get_monster("hunter"), MonsterCatalog.get_monster("skeleton")]
	var combat := CombatSession.for_encounter(monsters, hero, 734, [hero])
	assert(combat != null)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	view._create_impact_layer()
	assert(view._impact_animators.has("hero") and view._impact_animators.has("enemy_3"))
	var animator := view._impact_animators["hero"] as BattleFigureAnimator
	var starting_hp: Dictionary = {}
	for id in ["enemy", "enemy_support", "enemy_3"]:
		starting_hp[id] = combat.battle_state.get_participant(id).health
	var sequence: Array[Dictionary] = [{"type": "action_start", "actor_id": "hero", "ability_id": ABILITY_ID}]
	for id in ["enemy_support", "enemy", "enemy_3"]:
		sequence.append({"type": "attack", "actor_id": "hero", "target_id": id, "ability_id": ABILITY_ID,
			"damage": 1, "hp_damage": 1, "hp_after": int(starting_hp[id]) - 1, "hp_max": int(starting_hp[id])})
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_clash_animation(sequence)
	var saw_windup := false
	var saw_strike := false
	var contacted := false
	for step in range(160):
		view._playback.custom_step(0.035)
		if animator.state == BattleFigureAnimator.WIND_UP:
			saw_windup = true
			assert(animator.current_pose == animator.profile.ability_poses[ABILITY_ID].wind_up)
		if animator.state == BattleFigureAnimator.STRIKE:
			saw_strike = true
			assert(animator.current_pose == animator.profile.ability_poses[ABILITY_ID].strike)
		if int(view._extra_enemy_hp.get("enemy_support", 0)) == int(starting_hp["enemy_support"]) - 1:
			contacted = true
			assert(view._visible_enemy_hp == int(starting_hp["enemy"]) - 1)
			assert(int(view._extra_enemy_hp["enemy_3"]) == int(starting_hp["enemy_3"]) - 1)
			break
	assert(saw_windup and saw_strike and contacted)
	view._playback.custom_step(10.0)
	assert(animator.state == BattleFigureAnimator.IDLE)
	view._clear_impact_layer()
	view.queue_free()
	await process_frame
