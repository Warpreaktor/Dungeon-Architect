extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _expect_phases(animator: BattleFigureAnimator, ability_id: String, phases: Array[StringName]) -> void:
	var profile: CombatVisualProfile = animator.profile
	assert(profile != null)
	for phase in phases:
		var pose: CombatVisualPose = profile.resolve_pose(phase, ability_id)
		assert(pose != null and pose.texture != null and pose != profile.idle)
		animator.set_pose(phase, ability_id)
		assert(animator.is_rendering_pose(pose))
	animator.reset()


func _run() -> void:
	var boss: MonsterDefinition = MonsterCatalog.get_monster("rabbit_symbiont")
	assert(boss != null and boss.battle_bond != null)
	var bond: BattleBondDefinition = boss.battle_bond
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var combat := CombatSession.new(boss, hero, null, 4276)
	var state: BattleState = combat.battle_state
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == boss.combat_visual_profile)
	assert(BattleFigureLayout.idle_rig_player(view._enemy_portrait) != null)
	view._create_impact_layer()
	var mounted: BattleFigureAnimator = view._impact_animators[state.bond_guardian_id]
	assert(mounted.profile == boss.combat_visual_profile)
	assert(mounted == view._impact_animators[state.bond_commander_id])
	_expect_phases(mounted, bond.command_ability_id, [&"wind_up", &"strike"])
	_expect_phases(mounted, bond.heal_ability_id, [&"wind_up", &"strike"])
	_expect_phases(mounted, bond.mounted_attack_ability_id, [&"wind_up", &"strike"])
	_expect_phases(mounted, "basic_strike", [&"wind_up", &"strike"])
	_expect_phases(mounted, bond.split_ability_id, [&"wind_up"])
	_expect_phases(mounted, bond.rejoin_ability_id, [&"strike"])
	view._clear_impact_layer()
	state._bond_change_form(false)
	view._sync_enemy_formation()
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == MonsterCatalog.get_monster(bond.companion_monster_id).combat_visual_profile)
	var rabbit_card: BattleSupportEnemyView = view._extra_enemy_views[state.bond_commander_id]
	assert(BattleFigureLayout.combat_profile(rabbit_card.portrait_node()) == bond.commander_separated_visual)
	assert(BattleFigureLayout.idle_rig_player(view._enemy_portrait) != null)
	assert(BattleFigureLayout.idle_rig_player(rabbit_card.portrait_node()) != null)
	view._create_impact_layer()
	var cadaver: BattleFigureAnimator = view._impact_animators[state.bond_guardian_id]
	var rabbit: BattleFigureAnimator = view._impact_animators[state.bond_commander_id]
	assert(cadaver != rabbit)
	_expect_phases(cadaver, bond.mounted_attack_ability_id, [&"wind_up", &"strike"])
	_expect_phases(cadaver, "basic_strike", [&"wind_up", &"strike"])
	_expect_phases(cadaver, bond.protect_ability_id, [&"wind_up", &"strike"])
	_expect_phases(rabbit, bond.command_ability_id, [&"wind_up", &"strike"])
	_expect_phases(rabbit, bond.ranged_ability_id, [&"wind_up", &"strike"])
	_expect_phases(rabbit, bond.rejoin_ability_id, [&"wind_up"])
	_expect_phases(rabbit, bond.split_ability_id, [&"strike"])
	var projectile: BattleBeamVisual = rabbit.profile.resolve_beam_visual(bond.ranged_ability_id)
	assert(projectile != null and projectile.texture != null and projectile.projectile_turns != 0.0)
	cadaver.strike(view._impact_animators[state.hero_id], {"type": "counter", "ability_id": bond.protect_ability_id}, 1.0)
	var counter_pose: CombatVisualPose = cadaver.profile.ability_poses[bond.protect_ability_id].counter_strike
	assert(counter_pose != null and cadaver.is_rendering_pose(counter_pose))
	cadaver.reset()
	cadaver.set_status_poses({bond.protect_ability_id: true})
	var guard_pose: CombatVisualPose = cadaver.profile.resolve_status_pose(cadaver.active_status_poses)
	assert(guard_pose != null and guard_pose.rig_scene != null)
	assert(cadaver.is_rendering_pose(guard_pose))
	assert(cadaver._status_player != null and cadaver._status_player.is_playing())
	assert(cadaver._status_player.has_animation(&"guard"))
	cadaver.update_status_pose(bond.protect_ability_id, false)
	assert(cadaver.state == &"idle")
	view._clear_impact_layer()
	view.queue_free()
	await process_frame
	print("Rabbit boss combat visuals: mounted, solo, transitions, axe, guard and counter OK")
	quit()
