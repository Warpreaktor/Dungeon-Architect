extends SceneTree


func _fighter(id: String, team: String, agility: int) -> BattleParticipant:
	var actor := BattleParticipant.new()
	actor.participant_id = id
	actor.team_id = team
	actor.max_health = 1000
	actor.health = 1000
	actor.max_energy = 100
	actor.resource_amounts["energy"] = 100
	actor.agility = agility
	if id == "hero":
		actor.personal_ability_ids = ["volcha_strike_and_rebound", "basic_strike"]
		actor.action_chain = ["volcha_strike_and_rebound"]
	else:
		actor.personal_ability_ids = ["basic_strike"]
		actor.action_chain = ["basic_strike"]
	return actor


func _exercise(acts_first: bool) -> void:
	var battle := BattleState.new()
	battle.rng.seed = 193
	battle.party_hero_ids = ["hero", "hero_2"]
	battle.participants["hero"] = _fighter("hero", "heroes", 30 if acts_first else 1)
	battle.participants["hero_2"] = _fighter("hero_2", "heroes", 10)
	battle.participants["enemy"] = _fighter("enemy", "enemies", 5 if acts_first else 20)
	assert(battle.start_round_combat().get("success", false))
	var varg: BattleParticipant = battle.get_participant("hero")
	var baseline: int = varg.dodge_percent()
	var varg_acted_in_first_round: bool = false
	var varg_started_second_round: bool = false
	for round_index in range(2):
		var acted: Array[String] = []
		for turn_index in range(3):
			var event_start: int = battle.events.size()
			var actor_id: String = battle.prepare_next_round()
			assert(not acted.has(actor_id) and not actor_id.is_empty())
			assert(battle.round_number == round_index + 1)
			if round_index == 0:
				assert(varg.statuses.has("volcha_rebound_dodge") == varg_acted_in_first_round)
			else:
				if actor_id == "hero":
					varg_started_second_round = true
					assert(not varg.statuses.has("volcha_rebound_dodge"))
					assert(varg.dodge_percent() == baseline)
					var expired_events: Array = battle.events.slice(event_start)
					assert(expired_events.any(func(event: Dictionary) -> bool:
						return event.get("type", "") == "status_removed" and event.get("status_id", "") == "volcha_rebound_dodge" and event.get("actor_id", "") == "hero"))
				else:
					assert(varg.statuses.has("volcha_rebound_dodge") == (not varg_started_second_round))
			var ability_id: String = "volcha_strike_and_rebound" if actor_id == "hero" and round_index == 0 else "basic_strike"
			var target_id: String = "enemy" if actor_id in battle.hero_ids() else "hero_2"
			var result: Dictionary = battle.run_round_turn(target_id, ability_id if actor_id in battle.hero_ids() else "")
			assert(bool(result.get("success", false)))
			acted.append(actor_id)
			if round_index == 0 and actor_id == "hero":
				varg_acted_in_first_round = true
				assert(varg.statuses.has("volcha_rebound_dodge"))
				assert(varg.statuses["volcha_rebound_dodge"].get("ability_id", "") == "volcha_strike_and_rebound")
				assert(varg.dodge_percent() == baseline + 15)
			if round_index == 0:
				assert(varg.statuses.has("volcha_rebound_dodge") == varg_acted_in_first_round)
			if round_index == 1:
				assert(varg.statuses.has("volcha_rebound_dodge") == (not varg_started_second_round))
			assert(bool(result.get("round_finished", false)) == (turn_index == 2))
		assert(acted.size() == 3)
	assert(varg_started_second_round)
	assert(varg.dodge_percent() == baseline)


