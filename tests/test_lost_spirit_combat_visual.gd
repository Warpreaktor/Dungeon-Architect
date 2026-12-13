extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var spirit: MonsterDefinition = MonsterCatalog.get_monster("lost_spirit")
	var profile: CombatVisualProfile = spirit.combat_visual_profile
	var ability_id := spirit.basic_ability_id
	assert(ability_id == "lost_spirit_energy_beam")
	assert(spirit.personal_ability_ids.has(ability_id) and not spirit.personal_ability_ids.has("basic_strike"))
	var ability := AbilityCatalog.get_ability(ability_id)
	assert(ability != null and ability.display_name == "Энергетический луч")
	var original := AbilityCatalog.get_ability("basic_strike")
	assert(ability.damage_delivery == original.damage_delivery and ability.damage_source == original.damage_source)
	assert(ability.effects[0].amount == original.effects[0].amount and ability.resource_costs == original.resource_costs)
	assert(profile != null and profile.faces_right and profile.beam_visual == null)
	var beam := profile.resolve_beam_visual(ability_id)
	assert(beam != null and beam.texture != null)
	assert(profile.resolve_beam_visual("guard") == null and profile.resolve_beam_visual("basic_strike") == null)
	assert(profile.resolve_beam_visual("future_ability") == null)
	for pose_name in [&"wind_up", &"strike", &"recovery"]:
		assert(profile.resolve_pose(pose_name, "future_ability") == profile.resolve_pose(&"idle"))
		assert(profile.resolve_pose(pose_name, ability_id) != profile.resolve_pose(&"idle"))
	for pose_name in [&"wind_up", &"strike"]:
		assert(profile.resolve_pose(pose_name, ability_id).rig_scene.resource_path == "res://scenes/characters/lost_spirit/combat/energy_beam/%s.tscn" % pose_name)
	for pose_name in [&"idle", &"wind_up", &"strike", &"hurt", &"recovery"]:
		var pose: CombatVisualPose = profile.resolve_pose(pose_name, ability_id)
		assert(pose != null and pose.texture != null)
		assert(pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
	for viewport_size in [Vector2(1280, 800), Vector2(720, 480)]:
		var hero := HeroState.new(HeroCatalog.get_hero("varg"))
		var companion := HeroState.new(HeroCatalog.get_hero("petushan"))
		var monsters: Array[MonsterDefinition] = [spirit, spirit]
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
		for target_id in ["hero", "hero_2"]:
			for outcome in [{"hp_damage": 2}, {"hp_damage": 0, "block_absorbed": 2}, {"hp_damage": 0, "dodged": true}]:
				var event: Dictionary = {"type": "attack", "actor_id": "enemy", "target_id": target_id, "ability_id": ability_id, "damage": 2}
				event.merge(outcome, true)
				var actor: BattleFigureAnimator = view._impact_animators["enemy"]
				var target: BattleFigureAnimator = view._impact_animators[target_id]
				view._playback = view.create_tween()
				view._playback.pause()
				view._queue_single_attack(event)
				view._playback.custom_step(view.melee_choreography.windup_seconds * 0.5)
				assert(actor.state == BattleFigureAnimator.WIND_UP and actor.figure.position == actor.home)
				view._playback.custom_step(view.melee_choreography.windup_seconds * 0.5 + beam.travel_seconds * 0.5)
				assert(is_instance_valid(actor._beam) and actor.state == BattleFigureAnimator.STRIKE)
				assert(target.state == BattleFigureAnimator.IDLE and view._active_impact_effect == null)
				for i in range(100):
					if is_instance_valid(view._active_impact_effect):
						break
					view._playback.custom_step(0.005)
				assert(is_instance_valid(view._active_impact_effect))
				assert(not view._active_impact_effect.show_slash)
				assert(actor.figure.position == actor.home)
				assert(target.state == (BattleFigureAnimator.HURT if BattleFigureAnimator.receives_hurt(event) else BattleFigureAnimator.IDLE))
				var beam_sprite: Sprite2D = actor._beam
				var actual_end: Vector2 = beam_sprite.position + Vector2(beam_sprite.texture.get_width() * beam_sprite.scale.x, 0.0).rotated(beam_sprite.rotation)
				var anchor: Vector2 = target.current_pose.hit_anchor if target.current_pose != null else Vector2(0.5, 0.5)
				var expected_end: Vector2 = target.visible_point(anchor)
				if BattleImpactProfile.is_miss(event):
					expected_end.y -= target.figure.size.y * beam.miss_offset_fraction
				assert(actual_end.distance_to(expected_end) < 1.0)
				view._playback.custom_step(10.0)
				assert(actor.state == BattleFigureAnimator.IDLE and target.state == BattleFigureAnimator.IDLE)
				assert(actor._beam == null and not beam_sprite.visible)
				assert(actor.figure.position == actor.home and target.figure.position == target.home)
				await process_frame
		assert(state.rng.state == before[0] and state.get_hero().health == before[1] and state.get_enemy().health == before[2])
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type": "attack", "actor_id": "enemy", "target_id": "hero", "ability_id": ability_id, "hp_damage": 1})
		view._playback.custom_step(view.melee_choreography.windup_seconds + beam.travel_seconds * 0.5)
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		assert(is_instance_valid(actor._beam))
		view._cancel_playback()
		assert(actor._beam == null and view._impact_layer == null)
		view.queue_free()
		await process_frame
	print("Lost spirit beam choreography passed")
	quit()
