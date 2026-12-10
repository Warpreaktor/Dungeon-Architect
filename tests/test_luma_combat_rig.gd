extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
		await _check_battle(dimensions)
	print("Luma combat rig: idle, planted feet, staff grip and pose switching OK")
	quit()


func _check_battle(dimensions: Vector2) -> void:
	var definition := HeroCatalog.get_hero("luma")
	var profile := definition.combat_visual_profile
	var hero := HeroState.new(definition)
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero, null, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = dimensions
	view.begin(combat, hero)
	await process_frame
	await process_frame
	var portrait := view._hero_portrait
	var viewport := portrait.get_node("CombatIdleViewport") as SubViewport
	var player := BattleFigureLayout.idle_rig_player(portrait)
	assert(player != null and player.is_playing() and player.assigned_animation == &"idle")
	var skeleton := player.get_parent().get_node("Skeleton2D") as Skeleton2D
	var clip := player.get_animation(&"idle")
	assert(clip.loop_mode == Animation.LOOP_LINEAR)
	assert(skeleton.get_bone_count() == 30)
	for index in clip.get_track_count():
		assert(clip.track_get_key_value(index, 0) == clip.track_get_key_value(index, clip.track_get_key_count(index) - 1))
	var near_foot := skeleton.find_child("LeftBoot", true, false) as Bone2D
	var far_foot := skeleton.find_child("RightBoot", true, false) as Bone2D
	var chest := skeleton.find_child("Chest", true, false) as Bone2D
	var head := skeleton.find_child("Head", true, false) as Bone2D
	var wing := skeleton.find_child("WingLeft", true, false) as Bone2D
	var hand := skeleton.find_child("Grip", true, false) as Bone2D
	var staff := skeleton.find_child("Staff", true, false) as Bone2D
	assert(staff.get_parent() == hand)
	player.seek(0.0, true)
	var feet := [near_foot.global_transform, far_foot.global_transform]
	var grip := hand.global_transform.affine_inverse() * staff.global_transform
	var chest_start := chest.position
	var head_start := head.rotation
	var wing_start := wing.rotation
	var staff_start := staff.global_transform
	var antenna_left := skeleton.find_child("AntennaLeft", true, false) as Bone2D
	var antenna_right := skeleton.find_child("AntennaRight", true, false) as Bone2D
	var wing_right := skeleton.find_child("WingRight", true, false) as Bone2D
	var charm := skeleton.find_child("Charm", true, false) as Bone2D
	var moving_bones: Array[Bone2D] = [antenna_left, antenna_right, wing_right, charm]
	var start_rotations: Array[float] = []
	for bone in moving_bones:
		start_rotations.append(bone.rotation)
	var moved := [false, false, false, false, false, false, false, false]
	for index in range(49):
		player.seek(clip.length * index / 48.0, true)
		assert(near_foot.global_transform.is_equal_approx(feet[0]))
		assert(far_foot.global_transform.is_equal_approx(feet[1]))
		var current_grip := hand.global_transform.affine_inverse() * staff.global_transform
		assert(current_grip.origin.distance_to(grip.origin) < 0.001)
		assert(current_grip.x.distance_to(grip.x) < 0.001 and current_grip.y.distance_to(grip.y) < 0.001)
		moved[0] = moved[0] or not chest.position.is_equal_approx(chest_start)
		moved[1] = moved[1] or not is_equal_approx(head.rotation, head_start)
		moved[2] = moved[2] or not is_equal_approx(wing.rotation, wing_start)
		moved[3] = moved[3] or not staff.global_transform.is_equal_approx(staff_start)
		for bone_index in moving_bones.size():
			moved[4 + bone_index] = moved[4 + bone_index] or not is_equal_approx(moving_bones[bone_index].rotation, start_rotations[bone_index])
	assert(not moved.has(false))
	var state := view.current_battle_state()
	var snapshot := [state.rng.state, state.events.size(), state.get_hero().health]
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["hero"]
	for pose_name in [&"wind_up", &"strike", &"hurt"]:
		animator.set_pose(pose_name)
		assert(animator._pose_sprite.texture == profile.resolve_pose(pose_name).texture)
		assert(not player.is_playing())
		animator.reset()
		assert(player.is_playing() and player.assigned_animation == &"idle")
		assert(not animator._pose_sprite.visible)
	assert(snapshot == [state.rng.state, state.events.size(), state.get_hero().health])
	view._clear_impact_layer()
	view._set_combat_figure(portrait, profile, false)
	assert(portrait.flip_h and portrait.get_node("CombatIdleViewport") == viewport)
	view.queue_free()
	await process_frame
