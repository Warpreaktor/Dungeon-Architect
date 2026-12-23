@tool
class_name ActiveTurnIndicator
extends TextureRect

@export_group("Marker Geometry")
@export_range(0.01, 4.0, 0.01, "or_greater") var width_factor: float = 1.20:
	set(value):
		width_factor = value
		_update_preview()
@export_range(0.01, 2.0, 0.01, "or_greater") var depth_ratio: float = 0.26:
	set(value):
		depth_ratio = value
		_update_preview()
@export_range(-1.0, 1.0, 0.01, "or_less", "or_greater") var vertical_offset: float = 0.0:
	set(value):
		vertical_offset = value
		_update_preview()


func _ready() -> void:
	_update_preview()


func marker_rect(body_height: float, stance_width_fraction: float) -> Rect2:
	var width := body_height * stance_width_fraction * width_factor
	var marker_size := Vector2(width, width * depth_ratio)
	return Rect2(Vector2(0.0, body_height * vertical_offset) - marker_size * 0.5, marker_size)


func fit_to_canvas(ground: Vector2, canvas_size: Vector2, body_height: float, stance_width_fraction: float) -> void:
	var rect := marker_rect(body_height, stance_width_fraction)
	anchor_left = (ground.x + rect.position.x) / canvas_size.x
	anchor_right = (ground.x + rect.end.x) / canvas_size.x
	anchor_top = (ground.y + rect.position.y) / canvas_size.y
	anchor_bottom = (ground.y + rect.end.y) / canvas_size.y
	offset_left = 0.0
	offset_right = 0.0
	offset_top = 0.0
	offset_bottom = 0.0


func _update_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree() or get_tree().edited_scene_root != self:
		return
	var rect := marker_rect(400.0, 0.5)
	size = rect.size
	position = rect.position
