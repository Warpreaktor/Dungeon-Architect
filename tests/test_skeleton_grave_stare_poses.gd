extends SceneTree

const ID := "skeleton_grave_stare"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var enemy := MonsterCatalog.get_monster("skeleton")
	var monsters: Array[MonsterDefinition] = [enemy]
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(CombatSession.for_encounter(monsters, hero, 4277, [hero]), hero)
	await process_frame
	await process_frame
	var state := view.current_battle_state()
	view._create_impact_layer()
	var actor: BattleFigureAnimator = view._impact_animators["enemy"]
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.display_name == "Могильный взор")
	assert(ability.damage_delivery == AbilityDefinition.DamageDelivery.MAGIC)
	assert(actor.profile != null and actor.profile.beam_visual == null)
	var poses: CombatVisualPoseSet = actor.profile.ability_poses[ID]
	assert(poses != null and poses.wind_up.texture != null and poses.strike.texture != null)
	assert(poses.wind_up.rig_animation.is_empty() and poses.strike.rig_animation.is_empty())
	assert(not poses.strike.has_contact_anchor())
	var player := BattleFigureLayout.rig_playback(view._enemy_portrait) as CombatRigController
	assert(not player.has_animation(&"grave_stare") and not player.has_animation(&"grave_stare_miss"))
	for pose in [poses.wind_up, poses.strike]:
		assert(pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
	var snapshot := [state.rng.state, state.events.size(), state.get_hero().current_energy(), state.get_hero().health]
	for miss in [false, true]:
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_status_attempt({"type":"status_attempt", "actor_id":"enemy", "target_id":"hero", "ability_id":ID, "dodged":miss})
		var saw_windup := false
		var saw_strike := false
		for i in range(400):
			view._playback.custom_step(0.005)
			assert(actor.figure.position.is_equal_approx(actor.home))
			if actor.state == BattleFigureAnimator.WIND_UP:
				saw_windup = true
				assert(actor._pose_sprite.texture == poses.wind_up.texture)
			elif actor.state == BattleFigureAnimator.STRIKE:
				saw_strike = true
				assert(actor._pose_sprite.texture == poses.strike.texture)
		assert(saw_windup and saw_strike and actor.state == BattleFigureAnimator.IDLE)
		assert(player.assigned_animation == &"idle" and player.is_playing())
	view._cancel_playback()
	assert(snapshot == [state.rng.state, state.events.size(), state.get_hero().current_energy(), state.get_hero().health])
	view.queue_free()
	await process_frame
	print("Grave stare: static poses and stationary hit/miss OK")
	quit()
