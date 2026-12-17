extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var enemies: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton"), MonsterCatalog.get_monster("skeleton")]
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(CombatSession.for_encounter(enemies, hero, 334, [hero]), hero)
	view._is_playing_back = true
	await process_frame
	await process_frame
	var shadows := view._figure_shadows
	assert(shadows.get_parent() == view._environment.floor_clip())
	assert(shadows.get_parent().clip_contents)
	assert(shadows.light_mask == 0)
	assert(shadows.samples().size() == 3)
	var original_ground := _ground(shadows, view._hero_portrait)
	var profile: CombatVisualProfile = view._figure_profiles[view._hero_portrait]
	var rect := BattleFigureLayout.visual_rect(view._hero_portrait)
	var expected := view._hero_portrait.get_global_transform() * (rect.position + CombatVisualPose.point_offset(profile.idle.ground_anchor, rect.size, view._hero_portrait.flip_h))
	assert(original_ground.is_equal_approx(expected))
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["hero"]
	assert(shadows.samples().size() == 3)
	assert(_ground(shadows, animator.figure).is_equal_approx(original_ground))
	animator.set_pose(BattleFigureAnimator.WIND_UP)
	assert(_ground(shadows, animator.figure).is_equal_approx(original_ground))
	animator.set_pose(BattleFigureAnimator.STRIKE)
	animator.figure.scale *= 1.03
	assert(_ground(shadows, animator.figure).is_equal_approx(original_ground))
	var destination := animator.home + Vector2(75, 12)
	animator._approach_with_lift(0.5, animator.home, destination, 50.0)
	var sample := _sample(shadows, animator.figure)
	assert(sample.elevation > 0.0)
	assert(shadows.to_global(sample.ground).is_equal_approx(original_ground + Vector2(37.5, 6)))
	animator._approach_with_lift(1.0, animator.home, destination, 50.0)
	assert(is_zero_approx(animator.visual_lift))
	assert(_ground(shadows, animator.figure).is_equal_approx(original_ground + Vector2(75, 12)))
	animator.reset()
	assert(_ground(shadows, animator.figure).is_equal_approx(original_ground))
	var target: BattleFigureAnimator = view._impact_animators["enemy"]
	var target_ground := _ground(shadows, target.figure)
	var tween := view.create_tween()
	tween.pause()
	animator.queue_attack(tween, target, {"dodged": true}, destination, animator.home,
		0.1, 0.2, 0.1, 0.2, 0.06, 1.03, func() -> void: pass,
		0.09, 0.0, Callable(), Callable(), 0.12, 0.2)
	tween.custom_step(0.2)
	assert(animator.visual_lift > 0.0)
	assert(_sample(shadows, animator.figure).elevation > 0.0)
	assert(_ground(shadows, animator.figure).is_equal_approx(original_ground.lerp(original_ground + Vector2(75, 12), 0.5)))
	tween.custom_step(0.15)
	assert(is_zero_approx(animator.visual_lift))
	assert(not _ground(shadows, target.figure).is_equal_approx(target_ground))
	tween.custom_step(1.0)
	assert(_ground(shadows, animator.figure).is_equal_approx(original_ground))
	assert(_ground(shadows, target.figure).is_equal_approx(target_ground))
	view._impact_animators["alias"] = animator
	assert(shadows.samples().size() == 3)
	view._impact_animators.erase("alias")
	view._clear_impact_layer()
	assert(shadows.samples().size() == 3)
	assert(_ground(shadows, view._hero_portrait).is_equal_approx(original_ground))
	for dimensions in [Vector2(800, 600), Vector2(1600, 900)]:
		view.size = dimensions
		await process_frame
		await process_frame
		assert(shadows.samples().size() == 3)
		var idle_rect := BattleFigureLayout.visual_rect(view._hero_portrait)
		var point := idle_rect.position + CombatVisualPose.point_offset(profile.idle.ground_anchor, idle_rect.size, view._hero_portrait.flip_h)
		assert(_ground(shadows, view._hero_portrait).is_equal_approx(view._hero_portrait.get_global_transform() * point))
	var ghost := load("res://combat_visuals/monsters/lost_spirit/lost_spirit.tres") as CombatVisualProfile
	var figure := TextureRect.new()
	figure.texture = BattleFigureLayout.idle_texture(ghost)
	figure.set_meta(&"combat_figure", true)
	figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	figure.size = Vector2(220, 220)
	figure.position = Vector2(100, 100)
	figure.flip_h = true
	view.add_child(figure)
	view._figure_profiles[figure] = ghost
	var floating := _sample(shadows, figure)
	assert(is_equal_approx(floating.elevation, ghost.shadow_hover_fraction) and floating.elevation > 0.0)
	var ghost_rect := BattleFigureLayout.visual_rect(figure)
	var ghost_anchor := figure.get_global_transform() * (ghost_rect.position + CombatVisualPose.point_offset(ghost.idle.ground_anchor, ghost_rect.size, true))
	assert(_ground(shadows, figure).is_equal_approx(ghost_anchor + Vector2(0, floating.height * ghost.shadow_hover_fraction)))
	view._figure_profiles.erase(figure)
	figure.free()
	var alternative := BattleEnvironmentProfile.new()
	alternative.environment_id = "no_shadows"
	alternative.background = view._environment.profile.background
	view._environment.set_profile(alternative)
	view._layout_environment()
	await process_frame
	assert(not is_instance_valid(shadows))
	view.set_environment_id("crypt")
	await process_frame
	assert(is_instance_valid(view._figure_shadows))
	assert(view._figure_shadows.samples().size() == 3)
	view.queue_free()
	await process_frame
	print("Battle figure shadows OK")
	quit()


func _sample(layer: BattleFigureShadows, figure: TextureRect) -> Dictionary:
	for sample in layer.samples():
		if sample.figure == figure:
			return sample
	assert(false, "Missing shadow")
	return {}


func _ground(layer: BattleFigureShadows, figure: TextureRect) -> Vector2:
	return layer.to_global(_sample(layer, figure).ground)
