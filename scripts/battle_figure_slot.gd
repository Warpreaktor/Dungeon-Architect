@tool
class_name BattleFigureSlot
extends Control

var portrait: TextureRect

@onready var _bounds: ReferenceRect = $FigureFrame/Bounds
@onready var _ground_marker: Control = $FigureFrame/Bounds/ActiveTurnIndicator
@onready var _hit_area: Control = $HitArea


func attach(value: TextureRect) -> void:
	if portrait == value:
		return
	portrait = value
	_bounds.item_rect_changed.connect(_place_portrait)
	_ground_marker.item_rect_changed.connect(_place_portrait)
	_place_portrait()
	if not Engine.is_editor_hint():
		gui_input.connect(func(event: InputEvent) -> void: portrait.gui_input.emit(event))


func _has_point(point: Vector2) -> bool:
	return is_instance_valid(_hit_area) and _hit_area.get_rect().has_point(point)


func _place_portrait() -> void:
	if not is_instance_valid(portrait) or not is_instance_valid(_bounds) or _bounds.size.x <= 0.0:
		return
	if Engine.is_editor_hint():
		queue_redraw()
		return
	var frame := Rect2(_bounds.get_parent().position + _bounds.position, _bounds.size)
	var side := minf(frame.size.x, frame.size.y)
	var ground := frame.position + _ground_marker.get_rect().get_center()
	portrait.size = BattleFigureLayout.portrait_size(portrait, side) if BattleFigureLayout.is_combat_figure(portrait) else frame.size
	portrait.position = ground - BattleFigureLayout.ground_point(portrait)


func _draw() -> void:
	if not Engine.is_editor_hint() or not is_instance_valid(_bounds):
		return
	var frame := Rect2(_bounds.get_parent().position + _bounds.position, _bounds.size)
	var ground := frame.position + _ground_marker.get_rect().get_center()
	var color := Color(0.36, 0.85, 0.53, 0.85)
	draw_line(Vector2(frame.position.x, ground.y), Vector2(frame.end.x, ground.y), color, 1.0)
	draw_circle(ground, 3.0, color)
