class_name BattleFigureSlot
extends Control

@export_range(0.1, 2.0) var figure_scale: float = 1.0
@export_range(-0.5, 0.5) var horizontal_offset_fraction: float = 0.0
@export_range(-0.5, 0.5) var vertical_offset_fraction: float = 0.0

var portrait: TextureRect
var _side: float
var _depth: float
var _horizontal_offset: float
var _figure_frame: Rect2


func attach(value: TextureRect) -> void:
	if portrait == value:
		return
	portrait = value
	var reference_side := maxf(custom_minimum_size.y, 1.0)
	var top_left := Vector2(portrait.anchor_left, portrait.anchor_top) * reference_side + Vector2(portrait.offset_left, portrait.offset_top)
	var bottom_right := Vector2(portrait.anchor_right, portrait.anchor_bottom) * reference_side + Vector2(portrait.offset_right, portrait.offset_bottom)
	_figure_frame = Rect2(top_left / reference_side, (bottom_right - top_left) / reference_side)
	portrait.set_anchors_preset(Control.PRESET_TOP_LEFT)
	resized.connect(_place_portrait)
	gui_input.connect(func(event: InputEvent) -> void: portrait.gui_input.emit(event))


func fit(side: float, lane_span: float, depth: float, grouped: bool, horizontal_offset: float = 0.0) -> void:
	_side = side
	_depth = depth
	_horizontal_offset = horizontal_offset
	custom_minimum_size = Vector2(0.0, side + lane_span)
	portrait.custom_minimum_size = Vector2.ZERO
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE if grouped else Control.MOUSE_FILTER_STOP
	_place_portrait()


func _has_point(point: Vector2) -> bool:
	if not is_instance_valid(portrait):
		return false
	var top := minf(0.0, portrait.position.y)
	return Rect2(0.0, top, size.x, size.y - top).has_point(point)


func _place_portrait() -> void:
	if not is_instance_valid(portrait) or _side <= 0.0:
		return
	var frame_size := _figure_frame.size * _side * figure_scale
	var side := minf(frame_size.x, frame_size.y)
	portrait.size = BattleFigureLayout.portrait_size(portrait, side) if BattleFigureLayout.is_combat_figure(portrait) else frame_size
	var ground := BattleFigureLayout.ground_point(portrait)
	var frame_ground := _figure_frame.position + _figure_frame.size * BattleFigureLayout.GROUND_POINT
	portrait.position = Vector2(size.x * 0.5, _depth) + _side * (frame_ground - Vector2(0.5, 0.0) + Vector2(horizontal_offset_fraction, vertical_offset_fraction)) + Vector2(_horizontal_offset, 0.0) - ground


func ground_fraction() -> float:
	return _figure_frame.position.y + _figure_frame.size.y * BattleFigureLayout.GROUND_POINT.y + vertical_offset_fraction
