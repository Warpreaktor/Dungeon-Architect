@tool
class_name BattleCloseUpFigure
extends TextureRect

signal slot_transform_changed

var _slot_transform := Transform2D.IDENTITY
var _geometry: Dictionary = {}
var _layout_position := Vector2.ZERO
var _motion_offset := Vector2.ZERO


func _ready() -> void:
	var slot := get_parent() as Control
	if slot != null:
		_slot_transform = slot.get_global_transform()
		set_notify_transform(true)


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSFORM_CHANGED or not is_inside_tree():
		return
	var slot := get_parent() as Control
	if slot == null:
		return
	var current := slot.get_global_transform()
	if current.is_equal_approx(_slot_transform):
		return
	_slot_transform = current
	slot_transform_changed.emit()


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
	scale = Vector2.ONE
	rotation = 0.0
	remove_meta(&"combat_figure")
	remove_meta(&"combat_profile")
	var viewport := get_node_or_null("CombatIdleViewport") as SubViewport
	if viewport != null:
		remove_child(viewport)
		viewport.queue_free()


func place_in_slot(slot: Control, ground_line: Control, figure_scale: float, index: int = 0, count: int = 1) -> void:
	if slot.size.x <= 0.0 or slot.size.y <= 0.0:
		return
	var x := slot.size.x * (float(index) + 0.5) / count
	var line_transform := slot.get_global_transform().affine_inverse() * ground_line.get_global_transform()
	var line_start := line_transform * Vector2(0.0, ground_line.size.y * 0.5)
	var line_end := line_transform * Vector2(ground_line.size.x, ground_line.size.y * 0.5)
	var y := line_start.y
	if not is_equal_approx(line_start.x, line_end.x):
		y = lerpf(line_start.y, line_end.y, inverse_lerp(line_start.x, line_end.x, x))
	place(Vector2(x, y), slot.size.y * figure_scale)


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
	if property.name in [&"scale", &"rotation", &"pivot_offset", &"pivot_offset_ratio"]:
		property.usage &= ~(PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_EDITOR)
