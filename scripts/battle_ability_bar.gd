class_name BattleAbilityBar
extends Container

const FRAME: Texture2D = preload("res://assets/hud/battle/abilities_slots_six.webp")
const CELLS: Array[Rect2] = [
	Rect2(49, 94, 68, 70), Rect2(131, 94, 68, 70),
	Rect2(213, 94, 68, 70), Rect2(295, 94, 68, 70),
	Rect2(377, 94, 68, 70), Rect2(459, 94, 68, 70),
]

var _panel_scale: float = 0.65
var align_left: bool = false


func panel_count() -> int:
	return maxi(1, ceili(float(get_child_count()) / float(CELLS.size())))


func panel_size() -> Vector2:
	return FRAME.get_size() * _panel_scale


func fit_available(available_width: float, preferred_height: float) -> void:
	if available_width <= 0.0 or preferred_height <= 0.0:
		return
	_panel_scale = minf(available_width / FRAME.get_width(), preferred_height / FRAME.get_height())
	update_minimum_size()
	queue_sort()
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return panel_size() * Vector2(panel_count(), 1)


func _panel_origin(index: int) -> Vector2:
	var panel := panel_size()
	return Vector2((0.0 if align_left else maxf(0.0, (size.x - panel.x * panel_count()) * 0.5)) + panel.x * index, 0.0)


func cell_rect(index: int) -> Rect2:
	var panel := floori(float(index) / float(CELLS.size()))
	var cell := CELLS[index % CELLS.size()]
	return Rect2(_panel_origin(panel) + cell.position * _panel_scale, cell.size * _panel_scale)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		for index in range(get_child_count()):
			var slot := get_child(index) as Control
			if slot != null:
				fit_child_in_rect(slot, cell_rect(index))
		queue_redraw()


func _draw() -> void:
	for index in range(panel_count()):
		draw_texture_rect(FRAME, Rect2(_panel_origin(index), panel_size()), false)
