@tool
class_name BattleRigCanvas
extends RefCounted


static func scene_guide(profile: CombatVisualProfile, scene_path: String) -> Dictionary:
	if profile == null or scene_path.is_empty():
		return {}
	if profile.idle_rig_enabled and profile.idle_rig != null and profile.idle_rig.resource_path == scene_path:
		var canvas := profile.idle_rig_canvas_size
		if canvas.y <= 0.0 or profile.idle == null:
			return {}
		return {
			"canvas": canvas,
			"ground": profile.activity_center_anchor() * canvas,
			"body_height": canvas.y * profile.idle_body_height_fraction / maxf(profile.display_scale, 0.01),
			"padding": profile.rig_horizontal_padding,
			"pose": &"idle"
		}
	for pose: CombatVisualPose in profile.status_poses.values():
		if pose != null and pose.rig_scene != null and pose.rig_scene.resource_path == scene_path:
			return _pose_guide(profile, pose)
	for set: CombatVisualPoseSet in profile.ability_poses.values():
		if set != null:
			for state in [&"wind_up", &"strike", &"hurt", &"recovery"]:
				var pose := set.pose_for(state)
				if pose != null and pose.rig_scene != null and pose.rig_scene.resource_path == scene_path:
					return _pose_guide(profile, pose)
	for state in [&"wind_up", &"strike", &"hurt", &"recovery"]:
		var pose: CombatVisualPose = profile.pose_for(state)
		if pose != null and pose.rig_scene != null and pose.rig_scene.resource_path == scene_path:
			return _pose_guide(profile, pose)
	return {}


static func _pose_guide(profile: CombatVisualProfile, pose: CombatVisualPose) -> Dictionary:
	var canvas := pose.rig_canvas_size
	if canvas.y <= 0.0 or profile.idle == null:
		return {}
	return {
		"canvas": canvas,
		"ground": pose.ground_anchor * canvas,
		"body_height": _idle_canvas_height(profile) * profile.idle_body_height_fraction / maxf(profile.display_scale * pose.height_scale, 0.01),
		"padding": 0.0,
		"pose": pose.rig_animation
	}


static func slot_side(body_height: float) -> float:
	return body_height / BattleFigureLayout.FIGURE_HEIGHT_FRACTION if body_height > 0.0 else 0.0


static func slot_frame(ground: Vector2, side: float) -> Rect2:
	if side <= 0.0:
		return Rect2()
	return Rect2(ground - BattleFigureLayout.GROUND_POINT * side, Vector2.ONE * side)


static func artwork_bounds(rig: Node2D) -> Rect2:
	var bounds := Rect2()
	var has_sprite := false
	var inverse := rig.global_transform.affine_inverse()
	for node in rig.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		if sprite == null or sprite.texture == null or not sprite.is_visible_in_tree():
			continue
		var rect := sprite.get_rect()
		var transform := inverse * sprite.global_transform
		for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var point: Vector2 = transform * corner
			if not has_sprite:
				bounds = Rect2(point, Vector2.ZERO)
				has_sprite = true
			else:
				bounds = bounds.expand(point)
	return bounds if has_sprite else Rect2()


static func render_bounds(rig: Node2D, canvas: Vector2, padding: float = 0.0) -> Rect2:
	var frame := Rect2(Vector2(-padding, 0.0), canvas + Vector2(padding * 2.0, 0.0))
	var artwork := artwork_bounds(rig)
	if artwork.has_area() and not frame.encloses(artwork):
		frame = frame.merge(artwork.grow(8.0))
	var top_left := frame.position.floor()
	return Rect2(top_left, frame.end.ceil() - top_left)


static func _idle_canvas_height(profile: CombatVisualProfile) -> float:
	if profile.idle_rig_enabled and profile.idle_rig != null and profile.idle_rig_canvas_size.y > 0.0:
		return profile.idle_rig_canvas_size.y
	if profile.idle != null and profile.idle.texture != null:
		return profile.idle.texture.get_height()
	return 0.0


static func reference_canvas_height(profile: CombatVisualProfile) -> float:
	if profile == null or profile.idle == null:
		return 0.0
	return _idle_canvas_height(profile) * profile.idle_body_height_fraction / maxf(profile.idle.height_scale, 0.01)


