@tool
class_name BattleRigCanvas
extends RefCounted


const EDITOR_GROUND := Vector2(1280, 1536)
const SAMPLE_RATE := 60.0
const RENDER_GUARD := 8.0


static func reference_transform(ground: Vector2, height: float) -> Transform2D:
	var factor := CombatPoseScene.REFERENCE_HEIGHT / height
	return Transform2D(0.0, Vector2.ONE * factor, 0.0, EDITOR_GROUND - ground * factor)


static func idle_geometry(profile: CombatVisualProfile, scene_override: PackedScene = null) -> Dictionary:
	if profile == null or profile.idle == null:
		return {}
	var pose := profile.resolve_pose(&"idle")
	if pose == null:
		return {}
	var frame := Rect2()
	var source := Vector2.ZERO
	var ground := Vector2.ZERO
	var body_height := 0.0
	if profile.uses_idle_rig():
		source = profile.idle_rig_canvas_size
		frame = profile.idle_render_frame() if scene_override == null else rig_render_frame(scene_override, source, profile.rig_animation_libraries)
		ground = profile.activity_center_anchor() * source
		body_height = source.y * profile.idle_body_height_fraction
		var authored := rig_ground_geometry(scene_override) if scene_override != null else profile.idle_marker_geometry()
		if authored.has("ground"):
			ground = authored["ground"]
		if authored.has("body_height"):
			body_height = authored["body_height"]
	elif pose.has_scene_layout():
		var geometry := _scene_geometry(pose, scene_override)
		frame = geometry["bounds"]
		source = frame.size
		ground = geometry["ground"]
		body_height = CombatPoseScene.REFERENCE_HEIGHT
	elif pose.texture != null:
		source = pose.texture.get_size()
		frame = Rect2(Vector2.ZERO, source)
		ground = profile.activity_center_anchor() * source
		body_height = source.y * profile.idle_body_height_fraction
	if not frame.has_area() or body_height <= 0.0:
		return {}
	return {"frame": frame, "source": source, "ground": ground,
		"body_height": body_height, "scale": BattleFigureLayout.FIGURE_HEIGHT_FRACTION * profile.display_scale / body_height,
		"reference_scale": profile.idle_reference_scale()}


static func rig_ground_geometry(scene: PackedScene) -> Dictionary:
	if scene == null:
		return {}
	var instance := scene.instantiate()
	if not instance is Node2D:
		instance.free()
		return {}
	var rig := instance as Node2D
	var result := {}
	var ground := rig.find_child("Ground", true, false) as Marker2D
	var top := rig.find_child("BodyTop", true, false) as Marker2D
	if ground != null:
		var point := CombatPoseScene.relative_transform(rig, ground).origin
		result["ground"] = point
		if top != null:
			var height := point.y - CombatPoseScene.relative_transform(rig, top).origin.y
			if height > 0.0:
				result["body_height"] = height
	rig.free()
	return result


static func pose_geometry(profile: CombatVisualProfile, pose: CombatVisualPose, idle_pose: bool = false, scene_override: PackedScene = null) -> Dictionary:
	if profile == null or pose == null:
		return {}
	if idle_pose:
		return idle_geometry(profile, scene_override)
	var frame := Rect2()
	var reference := reference_height_for_slot(profile, 1.0)
	var source := Vector2.ZERO
	var ground := Vector2.ZERO
	var factor := 0.0
	if pose.has_scene_layout():
		var geometry := _scene_geometry(pose, scene_override)
		frame = geometry["bounds"]
		source = frame.size
		ground = geometry["ground"]
		factor = reference / CombatPoseScene.REFERENCE_HEIGHT
	elif pose.rig_scene != null and pose.rig_canvas_size.y > 0.0:
		source = pose.rig_canvas_size
		frame = rig_render_frame(scene_override if scene_override != null else pose.rig_scene, source, {}, pose.rig_animation)
		ground = pose.ground_anchor * source
		factor = rig_scale_for_reference(reference, profile, pose)
	elif pose.texture != null:
		source = pose.texture.get_size()
		frame = Rect2(Vector2.ZERO, source)
		ground = pose.ground_anchor * source
		factor = pose.rendered_size(reference).y / source.y
	if not frame.has_area() or factor <= 0.0:
		return {}
	return {"frame": frame, "source": source, "ground": ground, "scale": factor,
		"body_height": BattleFigureLayout.FIGURE_HEIGHT_FRACTION / factor}


