@tool
class_name BattleRigCanvas
extends RefCounted


const REFERENCE_CANVAS := Vector2(2560, 1920)
const REFERENCE_GROUND := Vector2(REFERENCE_CANVAS.x * 0.5, 1536)
const REFERENCE_SLOT := CombatPoseScene.REFERENCE_HEIGHT / BattleFigureLayout.FIGURE_HEIGHT_FRACTION


static func reference_transform(ground: Vector2, height: float) -> Transform2D:
	var factor := CombatPoseScene.REFERENCE_HEIGHT / height
	return Transform2D(0.0, Vector2.ONE * factor, 0.0, REFERENCE_GROUND - ground * factor)


static func reference_frame(ground: Vector2, side: float) -> Rect2:
	var factor := side / REFERENCE_SLOT
	return Rect2(ground - REFERENCE_GROUND * factor, REFERENCE_CANVAS * factor)


static func scene_guide(profile: CombatVisualProfile, scene_path: String) -> Dictionary:
	if profile == null or scene_path.is_empty():
		return {}
	if profile.idle_rig != null and _matches_rig(profile.idle_rig, scene_path):
		var canvas := profile.idle_rig_canvas_size
		if canvas.y <= 0.0 or profile.idle == null:
			return {}
		return {
			"canvas": canvas,
			"ground": profile.activity_center_anchor() * canvas,
			"body_height": canvas.y * profile.idle_body_height_fraction / maxf(profile.display_scale, 0.01),
			"render_frame": profile.idle_render_frame(),
			"pose": &"idle"
		}
	for entry in pose_entries(profile):
		var pose: CombatVisualPose = entry.pose
		var scene := entry_scene(profile, entry)
		if scene != null and scene.resource_path == scene_path:
			return _pose_guide(profile, pose)
	return {}


static func _matches_rig(scene: PackedScene, path: String) -> bool:
	if scene.resource_path == path:
		return true
	var state := scene.get_state()
	for index in state.get_node_count():
		var nested := state.get_node_instance(index)
		if nested != null and nested.resource_path == path:
			return true
		if index == 0:
			for prop in state.get_node_property_count(index):
				if state.get_node_property_name(index, prop) == &"rig_scenes":
					for clip in state.get_node_property_value(index, prop):
						if clip.resource_path == path:
							return true
	return false


static func _pose_guide(profile: CombatVisualProfile, pose: CombatVisualPose) -> Dictionary:
	if pose.has_scene_layout():
		return {
			"scene_layout": true,
			"ground": pose.scene_geometry()["ground"],
			"body_height": CombatPoseScene.REFERENCE_HEIGHT * profile.idle_reference_scale() / maxf(profile.display_scale, 0.01),
			"pose": pose.rig_animation
		}
	var canvas := pose.rig_canvas_size
	if canvas.y <= 0.0 or profile.idle == null:
		return {}
	return {
		"canvas": canvas,
		"ground": pose.ground_anchor * canvas,
		"body_height": _idle_canvas_height(profile) * profile.idle_body_height_fraction / maxf(profile.display_scale * pose.height_scale, 0.01),
		"render_frame": Rect2(Vector2.ZERO, canvas),
		"pose": pose.rig_animation
	}


static func slot_side(body_height: float) -> float:
	return body_height / BattleFigureLayout.FIGURE_HEIGHT_FRACTION if body_height > 0.0 else 0.0


static func slot_frame(ground: Vector2, side: float) -> Rect2:
	if side <= 0.0:
		return Rect2()
	return Rect2(ground - BattleFigureLayout.GROUND_POINT * side, Vector2.ONE * side)


static func artwork_bounds(rig: Node2D) -> Rect2:
	if rig is CombatPoseScene:
		return (rig as CombatPoseScene).artwork_bounds(true)
	var bounds := Rect2()
	var has_sprite := false
	var inverse := rig.global_transform.affine_inverse()
	for node in rig.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		if sprite == null or sprite.texture == null or not sprite.is_visible_in_tree():
			continue
		var rect := CombatPoseScene.visible_rect(sprite)
		if not rect.has_area():
			continue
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
	return _idle_canvas_height(profile) * profile.idle_body_height_fraction / profile.idle_reference_scale()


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


