extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var crypt := BattleEnvironmentCatalog.get_profile("crypt")
	assert(crypt.background_normal != null)
	assert(crypt.occluders.size() >= 5)
	var environment := BattleEnvironment.new()
	root.add_child(environment)
	environment.size = Vector2(1280, 720)
	environment.set_stage_rect(Rect2(Vector2.ZERO, Vector2(1280, 520)))
	await process_frame
	var background := environment.layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	var base := background.get_child(0) as TextureRect
	assert(base.texture is CanvasTexture)
	assert((base.texture as CanvasTexture).diffuse_texture == crypt.background)
	assert((base.texture as CanvasTexture).normal_texture == crypt.background_normal)
	var light_count := 0
	var occluder_count := 0
	for child in background.get_children():
		if child is BattleEnvironmentLight:
			light_count += 1
			assert(child._light.shadow_enabled)
			assert(child._light.shadow_filter_smooth > 0.0)
		elif child is LightOccluder2D:
			occluder_count += 1
			assert(child.occluder_light_mask == BattleEnvironment.ENVIRONMENT_LIGHT_MASK)
			assert(child.occluder != null)
			assert(child.occluder.closed)
			assert(child.occluder.polygon.size() >= 4)
	assert(light_count == crypt.lights.size())
	assert(occluder_count == crypt.occluders.size())
	environment.free()
	quit()
