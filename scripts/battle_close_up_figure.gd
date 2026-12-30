@tool
class_name BattleCloseUpFigure
extends TextureRect

var _geometry: Dictionary = {}
var _reserved_frames: Array[Rect2] = []
var _layout_position := Vector2.ZERO
var _motion_offset := Vector2.ZERO


func configure(profile: CombatVisualProfile, faces_right: bool, fallback: Texture2D = null, fallback_flip_h: bool = false) -> void:
	clear_figure()
	if BattleFigureLayout.set_idle_rig(self, profile):
		_geometry = BattleRigCanvas.idle_geometry(profile)
		flip_h = profile.should_flip(faces_right)
		if not Engine.is_editor_hint():
			set_meta(&"combat_figure", true)
			set_meta(&"combat_profile", profile)
		BattleFigureLayout.set_idle_rig_playing(self, true)
	elif fallback != null and fallback.get_height() > 0:
		texture = fallback
		flip_h = profile.should_flip(faces_right) if profile != null else fallback_flip_h
		var canvas := fallback.get_size()
		_geometry = {
			"frame": Rect2(Vector2.ZERO, canvas),
			"ground": canvas * Vector2(0.5, 1.0),
			"scale": BattleFigureLayout.FIGURE_HEIGHT_FRACTION / canvas.y,
		}


func configure_preview_pose(profile: CombatVisualProfile, faces_right: bool, pose: CombatVisualPose) -> void:
	configure(profile, faces_right)
	BattleFigureLayout.set_idle_rig_playing(self, false)
	if profile == null or pose == null or pose == profile.resolve_pose(&"idle", "", false):
		return
	var geometry := BattleRigCanvas.pose_geometry(profile, pose)
	if geometry.is_empty():
		return
	var idle_frame := BattleRigCanvas.frame_on_slot(_geometry, Vector2.ZERO, 1.0, flip_h)
	if idle_frame.has_area():
		_reserved_frames.append(idle_frame)
	var previous := get_node_or_null("CombatIdleViewport") as SubViewport
	if previous != null:
		remove_child(previous)
		previous.queue_free()
	if pose.has_scene_layout():
		var viewport := CombatPoseScene.viewport_for(self, pose.rig_scene, geometry["frame"])
		if viewport != null:
			viewport.name = "CombatIdleViewport"
			texture = viewport.get_texture()
		else:
			texture = pose.texture
	else:
		texture = pose.texture
	_geometry = geometry


func clear_figure() -> void:
	set_motion_offset(Vector2.ZERO)
	modulate = Color.WHITE
	self_modulate = Color.WHITE
	texture = null
	flip_h = false
	_geometry.clear()
	_reserved_frames.clear()
	remove_meta(&"combat_figure")
	remove_meta(&"combat_profile")
	var viewport := get_node_or_null("CombatIdleViewport") as SubViewport
	if viewport != null:
		remove_child(viewport)
		viewport.queue_free()


func reserve_pose(profile: CombatVisualProfile, pose: CombatVisualPose) -> void:
	if pose == null or pose == profile.resolve_pose(&"idle"):
		return
	var frame := BattleRigCanvas.frame_on_slot(BattleRigCanvas.pose_geometry(profile, pose), Vector2.ZERO, 1.0, flip_h)
	if frame.has_area():
		_reserved_frames.append(frame)


func fit_unit(bounds: Rect2, ground: Vector2, maximum: float) -> float:
	var frame := BattleRigCanvas.frame_on_slot(_geometry, Vector2.ZERO, 1.0, flip_h)
	for reserved in _reserved_frames:
		frame = frame.merge(reserved) if frame.has_area() else reserved
	if not frame.has_area():
		return maximum
	var limit := maximum
	if frame.position.x < 0.0:
		limit = minf(limit, (ground.x - bounds.position.x) / -frame.position.x)
	if frame.position.y < 0.0:
		limit = minf(limit, (ground.y - bounds.position.y) / -frame.position.y)
	if frame.end.x > 0.0:
		limit = minf(limit, (bounds.end.x - ground.x) / frame.end.x)
	if frame.end.y > 0.0:
		limit = minf(limit, (bounds.end.y - ground.y) / frame.end.y)
	return maxf(limit, 0.0)


func place(ground: Vector2, unit: float) -> void:
	if _geometry.is_empty():
		return
	var frame := BattleRigCanvas.frame_on_slot(_geometry, ground, unit, flip_h)
	_layout_position = frame.position
	position = _layout_position + _motion_offset
	size = frame.size


func set_motion_offset(offset: Vector2) -> void:
	_motion_offset = offset
	position = _layout_position + _motion_offset


func _validate_property(property: Dictionary) -> void:
	if property.name in [&"texture", &"flip_h", &"offset_left", &"offset_top", &"offset_right", &"offset_bottom"]:
		property.usage &= ~PROPERTY_USAGE_STORAGE
