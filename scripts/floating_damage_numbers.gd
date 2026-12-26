class_name FloatingDamageNumbers
extends RefCounted

const HEALTH_COLOR := Color("#ff6969")
const ARMOR_COLOR := Color("#67c8ff")


static func spawn(parent: Control, numbers: Array[Dictionary], center_x: float, start_y: float, field: Rect2, travel: float = 54.0, font_size: int = 31) -> Control:
	var group := HBoxContainer.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.z_index = 2
	group.add_theme_constant_override("separation", 12)
	parent.add_child(group)
	for number in numbers:
		var label := Label.new()
		label.text = str(number["text"])
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", number["ink"])
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.add_child(label)
	group.size = group.get_combined_minimum_size()
	group.position = Vector2(
		clampf(center_x - group.size.x * 0.5, field.position.x, maxf(field.position.x, field.end.x - group.size.x)),
		maxf(start_y - group.size.y, field.position.y + travel))
	var float_tween := group.create_tween()
	float_tween.tween_property(group, "position:y", group.position.y - travel, 0.98)
	float_tween.parallel().tween_property(group, "modulate:a", 0.0, 0.98).set_delay(0.32)
	float_tween.tween_callback(group.queue_free)
	return group
