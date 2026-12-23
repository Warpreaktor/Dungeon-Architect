class_name BattleFigureSlot
extends Control

@export_range(0.1, 2.0) var figure_scale: float = 1.0
@export_range(-0.5, 0.5) var horizontal_offset_fraction: float = 0.0
@export_range(-0.5, 0.5) var vertical_offset_fraction: float = 0.0

var portrait: TextureRect
var _side: float
var _depth: float
var _horizontal_offset: float


func attach(value: TextureRect) -> void:
	var column := value.get_parent()
	var index := value.get_index()
	mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(self)
	column.move_child(self, index)
	value.reparent(self, false)
	portrait = value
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
	if not is_instance_valid(portrait):
		return
	portrait.size = BattleFigureLayout.portrait_size(portrait, _side * figure_scale)
	var ground := BattleFigureLayout.ground_point(portrait)
	portrait.position = Vector2(size.x * (0.5 + horizontal_offset_fraction) - ground.x, _depth + _side * (BattleFigureLayout.GROUND_POINT.y + vertical_offset_fraction) - ground.y)
