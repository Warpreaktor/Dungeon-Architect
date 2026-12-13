extends SceneTree

const Preview := preload("res://addons/combat_canvas_guides/pose_preview.gd")


func _initialize() -> void:
	call_deferred("_run")


func _fixture(width: int, height: int, scale: float, shift: Vector2 = Vector2.ZERO) -> CombatVisualPose:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(width / 10, height / 10, width * 8 / 10, height * 8 / 10), Color.WHITE)
	var scene_root := CombatPoseScene.new()
	var sprite := Sprite2D.new()
	sprite.name = "Artwork"
	sprite.texture = ImageTexture.create_from_image(image)
	sprite.centered = false
	sprite.scale = Vector2.ONE * scale * CombatPoseScene.REFERENCE_HEIGHT / float(height)
	sprite.position = -Vector2(width * 0.4, height * 0.95) * sprite.scale + shift
	scene_root.add_child(sprite)
	sprite.owner = scene_root
	for data in [["Ground", Vector2.ZERO], ["Hit", Vector2(200, -500)], ["Effect", Vector2(500, -400)], ["Contact", Vector2(600, -450)]]:
		var marker := Marker2D.new()
		marker.name = data[0]
		scene_root.add_child(marker)
		marker.owner = scene_root
		marker.unique_name_in_owner = true
		marker.position = data[1]
	var scene := PackedScene.new()
	assert(scene.pack(scene_root) == OK)
	scene_root.free()
	var pose := CombatVisualPose.new()
	pose.rig_scene = scene
	return pose


func _check_catalog() -> void:
	var checked := 0
	for file in DirAccess.get_files_at("res://combat_visuals"):
		if not file.ends_with(".tres"):
			continue
		var profile := load("res://combat_visuals/" + file) as CombatVisualProfile
		if profile == null:
			continue
		for entry in BattleRigCanvas.pose_entries(profile):
			var pose: CombatVisualPose = entry.pose
			var scene := BattleRigCanvas.entry_scene(profile, entry)
			assert(scene != null, "%s: %s" % [file, entry.label])
			if pose.has_scene_layout():
				assert(BattleRigCanvas.scene_guide(profile, scene.resource_path).get("scene_layout", false))
				assert(pose.rendered_size(100).x > 0.0)
				checked += 1
	assert(checked > 0)


func _run() -> void:
	_check_catalog()
	var profile := CombatVisualProfile.new()
	profile.idle = _fixture(80, 100, 1.0)
	profile.strike = _fixture(200, 100, 0.7, Vector2(75, 0))
	profile.display_scale = 0.9
	var pose := profile.strike
	assert(pose.has_scene_layout() and pose.has_contact_anchor())
	assert(pose.rendered_size(300).is_equal_approx(Vector2(420, 210)))
	var preview := Preview.new()
	root.add_child(preview)
	preview.size = Vector2(900, 400)
	preview.set_character(0, profile, {"label": "strike", "state": &"strike", "pose": pose})
	assert(preview._viewports[0] != null and preview._slots[0].texture == preview._viewports[0].get_texture())
	for side in [100.0, 250.0, 450.0]:
		var figure := TextureRect.new()
		root.add_child(figure)
		figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		figure.set_meta(&"combat_figure", true)
		figure.set_meta(&"combat_profile", profile)
		var atlas := BattleFigureLayout.idle_texture(profile)
		BattleFigureLayout.set_idle_rig(figure, profile, atlas)
		figure.texture = atlas
		figure.size = BattleFigureLayout.portrait_size(figure, side)
		assert(is_equal_approx(BattleFigureLayout.reference_height(figure, profile), BattleRigCanvas.preview_reference_height(profile, side)))
		for flip in [false, true]:
			figure.flip_h = flip
			var animator := BattleFigureAnimator.new(figure, profile)
			animator.set_pose(&"strike")
			assert(animator.is_rendering_pose(pose))
			assert(animator._pose_sprite.size.is_equal_approx(BattleRigCanvas.preview_size(profile, pose, side)))
			assert((animator._pose_sprite.position + CombatVisualPose.point_offset(pose.ground_anchor, animator._pose_sprite.size, flip)).is_equal_approx(animator.ground))
			animator.dispose()
		figure.queue_free()
		await process_frame
	preview.queue_free()
	await process_frame
	print("Combat pose scenes: OK")
	quit()