static func display_size(reference_height: float, profile: CombatVisualProfile, pose: CombatVisualPose, render_rect: Rect2) -> Vector2:
	var baseline := reference_canvas_height(profile)
	if baseline <= 0.0:
		return Vector2.ZERO
	return render_rect.size * (reference_height * pose.height_scale / baseline)


static func animated_render_bounds(rig: Node2D, canvas: Vector2, player: AnimationPlayer, animation: StringName) -> Rect2:
	var bounds := render_bounds(rig, canvas)
	if player == null or not player.has_animation(animation):
		return bounds
	var was_playing := player.is_playing()
	var previous_animation := player.assigned_animation
	var previous_time := player.current_animation_position
	player.play(animation)
	player.pause()
	var clip := player.get_animation(animation)
	for index in range(17):
		player.seek(clip.length * float(index) / 16.0, true)
		var artwork := artwork_bounds(rig)
		if artwork.has_area():
			bounds = bounds.merge(artwork.grow(8.0))
	if was_playing and not previous_animation.is_empty():
		player.play(previous_animation)
		player.seek(previous_time, true)
	else:
		player.seek(0.0, true)
		player.pause()
	var top_left := bounds.position.floor()
	return Rect2(top_left, bounds.end.ceil() - top_left)


static func display_anchor(pose: CombatVisualPose, canvas: Vector2, render_rect: Rect2, flip_h: bool) -> Vector2:
	var relative := (pose.ground_anchor * canvas - render_rect.position) / render_rect.size
	return Vector2(1.0 - relative.x if flip_h else relative.x, relative.y)


static func pose_entries(profile: CombatVisualProfile) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if profile == null:
		return entries
	for state in [&"idle", &"wind_up", &"strike", &"hurt", &"recovery"]:
		var pose: CombatVisualPose = profile.pose_for(state)
		if pose != null and (pose.texture != null or pose.rig_scene != null or not pose.rig_animation.is_empty()):
			entries.append({"label": String(state), "state": state, "pose": pose})
	var ability_ids := profile.ability_poses.keys()
	ability_ids.sort()
	for ability_id in ability_ids:
		var set: CombatVisualPoseSet = profile.ability_poses[ability_id]
		if set == null:
			continue
		for state in [&"idle", &"wind_up", &"strike", &"hurt", &"recovery"]:
			var pose: CombatVisualPose = set.pose_for(state)
			if pose != null and (pose.texture != null or pose.rig_scene != null or not pose.rig_animation.is_empty()):
				entries.append({"label": "%s / %s" % [ability_id, state], "state": state, "pose": pose})
	var status_ids := profile.status_poses.keys()
	status_ids.sort()
	for status_id in status_ids:
		var pose: CombatVisualPose = profile.status_poses[status_id]
		if pose != null and (pose.texture != null or pose.rig_scene != null):
			entries.append({"label": "status / %s" % status_id, "state": &"status", "pose": pose})
	return entries


static func preview_reference_height(profile: CombatVisualProfile, unit_height: float) -> float:
	if profile == null or profile.idle == null:
		return 0.0
	return unit_height * BattleFigureLayout.FIGURE_HEIGHT_FRACTION * profile.display_scale / maxf(profile.idle.height_scale, 0.01)


static func preview_size(profile: CombatVisualProfile, pose: CombatVisualPose, side: float, bounds: Rect2 = Rect2(), idle_pose: bool = false) -> Vector2:
	if profile == null or pose == null:
		return Vector2.ZERO
	var reference := preview_reference_height(profile, side)
	if idle_pose:
		var source_size := bounds.size if bounds.has_area() else (pose.texture.get_size() if pose.texture != null else Vector2.ZERO)
		var body_height := _idle_canvas_height(profile) * profile.idle_body_height_fraction
		if body_height > 0.0:
			return source_size * (side * BattleFigureLayout.FIGURE_HEIGHT_FRACTION * profile.display_scale / body_height)
	if bounds.has_area():
		return display_size(reference, profile, pose, bounds)
	return pose.rendered_size(reference)