static func _scene_geometry(pose: CombatVisualPose, scene_override: PackedScene) -> Dictionary:
	if scene_override == null:
		return pose.scene_geometry()
	var instance := scene_override.instantiate()
	var data := (instance as CombatPoseScene).geometry() if instance is CombatPoseScene else {}
	instance.free()
	return data if not data.is_empty() else pose.scene_geometry()


static func normalized_anchor(geometry: Dictionary) -> Vector2:
	var frame: Rect2 = geometry["frame"]
	return (geometry["ground"] - frame.position) / frame.size


static func frame_on_slot(geometry: Dictionary, ground: Vector2, side: float, flip_h: bool = false) -> Rect2:
	if geometry.is_empty():
		return Rect2()
	var size: Vector2 = geometry["frame"].size * (geometry["scale"] * side)
	return Rect2(ground - CombatVisualPose.point_offset(normalized_anchor(geometry), size, flip_h), size)


static func canvas_point(point: Vector2, source: Vector2, frame: Rect2) -> Vector2:
	return (point * source - frame.position) / frame.size


static func scene_guide(profile: CombatVisualProfile, scene_path: String, scene_override: PackedScene = null) -> Dictionary:
	if profile == null or scene_path.is_empty():
		return {}
	if profile.idle_rig != null and _matches_rig(profile.idle_rig, scene_path):
		var direct := profile.idle_rig.resource_path == scene_path
		var state := profile.idle_rig.get_state()
		for index in state.get_node_count():
			var nested := state.get_node_instance(index)
			if index > 0 and nested != null and nested.resource_path == scene_path:
				direct = true
		return _guide_from_geometry(idle_geometry(profile, scene_override if direct else null))
	for entry in pose_entries(profile):
		var pose: CombatVisualPose = entry.pose
		var scene := entry_scene(profile, entry)
		if scene != null and scene.resource_path == scene_path:
			return _guide_from_geometry(pose_geometry(profile, pose, pose == profile.resolve_pose(&"idle"), scene_override))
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


static func _guide_from_geometry(geometry: Dictionary) -> Dictionary:
	if geometry.is_empty():
		return {}
	return {"ground": geometry["ground"], "body_height": BattleFigureLayout.FIGURE_HEIGHT_FRACTION / float(geometry["scale"]),
		"render_frame": geometry["frame"], "geometry": geometry}


static func slot_side(body_height: float) -> float:
	return body_height / BattleFigureLayout.FIGURE_HEIGHT_FRACTION if body_height > 0.0 else 0.0


static func slot_frame(ground: Vector2, side: float) -> Rect2:
	if side <= 0.0:
		return Rect2()
	return Rect2(ground - BattleFigureLayout.slot_marker_rect(side).get_center(), Vector2.ONE * side)


static func artwork_bounds(rig: Node2D) -> Rect2:
	return CombatPoseScene.bounds_of(rig)


static func render_bounds(rig: Node2D, canvas: Vector2) -> Rect2:
	var frame := Rect2(Vector2.ZERO, canvas)
	var artwork := artwork_bounds(rig)
	if artwork.has_area():
		frame = frame.merge(artwork.grow(RENDER_GUARD))
	return pixel_frame(frame)


static func pixel_frame(frame: Rect2) -> Rect2:
	var top_left := frame.position.floor()
	return Rect2(top_left, frame.end.ceil() - top_left)


static func rig_playback(rig: Node2D, libraries: Dictionary = {}) -> Node:
	if rig is CombatRigController:
		rig.initialize_playback()
		return rig
	var player := rig.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player != null:
		for library_name in libraries:
			if not player.has_animation_library(library_name) and libraries[library_name] != null:
				player.add_animation_library(library_name, libraries[library_name])
	return player


static func rig_render_frame(scene: PackedScene, canvas: Vector2, libraries: Dictionary = {}, animation: StringName = &"") -> Rect2:
	if scene == null:
		return pixel_frame(Rect2(Vector2.ZERO, canvas))
	var instance := scene.instantiate()
	if not instance is Node2D:
		instance.free()
		return pixel_frame(Rect2(Vector2.ZERO, canvas))
	var player := rig_playback(instance, libraries)
	var frame := render_bounds(instance, canvas)
	if player != null:
		var animations: PackedStringArray = player.get_animation_list() if animation.is_empty() else PackedStringArray([animation])
		for clip in animations:
			if clip != "RESET" and player.has_animation(clip):
				frame = frame.merge(_animation_range(instance, player, StringName(clip)))
	instance.free()
	return pixel_frame(frame)


