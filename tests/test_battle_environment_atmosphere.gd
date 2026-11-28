extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var env := BattleEnvironment.new()
	root.add_child(env)
	env.set_ambient_motion_enabled(false)
	var crypt := env.profile
	assert(crypt.fog_layers.size() == 4)
	assert(crypt.ambient_particles.size() == 2)
	assert(env._fog_layers.size() == crypt.fog_layers.size())
	var drifts: Array[Vector2] = []
	var noise: Texture2D = null
	for i in env._fog_layers.size():
		var fog := env._fog_layers[i]
		var config := crypt.fog_layers[i]
		assert(fog.get_parent() == env.layer_content(config.plane))
		assert(fog.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(not drifts.has(config.drift))
		drifts.append(config.drift)
		assert(fog._fog_material.get_shader_parameter("density") == config.density)
		assert(fog._fog_material.get_shader_parameter("drift") == config.drift)
		var texture := fog._fog_material.get_shader_parameter("noise_map") as Texture2D
		assert(texture != null and texture.get_width() == 256)
		if noise == null:
			noise = texture
		assert(texture == noise)
	for config in crypt.ambient_particles:
		var emitter := env.layer_content(config.plane).get_node(config.layer_id) as BattleEnvironmentParticles
		assert(emitter.emitting and emitter.amount == config.amount and emitter.local_coords)
		assert(emitter.position.is_equal_approx(config.bounds.get_center() * crypt.background.get_size()))
	for dimensions in [Vector2(1280, 800), Vector2(800, 600), Vector2(600, 900)]:
		env.size = dimensions
		env.set_stage_rect(Rect2(Vector2.ZERO, dimensions * Vector2(1, 0.7)))
		for fog in env._fog_layers:
			assert(fog.global_position.is_equal_approx(env.normalized_to_local(fog._profile.bounds.position, fog._profile.plane)))
			assert(fog.get_global_rect().size.is_equal_approx(fog._profile.bounds.size * env.image_rect(fog._profile.plane).size))
			assert(fog.get_parent().get_parent().z_index < BattleEnvironment.DrawOrder.HUD)
	var floor := env._fog_layers[2]
	var point := Vector2(0.4, crypt.ground_line)
	env.disperse_fog(env.normalized_to_local(point, floor._profile.plane), 1.0)
	assert(floor._fog_material.get_shader_parameter("dispersion_center").is_equal_approx(point))
	assert(floor._dispersion_tween.is_valid())
	floor._dispersion_tween.pause()
	floor._dispersion_tween.custom_step(floor._profile.dispersion_rise)
	assert(floor._dispersion > 0.4)
	env.disperse_fog(env.normalized_to_local(Vector2(0.6, crypt.ground_line), floor._profile.plane), 1.0)
	assert(floor._dispersion_tween.is_valid())
	floor._dispersion_tween.pause()
	floor._dispersion_tween.custom_step(floor._profile.dispersion_rise + floor._profile.dispersion_recovery + 0.08)
	assert(is_zero_approx(floor._dispersion))
	env.disperse_fog(env.normalized_to_local(point, floor._profile.plane), 1.0)
	env.reset_fog_dispersion()
	assert(floor._dispersion_tween == null and is_zero_approx(floor._dispersion))
	env.disperse_fog(env.normalized_to_local(point, floor._profile.plane), 1.0)
	var active_tween := floor._dispersion_tween
	var alternate := BattleEnvironmentProfile.new()
	alternate.environment_id = "empty_atmosphere"
	alternate.background = crypt.background
	env.set_profile(alternate)
	assert(env._fog_layers.is_empty() and not active_tween.is_valid())
	await process_frame
	assert(not is_instance_valid(floor))
	assert(env.layer_content(BattleEnvironmentLayer.LayerPlane.FLOOR).get_child_count() == 0)
	assert(env.layer_content(BattleEnvironmentLayer.LayerPlane.FOREGROUND).get_child_count() == 0)
	env.set_profile(crypt)
	assert(env._fog_layers.size() == crypt.fog_layers.size())
	env.free()
	quit()
