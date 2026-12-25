@tool
class_name ActiveTurnIndicator
extends Control

@export var marker_texture: Texture2D
@export var reference_stance_width: float = 200.0

var _authored_rect := Rect2()
var _fitted := false


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var image := $Image as TextureRect
	image.texture = marker_texture
	image.show()


func marker_rect(body_height: float, stance_width_fraction: float) -> Rect2:
	var factor := body_height * stance_width_fraction / maxf(reference_stance_width, 1.0)
	var rect := _authored_rect if _fitted else _layout_rect()
	return Rect2(rect.position * factor, rect.size * factor)


func _layout_rect() -> Rect2:
	return Rect2(Vector2(offset_left, offset_top), Vector2(offset_right - offset_left, offset_bottom - offset_top))


func fit_to_canvas(ground: Vector2, canvas_size: Vector2, body_height: float, stance_width_fraction: float) -> void:
	if not _fitted:
		_authored_rect = _layout_rect()
		_fitted = true
	var rect := marker_rect(body_height, stance_width_fraction)
	anchor_left = (ground.x + rect.position.x) / canvas_size.x
	anchor_right = (ground.x + rect.end.x) / canvas_size.x
	anchor_top = (ground.y + rect.position.y) / canvas_size.y
	anchor_bottom = (ground.y + rect.end.y) / canvas_size.y
	offset_left = 0.0
	offset_right = 0.0
	offset_top = 0.0
	offset_bottom = 0.0
