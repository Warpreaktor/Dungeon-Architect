extends SceneTree

const RigSpace := preload("res://addons/combat_canvas_guides/rig_space.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var checked := {}
	for path in BattleRigCanvas.profile_paths("res://combat_visuals"):
		var profile := load(path) as CombatVisualProfile
		if profile == null:
			continue
		for entry in BattleRigCanvas.pose_entries(profile):
			var scene := BattleRigCanvas.entry_scene(profile, entry)
			if scene == null or checked.has(scene):
				continue
			checked[scene] = true
			var guide := BattleRigCanvas.scene_guide(profile, scene.resource_path)
			assert(not guide.is_empty(), scene.resource_path)
			var rig := scene.instantiate() as Node2D
			root.add_child(rig)
			var space := RigSpace.new()
			var original := rig.transform
			space.attach(rig)
			space.configure(guide.ground, guide.body_height)
			var side := BattleRigCanvas.slot_side(guide.body_height)
			var frame := BattleRigCanvas.reference_frame(guide.ground, side)
			assert((rig.transform * frame).size.is_equal_approx(BattleRigCanvas.REFERENCE_CANVAS))
			assert((rig.transform * guide.ground).is_equal_approx(BattleRigCanvas.REFERENCE_GROUND))
			assert(is_equal_approx(rig.scale.x * side, BattleRigCanvas.REFERENCE_SLOT))
			rig.propagate_notification(Node.NOTIFICATION_EDITOR_PRE_SAVE)
			assert(rig.transform.is_equal_approx(original))
			rig.propagate_notification(Node.NOTIFICATION_EDITOR_POST_SAVE)
			assert((rig.transform * guide.ground).is_equal_approx(BattleRigCanvas.REFERENCE_GROUND))
			space.free()
			assert(rig.transform.is_equal_approx(original))
			if scene == profile.idle_rig:
				_check_clips(rig, profile)
			rig.free()
	assert(not checked.is_empty())
	print("Combat reference canvas OK ", checked.size())
	quit()


func _check_clips(rig: Node2D, profile: CombatVisualProfile) -> void:
	var playback: Node = rig if rig is CombatRigController else rig.get_node("AnimationPlayer")
	var frame := profile.idle_render_frame()
	for clip in playback.get_animation_list():
		if clip == "RESET":
			continue
		playback.play(clip)
		var player := playback.player_for(clip) as AnimationPlayer if playback is CombatRigController else playback as AnimationPlayer
		var length := player.get_animation(clip).length
		var samples := maxi(1, ceili(length * 30.0))
		var bounds := Rect2()
		for step in range(samples + 1):
			player.seek(length * float(step) / samples, true)
			var art := BattleRigCanvas.artwork_bounds(rig)
			if art.has_area():
				bounds = bounds.merge(art) if bounds.has_area() else art
		assert(frame.encloses(bounds), "%s %s %s" % [profile.resource_path, clip, bounds])
