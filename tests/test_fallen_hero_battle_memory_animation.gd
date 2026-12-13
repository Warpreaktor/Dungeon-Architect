extends SceneTree

const ID := "fallen_hero_battle_memory"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var heroes: Array[HeroState] = []
	for id in ["varg", "petushan", "burolom"]:
		heroes.append(HeroState.new(HeroCatalog.get_hero(id)))
	var monsters: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton"), MonsterCatalog.get_monster("fallen_hero"), MonsterCatalog.get_monster("skeleton")]
	var combat := CombatSession.for_encounter(monsters, heroes[0], 7331, heroes)
	assert(combat != null)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, heroes[0])
	await process_frame
	await process_frame
	view._create_impact_layer()
	var actor_id := BattleState.SUPPORT_ENEMY_ID
	var actor: BattleFigureAnimator = view._impact_animators[actor_id]
	for pose_name in [&"wind_up", &"strike"]:
		var pose := actor.profile.resolve_pose(pose_name, ID)
		assert(pose != null and pose.has_scene_layout())
		assert(pose.texture.resource_path == "res://assets/combat_poses/fallen_hero/battle_memory/battle_memory_%s.png" % pose_name)
		assert(pose.ground_anchor.x >= 0.0 and pose.ground_anchor.x <= 1.0)
		assert(pose.ground_anchor.y >= 0.0 and pose.ground_anchor.y <= 1.0)
	var strike := actor.profile.resolve_pose(&"strike", ID)
	assert(strike.embedded_slash and strike.has_contact_anchor())
	var sequence: Array[Dictionary] = [{"type": "action_start", "actor_id": actor_id, "ability_id": ID}]
	var allies: Array[String] = ["enemy", "enemy_3"]
	var opponents: Array[String] = ["hero_2", "hero", "hero_3"]
	for id in opponents + allies:
		var participant := combat.battle_state.get_participant(id)
		sequence.append({"type": "attack", "actor_id": actor_id, "target_id": id, "ability_id": ID,
			"sweep_source_side": allies.has(id), "damage": 1, "hp_damage": 1,
			"hp_after": participant.health - 1, "hp_max": participant.max_health})
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_clash_animation(sequence)
	var saw_source_hits := false
	var saw_target_hits := false
	for step in range(240):
		view._playback.custom_step(0.01)
		if view._attack_numbers.has("enemy") and not view._attack_numbers.has("hero_2"):
			assert(actor.state == BattleFigureAnimator.STRIKE)
			assert(view._attack_numbers.has("enemy_3"))
			assert(not view._attack_numbers.has("hero") and not view._attack_numbers.has("hero_3"))
			saw_source_hits = true
		if view._attack_numbers.has("hero_2"):
			assert(saw_source_hits)
			assert(view._attack_numbers.has("hero") and view._attack_numbers.has("hero_3"))
			saw_target_hits = true
			break
	assert(saw_source_hits and saw_target_hits)
	view._playback.custom_step(10.0)
	for id in opponents + allies + [actor_id]:
		var animator: BattleFigureAnimator = view._impact_animators[id]
		assert(animator.figure.position.is_equal_approx(animator.home))
		assert(animator.state == BattleFigureAnimator.IDLE)
	view._clear_impact_layer()
	view.queue_free()
	await process_frame
	print("Battle memory animation: source-side hits, target-side hits, all figures return OK")
	quit()
