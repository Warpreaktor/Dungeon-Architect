extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition: HeroDefinition = HeroCatalog.get_hero("luma")
	var profile: CombatVisualProfile = definition.combat_visual_profile
	assert(profile != null and profile.faces_right and profile.beam_visual.texture != null)
	var config: BattleBeamVisual = profile.beam_visual
	assert(config.motion == BattleBeamVisual.Motion.PROJECTILE and config.magic_only)
	assert(not config.applies_to(AbilityCatalog.get_ability("basic_strike")))
	var star_spear_profile: CombatVisualPoseSet = profile.ability_poses.get("luma_star_spear")
	assert(star_spear_profile != null and star_spear_profile.wind_up.texture != null and star_spear_profile.strike.texture != null)
	assert(profile.resolve_beam_visual("luma_star_spear") != null and profile.resolve_beam_visual("luma_star_spear") != config)
	assert(profile.resolve_pose(&"wind_up", "luma_star_spear").texture == star_spear_profile.wind_up.texture)
	assert(profile.resolve_pose(&"strike", "luma_star_spear").texture == star_spear_profile.strike.texture)
	var textures: Array[Texture2D] = []
	for pose_name in [&"idle", &"wind_up", &"strike", &"hurt"]:
		var pose: CombatVisualPose = profile.resolve_pose(pose_name)
		assert(pose != null and pose.texture != null)
		assert(pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
		assert(pose.texture != definition.portrait and not textures.has(pose.texture))
		textures.append(pose.texture)
	for viewport_size in [Vector2(1280, 800), Vector2(720, 480)]:
		var hero := HeroState.new(definition)
		var companion := HeroState.new(HeroCatalog.get_hero("petushan"))
		var monsters: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton"), MonsterCatalog.get_monster("hunter")]
		var view: BattleView = load("res://scenes/battle_view.tscn").instantiate()
		root.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		view.size = viewport_size
		view.begin(CombatSession.for_encounter(monsters, hero, 125, [hero, companion]), hero)
		view._is_playing_back = true
		await process_frame
		await process_frame
		view._create_impact_layer()
		var state: BattleState = view.current_battle_state()
		var before: Array = [state.rng.state, state.get_hero().health, state.get_enemy().health]
		for target_id in state.enemy_ids():
			for outcome in [{"hp_damage": 2}, {"hp_damage": 0, "block_absorbed": 2}, {"hp_damage": 0, "dodged": true}]:
				var event: Dictionary = {"type": "attack", "actor_id": "hero", "target_id": target_id, "ability_id": "luma_wandering_spark", "damage": 2}
				event.merge(outcome, true)
				var actor: BattleFigureAnimator = view._impact_animators["hero"]
				var target: BattleFigureAnimator = view._impact_animators[target_id]
				view._playback = view.create_tween()
				view._playback.pause()
				view._queue_single_attack(event)
				view._playback.custom_step(view.melee_choreography.windup_seconds * 0.5)
				assert(actor.state == BattleFigureAnimator.WIND_UP and actor.figure.position == actor.home)
				view._playback.custom_step(view.melee_choreography.windup_seconds * 0.5 + profile.beam_visual.travel_seconds * 0.5)
				assert(is_instance_valid(actor._beam) and actor.state == BattleFigureAnimator.STRIKE)
				assert(target.state == BattleFigureAnimator.IDLE and view._active_impact_effect == null)
				var projectile: Sprite2D = actor._beam
				var start: Vector2 = actor.visible_point(profile.strike.effect_anchor)
				assert(actor._beam_origin.is_equal_approx(start))
				assert(projectile.position.distance_to(start.lerp(actor._beam_destination, 0.5)) < 1.0)
				assert(is_equal_approx(projectile.scale.x, projectile.scale.y))
				assert(projectile.offset.is_equal_approx(-config.texture.get_size() * config.projectile_anchor))
				var original_scale: Vector2 = projectile.scale
				for i in range(100):
					if is_instance_valid(view._active_impact_effect):
						break
					view._playback.custom_step(0.005)
				assert(is_instance_valid(view._active_impact_effect))
				assert(not view._active_impact_effect.show_slash)
				assert(actor.figure.position == actor.home)
				assert(target.state == (BattleFigureAnimator.HURT if BattleFigureAnimator.receives_hurt(event) else BattleFigureAnimator.IDLE))
				var beam: Sprite2D = actor._beam
				var actual_end: Vector2 = beam.position
				assert(beam.scale.is_equal_approx(original_scale) and not beam.visible)
				var anchor: Vector2 = target.current_pose.hit_anchor if target.current_pose != null else Vector2(0.5, 0.5)
				var expected_end: Vector2 = target.visible_point(anchor)
				if BattleImpactProfile.is_miss(event):
					expected_end.y -= target.figure.size.y * profile.beam_visual.miss_offset_fraction
				assert(actual_end.distance_to(expected_end) < 1.0)
				view._playback.custom_step(10.0)
				assert(actor.state == BattleFigureAnimator.IDLE and target.state == BattleFigureAnimator.IDLE)
				assert(actor._beam == null and not beam.visible)
				assert(actor.figure.position == actor.home and target.figure.position == target.home)
				await process_frame
		assert(state.rng.state == before[0] and state.get_hero().health == before[1] and state.get_enemy().health == before[2])
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type": "attack", "actor_id": "hero", "target_id": "enemy", "ability_id": "luma_wandering_spark", "hp_damage": 1})
		view._playback.custom_step(view.melee_choreography.windup_seconds + profile.beam_visual.travel_seconds * 0.5)
		var actor: BattleFigureAnimator = view._impact_animators["hero"]
		assert(is_instance_valid(actor._beam))
		view._cancel_playback()
		assert(actor._beam == null and view._impact_layer == null)
		view.queue_free()
		await process_frame
	_check_reverse(profile)
	await process_frame
	print("Luma projectile choreography passed")
	quit()


func _check_reverse(profile: CombatVisualProfile) -> void:
	var layer := Node2D.new()
	root.add_child(layer)
	var figure := TextureRect.new()
	figure.texture = BattleFigureLayout.idle_texture(profile)
	figure.set_meta(&"combat_figure", true)
	figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	figure.flip_h = true
	figure.size = Vector2(280, 280)
	figure.position = Vector2(600, 0)
	layer.add_child(figure)
	var target_figure := TextureRect.new()
	target_figure.size = Vector2(200, 200)
	layer.add_child(target_figure)
	var actor := BattleFigureAnimator.new(figure, profile)
	var target := BattleFigureAnimator.new(target_figure)
	var config: BattleBeamVisual = profile.resolve_beam_visual("luma_star_spear")
	actor._start_beam(target, {"ability_id": "luma_star_spear", "hp_damage": 1}, config)
	var strike_pose: CombatVisualPose = profile.resolve_pose(&"strike", "luma_star_spear")
	assert(actor._beam.position.is_equal_approx(actor.visible_point(strike_pose.effect_anchor)))
	assert(actor._pose_sprite.flip_h and cos(actor._beam.rotation) < 0.0)
	actor._advance_beam(1.0)
	assert(actor._beam.position.is_equal_approx(target.visible_point(Vector2(0.5, 0.5))))
	actor.reset()
	assert(actor._beam == null)
	layer.queue_free()