static func entry_scene(profile: CombatVisualProfile, entry: Dictionary) -> PackedScene:
	var pose: CombatVisualPose = entry.get("pose")
	if pose == null:
		return null
	if entry.get("rig_idle", false):
		return profile.idle_rig
	if pose.rig_scene != null:
		return pose.rig_scene
	if pose == profile.idle or not pose.rig_animation.is_empty():
		return profile.idle_rig
	return null


static func _append_pose_entry(entries: Array[Dictionary], pose: CombatVisualPose, state: StringName, label: String) -> void:
	if pose == null:
		return
	if pose.texture != null or pose.rig_scene != null or not pose.rig_animation.is_empty():
		entries.append({"label": label, "state": state, "pose": pose})
	if pose.fallback_pose != null:
		entries.append({"label": label + " / резерв", "state": state, "pose": pose.fallback_pose})


static func pose_entries(profile: CombatVisualProfile) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if profile == null:
		return entries
	if profile.uses_idle_rig() and profile.idle != null and profile.idle.rig_scene != null:
		entries.append({"label": "idle / риг", "state": &"idle", "pose": profile.idle, "rig_idle": true})
	for state in [&"idle", &"wind_up", &"strike", &"hurt", &"recovery", &"dead"]:
		_append_pose_entry(entries, profile.pose_for(state), state, String(state))
	var ability_ids := profile.ability_poses.keys()
	ability_ids.sort()
	for ability_id in ability_ids:
		var set: CombatVisualPoseSet = profile.ability_poses[ability_id]
		if set == null:
			continue
		for state in [&"idle", &"wind_up", &"strike", &"hurt", &"recovery", &"dead"]:
			_append_pose_entry(entries, set.pose_for(state), state, "%s / %s" % [ability_id, state])
		_append_pose_entry(entries, set.counter_strike, &"counter", "%s / counter" % ability_id)
	var status_ids := profile.status_poses.keys()
	status_ids.sort()
	for status_id in status_ids:
		_append_pose_entry(entries, profile.status_poses[status_id], &"status", "status / %s" % status_id)
	return entries


static func preview_reference_height(profile: CombatVisualProfile, unit_height: float) -> float:
	if profile == null or profile.idle == null:
		return 0.0
	return unit_height * BattleFigureLayout.FIGURE_HEIGHT_FRACTION * profile.display_scale / profile.idle_reference_scale()


static func preview_size(profile: CombatVisualProfile, pose: CombatVisualPose, side: float, bounds: Rect2 = Rect2(), idle_pose: bool = false) -> Vector2:
	if profile == null or pose == null:
		return Vector2.ZERO
	var reference := preview_reference_height(profile, side)
	if pose.has_scene_layout() and not idle_pose:
		var scene_bounds: Rect2 = bounds if bounds.has_area() else pose.scene_geometry()["bounds"]
		return scene_bounds.size * (reference / CombatPoseScene.REFERENCE_HEIGHT)
	if idle_pose:
		var source_size := bounds.size if bounds.has_area() else (pose.texture.get_size() if pose.texture != null else Vector2.ZERO)
		var body_height := _idle_canvas_height(profile) * profile.idle_body_height_fraction
		if body_height > 0.0:
			return source_size * (side * BattleFigureLayout.FIGURE_HEIGHT_FRACTION * profile.display_scale / body_height)
	if bounds.has_area():
		return display_size(reference, profile, pose, bounds)
	return pose.rendered_size(reference)


static func profile_paths(directory: String) -> Array[String]:
	var paths: Array[String] = []
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".tres"):
			paths.append(directory.path_join(file))
	for folder in DirAccess.get_directories_at(directory):
		paths.append_array(profile_paths(directory.path_join(folder)))
	paths.sort()
	return paths
