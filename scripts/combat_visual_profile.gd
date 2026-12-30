@tool
class_name CombatVisualProfile
extends CombatVisualPoseSet

@export var idle_rig: PackedScene:
	set(value):
		if idle_rig != null and idle_rig.changed.is_connected(_invalidate_idle_frame):
			idle_rig.changed.disconnect(_invalidate_idle_frame)
		idle_rig = value
		if idle_rig != null:
			idle_rig.changed.connect(_invalidate_idle_frame)
		_invalidate_idle_frame()
@export var rig_animation_libraries: Dictionary[StringName, AnimationLibrary] = {}
@export var idle_rig_enabled: bool = true
@export_range(0.1, 4.0, 0.05) var idle_rig_speed: float = 1.0
@export var idle_rig_canvas_size: Vector2 = Vector2.ZERO:
	set(value):
		idle_rig_canvas_size = value
		_invalidate_idle_frame()
@export var idle_rig_ground_anchor: Vector2 = Vector2(-1.0, -1.0)
@export_range(0.1, 1.0, 0.01) var idle_body_height_fraction: float = 1.0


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


var _idle_frame := Rect2()
var _idle_markers: Dictionary = {}
var _idle_markers_cached := false


func _invalidate_idle_frame() -> void:
	_idle_frame = Rect2()
	_idle_markers.clear()
	_idle_markers_cached = false


func idle_marker_geometry() -> Dictionary:
	if not _idle_markers_cached:
		_idle_markers = BattleRigCanvas.rig_ground_geometry(idle_rig)
		_idle_markers_cached = true
	return _idle_markers


func invalidate_geometry() -> void:
	_invalidate_idle_frame()
	for entry in BattleRigCanvas.pose_entries(self):
		(entry["pose"] as CombatVisualPose).invalidate_scene_geometry()


func idle_render_frame() -> Rect2:
	if not _idle_frame.has_area():
		_idle_frame = BattleRigCanvas.rig_render_frame(idle_rig, idle_rig_canvas_size, rig_animation_libraries)
	return _idle_frame


@export var faces_right: bool = true
@export_range(0.1, 4.0, 0.01) var display_scale: float = 1.0
@export_range(0.05, 1.5, 0.01) var shadow_width_fraction: float = 0.52
@export_range(0.0, 1.0, 0.01) var shadow_hover_fraction: float = 0.0
@export_range(0.0, 1.0, 0.01) var shadow_opacity: float = 1.0
@export var support_pose: CombatVisualPose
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
	if state == &"dodge":
		var artwork := dodge_artwork_pose()
		if artwork != null:
			return artwork
	return idle_pose if _has_pose(idle_pose, false) else null


var _dodge_artwork: CombatVisualPose


func dodge_artwork_path() -> String:
	const PROFILE_ROOT := "res://combat_visuals/"
	if not resource_path.begins_with(PROFILE_ROOT):
		return ""
	var relative := resource_path.trim_prefix(PROFILE_ROOT)
	var category := relative.get_slice("/", 0)
	var subject := relative.trim_prefix(category + "/").get_basename()
	if subject.get_file() == subject.get_base_dir().get_file():
		subject = subject.get_base_dir()
	return "res://assets/combat_poses".path_join(subject).path_join("dodge.png")


func dodge_artwork_pose() -> CombatVisualPose:
	var path := dodge_artwork_path()
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		_dodge_artwork = null
		return null
	if _dodge_artwork == null or _dodge_artwork.texture.resource_path != path:
		var artwork := ResourceLoader.load(path, "Texture2D") as Texture2D
		if artwork == null:
			return null
		_dodge_artwork = CombatVisualPose.new()
		_dodge_artwork.texture = artwork
	return _dodge_artwork


func resolve_action_pose(event: Dictionary, allow_rig: bool = true) -> CombatVisualPose:
	var ability_id := str(event.get("ability_id", ""))
	var kind := str(event.get("type", ""))
	var poses: CombatVisualPoseSet = ability_poses.get(ability_id)
	if poses != null:
		if kind == "counter":
			var counter := _visual_variant(poses.counter_strike, allow_rig)
			if _has_pose(counter, allow_rig):
				return counter
		var specific := _visual_variant(poses.strike, allow_rig)
		if _has_pose(specific, allow_rig):
			return specific
	if kind in ["attack", "counter", "grip"]:
		return resolve_pose(&"strike", ability_id, allow_rig)
	var support := _visual_variant(support_pose, allow_rig)
	if _has_pose(support, allow_rig):
		return support
	return resolve_pose(&"idle", "", allow_rig)


func has_death_pose() -> bool:
	return dead != null and resolve_pose(&"dead") != resolve_pose(&"idle")


func resolve_impact_profile(ability_id: String = "") -> BattleImpactProfile:
	var override_set: CombatVisualPoseSet = ability_poses.get(ability_id)
	if override_set != null and override_set.impact_profile != null:
		return override_set.impact_profile
	return impact_profile


func _has_pose(pose: CombatVisualPose, allow_rig: bool) -> bool:
	return pose != null and ((pose == idle and uses_idle_rig()) or pose.texture != null or (allow_rig and not pose.rig_animation.is_empty() and ((idle_rig_enabled and idle_rig != null) or (pose.rig_scene != null and pose.rig_canvas_size.x > 0.0 and pose.rig_canvas_size.y > 0.0))))


func should_flip(face_right: bool) -> bool:
	return faces_right != face_right


static func texture_for(profile: CombatVisualProfile, portrait: Texture2D,
		state: StringName = &"idle", ability_id: String = "") -> Texture2D:
	if profile != null:
		var pose: CombatVisualPose = profile.resolve_pose(state, ability_id, false)
		if pose != null and pose.texture != null:
			return pose.texture
	return portrait
