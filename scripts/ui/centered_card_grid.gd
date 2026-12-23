class_name CenteredCardGrid
extends Container

@export var gap := 14
var columns := 1:
	set(value):
		if columns == value:
			return
		columns = maxi(1, value)
		update_minimum_size()
		queue_sort()

func _get_minimum_size() -> Vector2:
	var minimum := Vector2.ZERO
	var row_height := 0.0
	var row_width := 0.0
	for index in range(get_child_count()):
		var child := get_child(index) as Control
		var child_minimum := child.get_combined_minimum_size()
		row_height = maxf(row_height, child_minimum.y)
		row_width += child_minimum.x + (gap if index % columns != 0 else 0)
		if index % columns == columns - 1 or index == get_child_count() - 1:
			minimum.x = maxf(minimum.x, row_width)
			minimum.y += row_height + (gap if index + 1 < get_child_count() else 0)
			row_height = 0.0
			row_width = 0.0
	return minimum

func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN:
		return
	var y := maxf(0.0, (size.y - _get_minimum_size().y) * 0.5)
	for start in range(0, get_child_count(), columns):
		var end := mini(start + columns, get_child_count())
		var row_height := 0.0
		var row_width := float(gap * (end - start - 1))
		for index in range(start, end):
			var minimum := (get_child(index) as Control).get_combined_minimum_size()
			row_width += minimum.x
			row_height = maxf(row_height, minimum.y)
		var x := maxf(0.0, (size.x - row_width) * 0.5)
		for index in range(start, end):
			var child := get_child(index) as Control
			var width := child.get_combined_minimum_size().x
			fit_child_in_rect(child, Rect2(x, y, width, row_height))
			x += width + gap
		y += row_height + gap