func _four_fighter_round() -> void:
	var battle := BattleState.new()
	battle.rng.seed = 193
	battle.party_hero_ids = ["hero", "hero_2"]
	battle.participants["hero"] = _fighter("hero", "heroes", 20)
	battle.participants["hero_2"] = _fighter("hero_2", "heroes", 30)
	battle.participants["enemy"] = _fighter("enemy", "enemies", 5)
	battle.participants["enemy_2"] = _fighter("enemy_2", "enemies", 10)
	assert(battle.start_round_combat().get("success", false))
	var expected_order: Array[String] = ["hero_2", "hero", "enemy_2", "enemy"]
	var varg: BattleParticipant = battle.get_participant("hero")
	var ghost: BattleParticipant = battle.get_participant("enemy_2")
	var baseline: int = varg.dodge_percent()
	for round_number in range(1, 3):
		for turn_index in range(4):
			var actor_id: String = battle.prepare_next_round()
			assert(actor_id == expected_order[turn_index])
			assert(battle.round_number == round_number)
			var active_stance: bool = varg.statuses.has("volcha_rebound_dodge")
			if round_number == 1:
				assert(active_stance == (turn_index > 1))
			else:
				assert(active_stance == (turn_index == 0))
			assert(varg.dodge_percent() == baseline + (15 if active_stance else 0))
			if round_number == 1 and turn_index == 2:
				assert(ghost.statuses.has("volcha_rebound_dodge"))
			if round_number == 2 and turn_index == 2:
				assert(not ghost.statuses.has("volcha_rebound_dodge"))
			var ability_id: String = "volcha_strike_and_rebound" if actor_id == "hero" and round_number == 1 else "basic_strike"
			var target_id: String = "enemy" if actor_id in battle.hero_ids() else "hero_2"
			var result: Dictionary = battle.run_round_turn(target_id, ability_id if actor_id in battle.hero_ids() else "")
			assert(bool(result.get("success", false)))
			if round_number == 1 and turn_index == 0:
				var effect: AbilityEffectDefinition = AbilityCatalog.get_ability("volcha_strike_and_rebound").effects[1]
				ghost.apply_status(effect, battle.round_turn_count, "hero_2", battle.round_number)
			if round_number == 1 and turn_index >= 1:
				assert(varg.statuses.has("volcha_rebound_dodge"))
			assert(bool(result.get("round_finished", false)) == (turn_index == 3))
	assert(not varg.statuses.has("volcha_rebound_dodge"))


func _initialize() -> void:
	var ability: AbilityDefinition = AbilityCatalog.get_ability("volcha_strike_and_rebound")
	assert(ability != null)
	assert(ability.effects.size() == 2)
	assert(ability.effects[0].kind == AbilityEffectDefinition.Kind.DAMAGE)
	assert(ability.effects[1].effective_status_clock() == AbilityEffectDefinition.Clock.ROUND)
	assert(ability.effects[1].effective_status_modifier() == 15)
	assert(ability.effects[1].duration_ticks == 1)
	assert(ability.effects[1].status_duration_description().contains("снимается в начале хода носителя"))
	var profile: CombatVisualProfile = load("res://combat_visuals/varg.tres")
	assert(profile != null and profile.idle_rig != null)
	var rig := profile.idle_rig.instantiate() as CombatRigController
	assert(rig.rig_scenes.size() == 1)
	var stance := rig.rig_scenes[0].instantiate()
	var player: AnimationPlayer = stance.get_node("AnimationPlayer")
	assert(player.has_animation(&"rebound_idle"))
	stance.free()
	for state in [&"wind_up", &"strike"]:
		var pose := profile.resolve_pose(state, "volcha_strike_and_rebound")
		assert(pose.texture != null and pose.rig_animation.is_empty())
	assert(profile.ability_poses.has("volcha_strike_and_rebound"))
	assert(profile.resolve_status_pose({"volcha_rebound_dodge": {}}).rig_animation == &"rebound_idle")
	assert(profile.resolve_status_pose({}) == null)
	rig.free()
	_exercise(true)
	_exercise(false)
	_four_fighter_round()
	print("Varg rebound: expires at the start of next owner's round turn OK")
	quit()
