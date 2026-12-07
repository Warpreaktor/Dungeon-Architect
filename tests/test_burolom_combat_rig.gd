extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
		await _check_battle(dimensions)
	print("Burolom combat rig: idle loop, drill swing attack, planted feet, grip and pose switching OK")
	quit()


func _check_battle(dimensions: Vector2) -> void:
	var definition := HeroCatalog.get_hero("burolom")
	var profile := definition.combat_visual_profile
	assert(profile.idle_rig != null)
	var hero := HeroState.new(definition)
	var enemy := MonsterCatalog.get_monster("skeleton")
	var combat := CombatSession.new(enemy, hero, null, 4277)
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
	var skeleton := player.get_parent().get_node("Skeleton2D") as Skeleton2D
	assert(player.assigned_animation == &"idle" and player.is_playing())
	var clip := player.get_animation(&"idle")
	assert(clip.loop_mode == Animation.LOOP_LINEAR)
	for index in clip.get_track_count():
		assert(clip.track_get_key_value(index, 0) == clip.track_get_key_value(index, clip.track_get_key_count(index) - 1))
	var near_boot := skeleton.find_child("NearBoot", true, false) as Bone2D
	var far_boot := skeleton.find_child("FarBoot", true, false) as Bone2D
	var chest := skeleton.find_child("Chest", true, false) as Bone2D
	var head := skeleton.find_child("Head", true, false) as Bone2D
	var lantern := skeleton.find_child("BackLantern", true, false) as Bone2D
	var drill := skeleton.find_child("Drill", true, false) as Bone2D
	var grip := skeleton.find_child("GripHand", true, false) as Bone2D
	var support := skeleton.find_child("SupportHand", true, false) as Bone2D
	var auger := skeleton.find_child("Auger", true, false) as Bone2D
	assert(drill.get_parent() == grip and support.get_parent() == drill and auger.get_parent() == drill)
	player.seek(0.0, true)
	var feet := [near_boot.global_position, far_boot.global_position]
	var drill_rest := grip.global_transform.affine_inverse() * drill.global_transform
	var support_rest := drill.global_transform.affine_inverse() * support.global_transform
	var head_rest := head.rotation
	var lantern_rest := lantern.rotation
	var chest_rest := chest.position
	var head_moved := false
	var lantern_moved := false
	var chest_moved := false
	for index in range(49):
		player.seek(clip.length * index / 49.0, true)
		assert(near_boot.global_position.is_equal_approx(feet[0]))
		assert(far_boot.global_position.is_equal_approx(feet[1]))
		assert((grip.global_transform.affine_inverse() * drill.global_transform).is_equal_approx(drill_rest))
		assert((drill.global_transform.affine_inverse() * support.global_transform).is_equal_approx(support_rest))
		head_moved = head_moved or not is_equal_approx(head.rotation, head_rest)
		lantern_moved = lantern_moved or not is_equal_approx(lantern.rotation, lantern_rest)
		chest_moved = chest_moved or not chest.position.is_equal_approx(chest_rest)
	assert(head_moved and lantern_moved and chest_moved)
	var state := view.current_battle_state()
	var snapshot := [state.rng.state, state.events.size(), state.get_hero().health]
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["hero"]
	var wind_up_pose := profile.resolve_pose(&"wind_up")
	var strike_pose := profile.resolve_pose(&"strike")
	assert(player.has_animation(wind_up_pose.rig_animation))
	assert(player.has_animation(strike_pose.rig_animation))
	assert(player.has_animation(strike_pose.rig_miss_animation))
	var pelvis := skeleton.find_child("Pelvis", true, false) as Bone2D
	var wrist := skeleton.find_child("SupportWrist", true, false) as Marker2D
	var tip := skeleton.find_child("DrillTip", true, false) as Marker2D
	var ram_body := drill.get_node("RamBody") as Sprite2D
	var idle_body := drill.get_node("DrillBody") as Sprite2D
	var ram_arc := auger.get_node("RamArc") as Sprite2D
	assert(wrist != null and tip != null)
	var pelvis_rest := pelvis.position
	animator.set_pose(&"wind_up")
	assert(animator._pose_sprite.texture == viewport.get_texture())
	assert(player.assigned_animation == wind_up_pose.rig_animation and not player.is_playing())
	assert(ram_body.visible and not idle_body.visible and not ram_arc.visible)
	assert(pelvis.position.y > pelvis_rest.y + 100.0)
	assert(pelvis.position.x < pelvis_rest.x)
	assert(absf(drill.global_rotation) < 0.1)
	assert(support.position.y < 0.0)
	var loaded_tip := tip.global_position
	var loaded_feet := [near_boot.global_position, far_boot.global_position]
	animator.set_pose(&"strike")
	assert(animator._pose_sprite.texture == viewport.get_texture())
	assert(player.assigned_animation == strike_pose.rig_animation and not player.is_playing())
	assert(ram_body.visible and ram_arc.visible)
	assert(pelvis.position.x > pelvis_rest.x and chest.rotation > 0.3)
	assert(absf(drill.global_rotation) < 0.1)
	assert((tip.global_position.x - loaded_tip.x) / float(viewport.size.x) > 0.25)
	assert(near_boot.global_position.distance_to(loaded_feet[0]) < 0.5)
	assert(far_boot.global_position.distance_to(loaded_feet[1]) < 0.5)
	assert((tip.global_position / Vector2(viewport.size)).distance_to(strike_pose.contact_anchor) < 0.002)
	var strike_tip := tip.global_position
	animator.set_pose(&"strike", "", strike_pose.rig_miss_animation)
	assert(player.assigned_animation == strike_pose.rig_miss_animation and not player.is_playing())
	assert(tip.global_position.x < strike_tip.x)
	for animation in [strike_pose.rig_animation, strike_pose.rig_miss_animation]:
		player.play(animation)
		player.pause()
		var attack_clip := player.get_animation(animation)
		for index in range(221):
			player.seek(attack_clip.length * index / 220.0, true)
			assert(wrist.global_position.distance_to(support.global_position) < 1.0)
			assert((grip.global_transform.affine_inverse() * drill.global_transform).is_equal_approx(drill_rest))
			assert(absf(near_boot.global_position.y - feet[0].y) < 0.5)
			assert(absf(far_boot.global_position.y - feet[1].y) < 0.5)
			assert(absf(near_boot.global_rotation) < 0.002 and absf(far_boot.global_rotation) < 0.002)
		assert(not ram_body.visible and idle_body.visible and not ram_arc.visible)
		assert(pelvis.position.is_equal_approx(pelvis_rest))
		assert(near_boot.global_position.distance_to(feet[0]) < 0.5)
		assert(far_boot.global_position.distance_to(feet[1]) < 0.5)
	# A cancelled attack must restore the ordinary idle grip and artwork.
	animator.set_pose(&"strike")
	animator.reset()
	assert(player.assigned_animation == &"idle" and player.is_playing())
	assert(not animator._pose_sprite.visible)
	assert(not ram_body.visible and idle_body.visible and not ram_arc.visible)
	assert(support.position.is_equal_approx(support_rest.origin))
	assert(pelvis.position.is_equal_approx(pelvis_rest))
	animator.set_pose(&"hurt")
	assert(animator._pose_sprite.texture == profile.resolve_pose(&"hurt").texture)
	assert(not player.is_playing())
	animator.reset()
	assert(player.assigned_animation == &"idle" and player.is_playing())
	assert(not animator._pose_sprite.visible)
	assert(snapshot == [state.rng.state, state.events.size(), state.get_hero().health])
	view._clear_impact_layer()
	view._set_combat_figure(portrait, profile, false)
	assert(portrait.flip_h and portrait.get_node("CombatIdleViewport") == viewport)
	view.queue_free()
	await process_frame
