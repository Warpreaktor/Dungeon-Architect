@tool
class_name CombatVisualPose
extends Resource

var _scene_geometry: Dictionary = {}
var _scene_geometry_cached := false

@export var texture: Texture2D:
	get:
		var source := scene_geometry().get("texture", texture) as Texture2D
		return fallback_pose.texture if source == null and fallback_pose != null else source
@export var rig_scene: PackedScene:
	set(value):
		if rig_scene != null and rig_scene.changed.is_connected(invalidate_scene_geometry):
			rig_scene.changed.disconnect(invalidate_scene_geometry)
		rig_scene = value
		invalidate_scene_geometry()
		if rig_scene != null:
			rig_scene.changed.connect(invalidate_scene_geometry)
		notify_property_list_changed()
@export var rig_canvas_size: Vector2 = Vector2.ZERO:
	set(value):
		rig_canvas_size = value
		invalidate_scene_geometry()
@export var ground_anchor: Vector2 = Vector2(0.5, 1.0):
	get:
		return CombatPoseScene.anchor(scene_geometry(), "ground", ground_anchor)
@export var hit_anchor: Vector2 = Vector2(0.5, 0.4):
	get:
		return CombatPoseScene.anchor(scene_geometry(), "hit", hit_anchor)
@export var effect_anchor: Vector2 = Vector2(0.5, 0.4):
	get:
		return CombatPoseScene.anchor(scene_geometry(), "effect", effect_anchor)
@export var mouth_anchor: Vector2 = Vector2(-1.0, -1.0):
	get:
		return CombatPoseScene.anchor(scene_geometry(), "mouth", mouth_anchor if mouth_anchor.x >= 0.0 else effect_anchor)
@export var contact_anchor: Vector2 = Vector2(-1.0, -1.0):
	get:
		return CombatPoseScene.anchor(scene_geometry(), "contact", contact_anchor)
@export_range(0.1, 4.0, 0.01) var height_scale: float = 1.0:
	get:
		var data := scene_geometry()
		return (data["bounds"] as Rect2).size.y / CombatPoseScene.REFERENCE_HEIGHT if not data.is_empty() else height_scale
@export var fallback_pose: CombatVisualPose:
	set(value):
		fallback_pose = value
		notify_property_list_changed()
@export var embedded_slash: bool = false
@export var rig_animation: StringName
@export var rig_miss_animation: StringName
@export var rig_hold_animation: StringName
@export_range(-1.0, 1.0, 0.01) var rig_hold_progress: float = -1.0
@export_range(-1.0, 1.0, 0.01) var target_contact_height_fraction: float = -1.0
@export var suppress_impact_visual: bool = false
@export var pose_shader: Shader
@export var pose_shader_parameters: Dictionary = {}
@export var preserve_on_hurt: bool = false
@export_range(0.0, 1.0, 0.01) var rig_progress: float = 0.0


func invalidate_scene_geometry() -> void:
	_scene_geometry.clear()
	_scene_geometry_cached = false


func scene_geometry() -> Dictionary:
	if rig_scene == null or rig_canvas_size != Vector2.ZERO:
		return {}
	if not _scene_geometry_cached:
		_scene_geometry_cached = true
		var instance := rig_scene.instantiate()
		if instance is CombatPoseScene:
			_scene_geometry = (instance as CombatPoseScene).geometry()
		if instance != null:
			instance.free()
	return _scene_geometry


func has_scene_layout() -> bool:
	return not scene_geometry().is_empty()


func _validate_property(property: Dictionary) -> void:
	if property.name in [&"texture", &"ground_anchor", &"hit_anchor", &"effect_anchor", &"contact_anchor", &"height_scale", &"rig_canvas_size"] and has_scene_layout():
		property.usage = PROPERTY_USAGE_NONE
	elif property.name == &"texture" and fallback_pose != null:
		property.usage = PROPERTY_USAGE_NONE


func has_contact_anchor() -> bool:
	if has_scene_layout():
		return scene_geometry().has("contact")
	return contact_anchor.x >= 0.0 and contact_anchor.x <= 1.0 and contact_anchor.y >= 0.0 and contact_anchor.y <= 1.0


func rendered_size(reference_height: float, canvas_size: Vector2 = Vector2.ZERO) -> Vector2:
	if canvas_size == Vector2.ZERO:
		var data := scene_geometry()
		if not data.is_empty():
			return (data["bounds"] as Rect2).size * (reference_height / CombatPoseScene.REFERENCE_HEIGHT)
		if texture != null:
			canvas_size = texture.get_size()
	if canvas_size.y <= 0.0:
		return Vector2.ZERO
	var height: float = reference_height * height_scale
	return Vector2(height * canvas_size.x / canvas_size.y, height)


static func point_offset(point: Vector2, size: Vector2, flip_h: bool) -> Vector2:
	return Vector2(1.0 - point.x if flip_h else point.x, point.y) * size
