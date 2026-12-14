class_name PersonalArmamentControl
extends Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	expand_icon = true
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for style_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(7)
		style.set_border_width_all(1)
		style.bg_color = Color(0.06, 0.09, 0.14, 0.97)
		style.border_color = Color(0.36, 0.49, 0.57)
		if style_name in ["hover", "pressed", "focus"]:
			style.bg_color = Color(0.13, 0.24, 0.29, 0.95)
			style.border_color = Color(0.9, 0.72, 0.38)
			style.set_border_width_all(2)
		style.draw_center = style_name != "focus"
		for margin in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			style.set_content_margin(margin, 6)
		add_theme_stylebox_override(style_name, style)
	set_selected(false)
	configure(null)


func configure(armament: PersonalArmamentState) -> void:
	var definition: PersonalArmamentDefinition = armament.definition if armament != null else null
	icon = definition.icon if definition != null else null
	tooltip_text = definition.display_name if definition != null else ""
	disabled = definition == null
	visible = definition != null


func set_control_size(side: float) -> void:
	var margin := minf(6.0, side * 0.1)
	for style_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := get_theme_stylebox(style_name) as StyleBoxFlat
		for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			style.set_content_margin(edge, margin)
	custom_minimum_size = Vector2(side, side)
	size = Vector2(side, side)


func set_selected(value: bool) -> void:
	var style := get_theme_stylebox("normal") as StyleBoxFlat
	style.bg_color = Color(0.13, 0.24, 0.29, 0.95) if value else Color(0.06, 0.09, 0.14, 0.97)
	style.border_color = Color(0.9, 0.72, 0.38) if value else Color(0.36, 0.49, 0.57)
	style.set_border_width_all(2 if value else 1)
