@tool
class_name CombatVisualProfile
extends CombatVisualPoseSet

@export var idle_rig: PackedScene
@export var rig_animation_libraries: Dictionary[StringName, AnimationLibrary] = {}
@export var idle_rig_enabled: bool = true
@export_range(0.1, 4.0, 0.05) var idle_rig_speed: float = 1.0
@export var idle_rig_canvas_size: Vector2 = Vector2.ZERO
@export var idle_rig_ground_anchor: Vector2 = Vector2(-1.0, -1.0)
@export_range(0.1, 1.0, 0.01) var idle_body_height_fraction: float = 1.0
@export_range(0.1, 1.5, 0.01) var stance_width_fraction: float = 0.50


func idle_ground_anchor() -> Vector2:
	return idle_rig_ground_anchor if idle_rig_enabled and idle_rig != null and idle_rig_ground_anchor.x >= 0.0 else idle.ground_anchor

static func centered_ground_anchor(anchor: Vector2) -> Vector2:
	return Vector2(0.5, anchor.y)


func activity_center_anchor() -> Vector2:
	if not uses_idle_rig():
		var pose := resolve_pose(&"idle")
		if pose != null and pose.has_scene_layout():
			return pose.ground_anchor
	return centered_ground_anchor(idle_ground_anchor()).clamp(Vector2.ZERO, Vector2.ONE)


func uses_idle_rig() -> bool:
	return idle_rig_enabled and idle_rig != null and idle_rig_canvas_size.x > 0.0 and idle_rig_canvas_size.y > 0.0


func idle_reference_scale() -> float:
	var pose := resolve_pose(&"idle")
	if pose == null or pose.has_scene_layout():
		return 1.0
	return maxf(pose.height_scale, 0.01)


@export_range(0.0, 2048.0, 1.0) var rig_horizontal_padding: float = 0.0
@export_range(0.0, 2048.0, 1.0) var rig_vertical_padding: float = 0.0


func idle_render_frame() -> Rect2:
	var padding := Vector2(roundf(rig_horizontal_padding), roundf(rig_vertical_padding))
	return Rect2(-padding, idle_rig_canvas_size + padding * 2.0)


@export var straight_melee_advance: bool = false
@export var faces_right: bool = true
@export_range(0.1, 4.0, 0.01) var display_scale: float = 1.0
@export var fit_idle_height: bool = false
@export_range(0.05, 1.5, 0.01) var shadow_width_fraction: float = 0.52
@export_range(0.0, 1.0, 0.01) var shadow_hover_fraction: float = 0.0
@export_range(0.0, 1.0, 0.01) var shadow_opacity: float = 1.0
@export var ability_poses: Dictionary[String, CombatVisualPoseSet] = {}
@export var status_poses: Dictionary[String, CombatVisualPose] = {}


func resolve_status_pose(active_statuses: Dictionary) -> CombatVisualPose:
	for status_id in status_poses:
		var pose: CombatVisualPose = status_poses[status_id]
		if active_statuses.has(status_id) and _has_pose(pose, true):
			return pose
	return null


func _visual_variant(pose: CombatVisualPose, allow_rig: bool) -> CombatVisualPose:
	if pose != null and pose.fallback_pose != null and (not uses_idle_rig() or (not allow_rig and pose != idle)):
		return pose.fallback_pose
	return pose


func resolve_pose(state: StringName, ability_id: String = "", allow_rig: bool = true) -> CombatVisualPose:
	var use_rig := allow_rig and state != &"idle"
	var idle_pose := _visual_variant(idle, allow_rig)
	var override_set: CombatVisualPoseSet = ability_poses.get(ability_id)
	if override_set != null:
		var override_pose := _visual_variant(override_set.pose_for(state), allow_rig)
		if _has_pose(override_pose, use_rig):
			return override_pose
		if override_pose != null and not override_pose.rig_animation.is_empty():
			return idle_pose if _has_pose(idle_pose, false) else null
	var pose := _visual_variant(pose_for(state), allow_rig)
	if _has_pose(pose, use_rig):
		return pose
	return idle_pose if _has_pose(idle_pose, false) else null


func has_death_pose() -> bool:
	return dead != null and resolve_pose(&"dead") != resolve_pose(&"idle")


func resolve_beam_visual(ability_id: String = "") -> BattleBeamVisual:
	var override_set: CombatVisualPoseSet = ability_poses.get(ability_id)
	if override_set != null and override_set.beam_visual != null:
		return override_set.beam_visual
	return beam_visual


func _has_pose(pose: CombatVisualPose, allow_rig: bool) -> bool:
	return pose != null and (pose.texture != null or (allow_rig and not pose.rig_animation.is_empty() and ((idle_rig_enabled and idle_rig != null) or (pose.rig_scene != null and pose.rig_canvas_size.x > 0.0 and pose.rig_canvas_size.y > 0.0))))


func should_flip(face_right: bool) -> bool:
	return faces_right != face_right


static func texture_for(profile: CombatVisualProfile, portrait: Texture2D,
		state: StringName = &"idle", ability_id: String = "") -> Texture2D:
	if profile != null:
		var pose: CombatVisualPose = profile.resolve_pose(state, ability_id, false)
		if pose != null:
			return pose.texture
	return portrait
