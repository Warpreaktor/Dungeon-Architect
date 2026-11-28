extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var environment := BattleEnvironment.new()
	root.add_child(environment)
	var crypt := environment.profile
	assert(crypt.lights.size() == 2)
	var background := environment.layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	var sources: Array[BattleEnvironmentLight] = []
	var occluders: Array[LightOccluder2D] = []
	for child in background.get_children():
		if child is BattleEnvironmentLight:
			sources.append(child)
		elif child is LightOccluder2D:
			occluders.append(child)
	assert(sources.size() == crypt.lights.size())
	assert(occluders.size() == crypt.occluders.size())
	assert(sources[0]._flame_material != sources[1]._flame_material)
	assert(sources[0]._rng != sources[1]._rng)
	assert(sources[0]._light.texture == sources[1]._light.texture)
	assert(sources[0]._flame_material.get_shader_parameter("phase") != sources[1]._flame_material.get_shader_parameter("phase"))
	for i in sources.size():
		var source := sources[i]
		var light := crypt.lights[i]
		assert(source._light.range_item_cull_mask == BattleEnvironment.ENVIRONMENT_LIGHT_MASK)
		assert(source._light.range_item_cull_mask & 1 == 0)
		assert(source._light.shadow_enabled)
		assert(source._light.shadow_color.is_equal_approx(light.shadow_color))
		assert(is_equal_approx(source._light.shadow_filter_smooth, light.shadow_smooth))
		assert(source._flame.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(source._sparks.amount == light.spark_count)
		assert(source._tween.is_valid())
		assert(source.position.is_equal_approx(crypt.anchors[light.anchor_id] * crypt.background.get_size()))
	for dimensions in [Vector2(1280, 800), Vector2(800, 600), Vector2(1600, 900)]:
		environment.size = dimensions
		environment.set_stage_rect(Rect2(Vector2.ZERO, dimensions * Vector2(1.0, 0.7)))
		for i in sources.size():
			assert(sources[i].global_position.is_equal_approx(environment.normalized_to_local(crypt.anchors[crypt.lights[i].anchor_id])))
	var base_image := background.get_child(0) as TextureRect
	assert(base_image.light_mask == BattleEnvironment.ENVIRONMENT_LIGHT_MASK)
	assert(base_image.modulate.is_equal_approx(crypt.background_tint * crypt.ambient_tint))
	assert(base_image.texture is CanvasTexture)
	assert((base_image.texture as CanvasTexture).diffuse_texture == crypt.background)
	assert((base_image.texture as CanvasTexture).normal_texture == crypt.background_normal)
	var banner := environment.layer_slot("banner_left").get_child(0) as MeshInstance2D
	assert(banner.light_mask == base_image.light_mask)
	for occluder in occluders:
		assert(occluder.occluder_light_mask == BattleEnvironment.ENVIRONMENT_LIGHT_MASK)
		assert(occluder.occluder != null)
		assert(occluder.occluder.polygon.size() >= 4)
	await create_timer(0.6).timeout
	for i in sources.size():
		var source := sources[i]
		var light := crypt.lights[i]
		assert(source._flicker >= 1.0 - light.flicker_strength - 0.001)
		assert(source._flicker <= 1.0 + light.flicker_strength + 0.001)
		assert(is_equal_approx(source._light.energy, light.energy * source._flicker))
		assert(is_equal_approx(source._flame.position.y + source._flame.size.y, 0.0))
	assert(not is_equal_approx(sources[0]._flicker, sources[1]._flicker))
	var tweens: Array[Tween] = [sources[0]._tween, sources[1]._tween]
	var alternate := BattleEnvironmentProfile.new()
	alternate.environment_id = "unlit"
	alternate.background = crypt.background
	environment.set_profile(alternate)
	for tween in tweens:
		assert(not tween.is_valid())
	await process_frame
	for source in sources:
		assert(not is_instance_valid(source))
	assert(environment.layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND).get_child_count() == 1)
	var crystal := BattleEnvironmentLightProfile.new()
	crystal.anchor_id = "crystal"
	crystal.flame_size = Vector2.ZERO
	crystal.light_color = Color.CYAN
	crystal.flicker_strength = 0.0
	var missing := BattleEnvironmentLightProfile.new()
	missing.anchor_id = "missing"
	var custom := BattleEnvironmentProfile.new()
	custom.environment_id = "crystal_arena"
	custom.background = crypt.background
	custom.anchors = {"crystal": Vector2(0.5, 0.4)}
	custom.lights = [crystal, missing]
	environment.set_profile(custom)
	background = environment.layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	assert(background.get_child_count() == 2)
	var crystal_source := background.get_child(1) as BattleEnvironmentLight
	assert(crystal_source._light.color == Color.CYAN)
	assert(crystal_source._flame == null and crystal_source._sparks == null and crystal_source._tween == null)
	environment.free()
	quit()
