extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var env := BattleEnvironment.new()
	root.add_child(env)
	env.set_ambient_motion_enabled(false)
	var crypt := env.profile
	assert(env._wave_materials.size() == 4)
	var phases: Array[float] = []
	for layer in crypt.layers:
		if layer.wave_amplitude.is_zero_approx():
			continue
		var image := env.layer_slot(layer.layer_id).get_child(0) as MeshInstance2D
		assert(image != null and image.texture == layer.texture)
		var material := image.material as ShaderMaterial
		assert(material.get_shader_parameter("pin_top"))
		assert(material.get_shader_parameter("amplitude") == Vector2.ZERO)
		assert(not phases.has(layer.wave_phase))
		phases.append(layer.wave_phase)
		var arrays := image.mesh.surface_get_arrays(0)
		assert(arrays[Mesh.ARRAY_VERTEX].size() > 4)
		assert(arrays[Mesh.ARRAY_TEX_UV][0] == Vector2.ZERO)
	assert(env.layer_slot("curtain_left").get_parent() == env.layer_content(BattleEnvironmentLayer.LayerPlane.FOREGROUND))
	var background := env.layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	var source: BattleEnvironmentLight
	for child in background.get_children():
		if child is BattleEnvironmentLight:
			source = child
			break
	assert(source != null)
	for dimensions in [Vector2(1600, 900), Vector2(800, 600), Vector2(600, 900)]:
		env.size = dimensions
		env.set_stage_rect(Rect2(Vector2.ZERO, dimensions * Vector2(1, 0.7)))
		env.set_camera_motion(Vector2.ZERO)
		var rest := env.image_rect()
		var layout := env.layout_image_rect()
		env.set_camera_motion(Vector2(10, 4), 1.03)
		assert(env.image_rect(BattleEnvironmentLayer.LayerPlane.FOREGROUND).size.x > env.image_rect().size.x)
		assert(env.layout_image_rect() == layout)
		assert(source.global_position.is_equal_approx(env.normalized_to_local(crypt.anchors[source._profile.anchor_id])))
		var point := Vector2(0.4, crypt.ground_line)
		var floor := env._fog_layers[2]
		var plane := floor._profile.plane
		env.disperse_fog(env.normalized_to_local(point, plane), 1.0)
		assert(floor._fog_material.get_shader_parameter("dispersion_center").is_equal_approx(point))
		for offset in [Vector2(2000, -2000), Vector2(-2000, 2000), Vector2.ZERO]:
			env.set_camera_motion(offset)
			for p in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
				assert(env.image_rect(p).grow(0.01).encloses(env.stage_rect()))
		assert(env.image_rect().is_equal_approx(rest))
	env.set_ambient_motion_enabled(true)
	for i in env._wave_materials.size():
		assert(env._wave_materials[i].get_shader_parameter("amplitude") == env._wave_amplitudes[i])
	env.set_camera_motion(Vector2.ZERO)
	var idle_rects: Array[Rect2] = []
	for plane in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
		idle_rects.append(env.image_rect(plane))
	await create_timer(0.25).timeout
	assert(not env.is_processing())
	for plane in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
		assert(env.image_rect(plane).is_equal_approx(idle_rects[plane]))
	env.size = Vector2(1600, 900)
	env.set_stage_rect(Rect2(0, 0, 1600, 630))
	var before: Array[Rect2] = []
	for plane in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
		before.append(env.image_rect(plane))
	var shake := Vector2(10, 4)
	env.set_camera_motion(shake)
	for plane in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
		var shift := env.image_rect(plane).position - before[plane].position
		assert(shift.is_equal_approx(shake * crypt.parallax_depths[plane]))
		assert(shift.length() <= shake.length() * 0.6)
	env.set_camera_motion(Vector2.ZERO)
	for plane in [BattleEnvironmentLayer.LayerPlane.BACKGROUND, BattleEnvironmentLayer.LayerPlane.FLOOR, BattleEnvironmentLayer.LayerPlane.FOREGROUND]:
		assert(env.image_rect(plane).is_equal_approx(before[plane]))
	var alternate := BattleEnvironmentProfile.new()
	alternate.environment_id = "static_arena"
	alternate.background = crypt.background
	env.set_profile(alternate)
	assert(env._wave_materials.is_empty() and not env.is_processing())
	var static_rect := env.image_rect()
	env.set_camera_motion(Vector2(100, 100), 1.2)
	assert(env.image_rect() == static_rect)
	env.free()
	quit()
