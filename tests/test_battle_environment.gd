extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var crypt := BattleEnvironmentCatalog.get_profile()
	assert(crypt.environment_id == "crypt")
	assert(crypt.is_valid() and BattleEnvironmentCatalog.list_ids().has(crypt.environment_id))
	assert(BattleEnvironmentCatalog.get_profile("unknown") == crypt)
	assert(BattleEnvironmentCatalog.get_profile("../crypt") == crypt)
	var environment := BattleEnvironment.new()
	root.add_child(environment)
	environment.size = Vector2(1200, 800)
	var stage := Rect2(10, 20, 1100, 580)
	environment.set_stage_rect(stage)
	assert(environment.image_rect().grow(0.01).encloses(stage))
	var anchor := Vector2(0.223, 0.18)
	assert(environment.local_to_normalized(environment.normalized_to_local(anchor)).is_equal_approx(anchor))
	var source_size := crypt.background.get_size()
	assert(is_equal_approx(environment.image_rect().size.x / environment.image_rect().size.y, source_size.x / source_size.y))
	var alternate := BattleEnvironmentProfile.new()
	alternate.environment_id = "alternate"
	var image := Image.create(320, 240, false, Image.FORMAT_RGBA8)
	image.fill(Color.DARK_SLATE_BLUE)
	alternate.background = ImageTexture.create_from_image(image)
	var custom := ColorRect.new()
	var packed := PackedScene.new()
	assert(packed.pack(custom) == OK)
	custom.free()
	alternate.environment_scene = packed
	for plane in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
		var layer := BattleEnvironmentLayer.new()
		layer.plane = plane
		layer.bounds = Rect2(anchor, Vector2(0.2, 0.3))
		layer.scene = packed
		alternate.layers.append(layer)
	var old_background := environment.layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	environment.set_profile(alternate)
	assert(old_background.get_parent().get_parent() == null)
	await process_frame
	assert(not is_instance_valid(old_background))
	for dimensions in [Vector2(1280, 800), Vector2(800, 600), Vector2(1600, 900), Vector2(600, 900)]:
		environment.size = dimensions
		environment.set_stage_rect(Rect2(Vector2.ZERO, dimensions * Vector2(1, 0.68)))
		var fitted := environment.image_rect()
		assert(fitted.grow(0.01).encloses(environment.stage_rect()))
		assert(is_equal_approx(fitted.size.x / fitted.size.y, 4.0 / 3.0))
		for plane in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
			var content := environment.layer_content(plane)
			var slot := content.get_child(content.get_child_count() - 1) as Control
			assert(slot.position.is_equal_approx(anchor * alternate.background.get_size()))
			assert(slot.global_position.is_equal_approx(environment.normalized_to_local(anchor)))
			assert((slot.get_child(0) as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE)
			assert((content.get_parent() as Control).clip_contents)
	environment.set_profile(null)
	assert(environment.profile == crypt)
	environment.free()
	await _check_battle()
	quit()


func _check_battle() -> void:
	var heroes: Array[HeroState] = []
	var enemies: Array[MonsterDefinition] = []
	for i in range(4):
		heroes.append(HeroState.new(HeroCatalog.get_hero("volcha")))
		enemies.append(MonsterCatalog.get_monster("skeleton"))
	var combat := CombatSession.for_encounter(enemies, heroes[0], 778, heroes)
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	view.set_environment_id("unknown")
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, heroes[0])
	view._is_playing_back = true
	await process_frame
	await process_frame
	var state := view.current_battle_state()
	var rng_state := state.rng.state
	var event_count := state.events.size()
	var health := state.get_participant("hero").health
	for dimensions in [Vector2(1280, 800), Vector2(800, 600), Vector2(1600, 900)]:
		view.size = dimensions
		await process_frame
		await process_frame
		var env := view._environment
		assert(env.profile.environment_id == "crypt")
		assert(env.image_rect().grow(0.01).encloses(env.stage_rect()))
		var bottom := view.get_node("OuterMargin/Main/BottomPanel") as Control
		assert(is_equal_approx(env.stage_rect().end.y, bottom.global_position.y - view.global_position.y))
		assert(view.get_node("OuterMargin").z_index == BattleEnvironment.DrawOrder.HUD)
		var ground := env.normalized_to_local(Vector2(0.5, env.profile.ground_line)).y
		var portrait := view._hero_portrait
		var feet := portrait.global_position.y - view.global_position.y + portrait.size.y * BattleFigureLayout.GROUND_POINT.y
		assert(feet <= ground + 1.0 or view._ground_spacers[0].visible == false)
		if dimensions == Vector2(1280, 800):
			assert(absf(feet - ground) < 2.0)
		assert(view.get_global_rect().grow(1.0).encloses(view._enemy_health_meter.get_global_rect()))
		assert(portrait.z_index + view.get_node("OuterMargin").z_index == BattleEnvironment.DrawOrder.FIGURES)
		view._create_impact_layer()
		assert(view._impact_layer.z_index == BattleEnvironment.DrawOrder.FIGURES)
		assert(view._impact_portraits["hero"].global_position.is_equal_approx(portrait.global_position))
		view._clear_impact_layer()
	view.set_environment_id("missing")
	assert(state.rng.state == rng_state and state.events.size() == event_count and state.get_participant("hero").health == health)
	view.queue_free()
	await process_frame
