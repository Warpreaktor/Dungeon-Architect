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
	environment.set_ambient_motion_enabled(false)
	environment.size = Vector2(1200, 800)
	var stage := Rect2(10, 20, 1100, 580)
	environment.set_stage_rect(stage)
	assert(environment.image_rect().grow(0.01).encloses(stage))
	var anchor := Vector2(0.223, 0.18)
	assert(environment.local_to_normalized(environment.normalized_to_local(anchor)).is_equal_approx(anchor))
	var source_size := crypt.background.get_size()
	_check_crypt_layers(environment, crypt)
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
	assert(environment.layer_slot("torch_left") == null)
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
	_check_crypt_layers(environment, crypt)
	environment.free()
	await _check_battle()
	quit()


func _check_crypt_layers(environment: BattleEnvironment, crypt: BattleEnvironmentProfile) -> void:
	var source_size := crypt.background.get_size()
	var source_bounds := Rect2(Vector2.ZERO, Vector2.ONE)
	assert(crypt.background.resource_path.ends_with("/crypt_base.png"))
	assert(crypt.background_normal != null)
	assert(crypt.occluders.size() >= 5)
	assert(source_size == load("res://assets/battle_environments/crypt.png").get_size())
	assert(crypt.layers.size() == 6)
	var ids: Array[String] = []
	for layer in crypt.layers:
		assert(not ids.has(layer.layer_id))
		ids.append(layer.layer_id)
		assert(source_bounds.grow(0.00001).encloses(layer.bounds))
		assert(layer.texture.get_size().is_equal_approx(layer.bounds.size * source_size))
		assert(layer.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
		var slot := environment.layer_slot(layer.layer_id)
		assert(is_instance_valid(slot))
		assert(slot.position.is_equal_approx(layer.bounds.position * source_size))
		assert(slot.size.is_equal_approx(layer.texture.get_size()))
		assert(slot.global_position.is_equal_approx(environment.normalized_to_local(layer.bounds.position, layer.plane)))
		assert(slot.get_parent() == environment.layer_content(layer.plane))
		var slot_texture := slot.get_child(0).texture as Texture2D
		if layer.normal_map != null:
			assert(slot_texture is CanvasTexture)
			assert((slot_texture as CanvasTexture).diffuse_texture == layer.texture)
		else:
			assert(slot_texture == layer.texture)
		var anchor_id := layer.layer_id + ("_flame" if layer.layer_id.begins_with("torch") else "_pin")
		assert(crypt.anchors.has(anchor_id))
		assert(layer.bounds.grow(0.00001).has_point(crypt.anchors[anchor_id]))
		assert(environment.local_to_normalized(environment.normalized_to_local(crypt.anchors[anchor_id])).is_equal_approx(crypt.anchors[anchor_id]))
	var background := environment.layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	var occluders := 0
	for child in background.get_children():
		if child is LightOccluder2D:
			occluders += 1
	assert(occluders == crypt.occluders.size())


func _check_battle() -> void:
	var heroes: Array[HeroState] = []
	var enemies: Array[MonsterDefinition] = []
	for i in range(4):
		heroes.append(HeroState.new(HeroCatalog.get_hero("varg")))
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
		env.set_ambient_motion_enabled(false)
		assert(env.profile.environment_id == "crypt")
		_check_crypt_layers(env, env.profile)
		assert(env.image_rect().grow(0.01).encloses(env.stage_rect()))
		var bottom := view.get_node("OuterMargin/Main/BottomPanel") as Control
		assert(is_equal_approx(env.stage_rect().end.y, bottom.global_position.y - view.global_position.y))
		assert(view.get_node("OuterMargin").z_index == BattleEnvironment.DrawOrder.HUD)
		var ground := env.layout_image_rect().position.y + env.layout_image_rect().size.y * env.profile.ground_line
		var portrait := view._hero_portrait
		var front := view._portrait_for_id(state.hero_ids()[-1])
		var feet := front.global_position.y - view.global_position.y + BattleFigureLayout.ground_point(front).y
		assert(feet <= ground + 1.0 or view._ground_spacers[0].visible == false)
		assert(portrait.global_position.y < front.global_position.y)
		if dimensions == Vector2(1280, 800) and feet < ground - 2.0:
			var field_budget := view._available_figure_height()
			var margin: MarginContainer = view.get_node("OuterMargin/Main/Battlefield/HeroSide/HeroParty/HeroCard/HeroMargin")
			var slot_height := (portrait.get_parent() as BattleFigureSlot).custom_minimum_size.y
			var free_height := maxf(0.0, field_budget - slot_height - view._party_bar_height_limit(field_budget) - margin.get_theme_constant("margin_top") - margin.get_theme_constant("margin_bottom"))
			var spacer := view._ground_spacers[0]
			var shift := spacer.custom_minimum_size.y + (spacer.get_parent() as VBoxContainer).get_theme_constant("separation") if spacer.visible else 0.0
			assert(free_height - shift < 2.0)
		assert(view.get_global_rect().grow(1.0).encloses(view._enemy_health_meter.get_global_rect()))
		assert(portrait.z_index + view.get_node("OuterMargin").z_index == BattleEnvironment.DrawOrder.FIGURES)
		view._create_impact_layer()
		assert(view._impact_layer.z_index == BattleEnvironment.DrawOrder.FIGURES)
		assert(view._impact_portraits["hero"].global_position.is_equal_approx(portrait.global_position))
		var before := env.image_rect()
		var hud_position := bottom.global_position
		view._impact_shake = Vector2(8.0, 3.0)
		view._fit_impact_layer()
		assert(not env.image_rect().is_equal_approx(before))
		assert(bottom.global_position.is_equal_approx(hud_position))
		view._clear_impact_layer()
		assert(env.image_rect().is_equal_approx(before))
	view.set_environment_id("missing")
	assert(state.rng.state == rng_state and state.events.size() == event_count and state.get_participant("hero").health == health)
	view.queue_free()
	await process_frame