static func _animation_range(rig: Node2D, player: Node, animation: StringName) -> Rect2:
	if player.has_animation(&"RESET"):
		player.play(&"RESET")
		player.advance(0.0)
	player.play(animation)
	player.advance(0.0)
	player.pause()
	var clip: Animation = player.get_animation(animation)
	var times := PackedFloat64Array()
	var steps := maxi(1, ceili(clip.length * SAMPLE_RATE))
	for index in range(steps + 1):
		times.append(clip.length * float(index) / float(steps))
	for track in range(clip.get_track_count()):
		for key in range(clip.track_get_key_count(track)):
			times.append(clip.track_get_key_time(track, key))
	times.sort()
	var result := Rect2()
	for time in times:
		player.seek(time, true)
		var bounds := artwork_bounds(rig)
		if bounds.has_area():
			result = result.merge(bounds) if result.has_area() else bounds
	return pixel_frame(result.grow(RENDER_GUARD)) if result.has_area() else Rect2()


static func reference_canvas_height(profile: CombatVisualProfile) -> float:
	if profile == null or profile.idle == null:
		return 0.0
	var geometry := idle_geometry(profile)
	return float(geometry["body_height"]) / profile.idle_reference_scale() if not geometry.is_empty() else 0.0


static func rig_scale_for_reference(reference_height: float, profile: CombatVisualProfile, pose: CombatVisualPose) -> float:
	var baseline := reference_canvas_height(profile)
	return reference_height * pose.height_scale / baseline if baseline > 0.0 else 0.0


static func configure_viewport(viewport: SubViewport, rig: Node2D, frame: Rect2) -> void:
	viewport.size = Vector2i(frame.size.ceil())
	var factor := Vector2(viewport.size) / frame.size
	rig.transform = Transform2D.IDENTITY
	viewport.canvas_transform = Transform2D(0.0, factor, 0.0, -frame.position * factor)


static func editable_entry_scene(profile: CombatVisualProfile, entry: Dictionary) -> PackedScene:
	var scene := entry_scene(profile, entry)
	if scene == null or scene != profile.idle_rig:
		return scene
	var state := scene.get_state()
	for index in state.get_node_property_count(0):
		if state.get_node_property_name(0, index) != &"rig_scenes":
			continue
		var pose: CombatVisualPose = entry["pose"]
		var animation := &"idle" if pose == profile.idle else pose.rig_animation
		var instance := scene.instantiate()
		if instance is CombatRigController:
			instance.initialize_playback()
			var player: AnimationPlayer = instance.player_for(animation)
			var path := player.get_parent().scene_file_path if player != null else ""
			instance.free()
			return load(path) as PackedScene if not path.is_empty() else scene
		instance.free()
	return scene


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
	for state in [&"idle", &"strike", &"hurt", &"dodge", &"dead"]:
		_append_pose_entry(entries, profile.pose_for(state), state, String(state))
	if profile.dodge == null:
		_append_pose_entry(entries, profile.dodge_artwork_pose(), &"dodge", "dodge")
	_append_pose_entry(entries, profile.support_pose, &"support", "support")
	var ability_ids := profile.ability_poses.keys()
	ability_ids.sort()
	for ability_id in ability_ids:
		var set: CombatVisualPoseSet = profile.ability_poses[ability_id]
		if set == null:
			continue
		for state in [&"idle", &"strike", &"hurt", &"dodge", &"dead"]:
			_append_pose_entry(entries, set.pose_for(state), state, "%s / %s" % [ability_id, state])
		_append_pose_entry(entries, set.counter_strike, &"counter", "%s / counter" % ability_id)
	var status_ids := profile.status_poses.keys()
	status_ids.sort()
	for status_id in status_ids:
		_append_pose_entry(entries, profile.status_poses[status_id], &"status", "status / %s" % status_id)
	return entries


static func reference_height_for_slot(profile: CombatVisualProfile, unit_height: float) -> float:
	if profile == null or profile.idle == null:
		return 0.0
	return unit_height * BattleFigureLayout.FIGURE_HEIGHT_FRACTION * profile.display_scale / profile.idle_reference_scale()


static func profile_paths(directory: String) -> Array[String]:
	var paths: Array[String] = []
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".tres"):
			paths.append(directory.path_join(file))
	for folder in DirAccess.get_directories_at(directory):
		paths.append_array(profile_paths(directory.path_join(folder)))
	paths.sort()
	return paths
