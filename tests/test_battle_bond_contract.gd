extends SceneTree


func _initialize() -> void:
	var boss: MonsterDefinition = MonsterCatalog.get_monster("rabbit_symbiont")
	assert(boss.battle_bond != null)
	var bond: BattleBondDefinition = boss.battle_bond
	var session := CombatSession.new(boss, HeroState.new())
	var state: BattleState = session.battle_state
	var guardian: BattleParticipant = state.get_enemy()
	var commander: BattleParticipant = state.get_participant(state.support_enemy_id)
	assert(guardian.definition_id == bond.companion_monster_id)
	assert(commander.definition_id == boss.monster_id)
	assert(state.bond_mounted)
	assert(state.visible_enemy_ids() == [guardian.participant_id])
	assert(not commander.is_targetable)
	assert(guardian.is_alive() and commander.is_alive())

	assert(not bool(state.execute_ability(commander.participant_id, state.hero_id, bond.ranged_ability_id).get("success")))
	var accuracy_before: int = guardian.accuracy_bonus
	assert(bool(state.execute_ability(commander.participant_id, state.hero_id, bond.command_ability_id).get("success")))
	assert(state.bond_marked_target_id == state.hero_id)
	assert(state.get_hero().statuses.has(bond.marked_status_id))
	assert(guardian.accuracy_bonus == accuracy_before)
	assert(bool(state.execute_ability(commander.participant_id, state.hero_id, bond.command_ability_id).get("success")))
	assert(state.bond_marked_target_id == state.hero_id)
	assert(state.get_hero().statuses.has(bond.marked_status_id))
	assert(guardian.accuracy_bonus == accuracy_before)

	var initial_health: int = commander.health
	var initial_cursor: int = commander.action_cursor
	assert(bool(state.execute_ability(commander.participant_id, commander.participant_id, bond.split_ability_id).get("success")))
	assert(not state.bond_mounted)
	assert(commander.is_targetable)
	assert(state.visible_enemy_ids() == [guardian.participant_id, commander.participant_id])
	assert(commander.action_chain.has(bond.ranged_ability_id))
	assert(commander.action_chain.has(bond.rejoin_ability_id))
	assert(not commander.action_chain.has(bond.heal_ability_id))
	assert(commander.health == initial_health and commander.action_cursor == initial_cursor)
	assert(commander.action_chain.has(bond.command_ability_id))
	var solo_visual := bond.commander_separated_visual
	var mounted_visual := boss.combat_visual_profile
	for phase in [&"wind_up", &"strike"]:
		var solo_pose := solo_visual.resolve_pose(phase, bond.command_ability_id)
		assert(solo_pose != null and solo_pose.texture != null)
		assert(solo_pose != solo_visual.idle)
		assert(solo_pose.texture != mounted_visual.resolve_pose(phase, bond.command_ability_id).texture)
	state._bond_clear_mark()
	var solo_command := state.execute_ability(commander.participant_id, state.hero_id, bond.command_ability_id)
	assert(bool(solo_command.get("success")))
	assert(not state.bond_mounted)
	assert(state.bond_marked_target_id == state.hero_id)
	assert(state.get_hero().statuses.has(bond.marked_status_id))
	assert(solo_command.get("events", []).any(func(e: Dictionary) -> bool: return e.get("type") == "status_applied" and e.get("status_id") == bond.marked_status_id))

	var axe_ability := AbilityCatalog.get_ability(bond.ranged_ability_id)
	assert(axe_ability.damage_delivery == AbilityDefinition.DamageDelivery.RANGED)
	var axe_poses: CombatVisualPoseSet = solo_visual.ability_poses[bond.ranged_ability_id]
	assert(axe_poses.wind_up.texture != null and axe_poses.strike.texture != null)
	assert(axe_poses.beam_visual.applies_to(axe_ability))
	assert(axe_poses.beam_visual.motion == BattleBeamVisual.Motion.PROJECTILE)
	assert(axe_poses.beam_visual.projectile_turns != 0.0)
	var axe_attack := state.execute_ability(commander.participant_id, state.hero_id, bond.ranged_ability_id)
	assert(bool(axe_attack.get("success")))
	assert(not state.bond_mounted)

	var rejoin_wind := solo_visual.resolve_pose(&"wind_up", bond.rejoin_ability_id)
	var rejoin_strike := mounted_visual.resolve_pose(&"strike", bond.rejoin_ability_id)
	assert(rejoin_wind != solo_visual.idle and rejoin_wind.texture != null)
	assert(rejoin_strike != mounted_visual.idle and rejoin_strike.texture != null)
	var rejoin := state.execute_ability(commander.participant_id, commander.participant_id, bond.rejoin_ability_id)
	assert(bool(rejoin.get("success")))
	assert(rejoin.get("events", []).any(func(e: Dictionary) -> bool: return e.get("type") == "bond_form_changed" and bool(e.get("mounted"))))
	assert(state.bond_marked_target_id == state.hero_id)
	assert(state.bond_mounted)
	assert(state.visible_enemy_ids() == [guardian.participant_id])
	assert(not commander.is_targetable)
	assert(commander.action_chain.has(bond.heal_ability_id))
	assert(commander.action_chain.has(bond.split_ability_id))
	assert(commander.health == initial_health and commander.action_cursor == initial_cursor)

	guardian.receive_damage(guardian.max_health / 4)
	var injured: int = guardian.health
	assert(bool(state.execute_ability(commander.participant_id, guardian.participant_id, bond.heal_ability_id).get("success")))
	assert(guardian.health > injured)
	assert(guardian.health <= guardian.max_health)

	assert(not bool(state.execute_ability(guardian.participant_id, guardian.participant_id, bond.protect_ability_id).get("success")))
	assert(bool(state.execute_ability(commander.participant_id, commander.participant_id, bond.split_ability_id).get("success")))
	var protect: Dictionary = state.execute_ability(guardian.participant_id, guardian.participant_id, bond.protect_ability_id)
	assert(bool(protect.get("success")))
	assert(state.intercept_targets.get(commander.participant_id, "") == guardian.participant_id)
	assert(guardian.statuses.has(bond.protect_ability_id))
	assert(protect.get("events", []).any(func(e: Dictionary) -> bool:
		return e.get("type") == "status_applied" and e.get("status_id") == bond.protect_ability_id))
	var hero: BattleParticipant = state.get_hero()
	hero.personal_ability_ids.append("basic_strike")
	var attack: Dictionary = state.execute_ability(hero.participant_id, commander.participant_id, "basic_strike")
	assert(bool(attack.get("success")))
	var attack_events: Array = attack.get("events", [])
	assert(attack_events.any(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "attack_intercepted"))
	assert(attack_events.any(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "counter" and str(e.get("ability_id", "")) == bond.protect_ability_id))
	assert(attack_events.any(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "status_removed" and str(e.get("status_id", "")) == bond.protect_ability_id))
	assert(not state.intercept_targets.has(commander.participant_id))
	assert(not guardian.statuses.has(bond.protect_ability_id))

	guardian.health = 0
	state.update_outcome()
	assert(commander.is_alive())
	assert(commander.is_targetable)
	assert(not state.is_victory)
	assert(not state.bond_mounted)
	assert(state.visible_enemy_ids() == [commander.participant_id])
	assert(state.bond_marked_target_id == state.hero_id)
	assert(not bool(state.execute_ability(commander.participant_id, commander.participant_id, bond.rejoin_ability_id).get("success")))
	commander.health = 0
	state.update_outcome()
	assert(state.is_victory)
	assert(state.bond_marked_target_id.is_empty())
	assert(not state.get_hero().statuses.has(bond.marked_status_id))
	quit()
