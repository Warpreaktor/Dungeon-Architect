class_name ExpeditionNameEdit
extends LineEdit

const FRAME_PATH := "res://assets/ui/expedition_nameplate.png"
const FRAME_SIDE_RATIO := 0.75
const FRAME_VERTICAL_RATIO := 0.25
const TEXT_PADDING := 8.0
const EDIT_ICON_SIZE := 20.0

var _frame: NinePatchRect
var _hovered := false
var _field_style: StyleBox


func _ready() -> void:
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_font_override("font", preload("res://themes/battle_display_font.tres"))
	add_theme_color_override("font_color", Color(0.94, 0.84, 0.65))
	add_theme_color_override("font_uneditable_color", Color(0.78, 0.70, 0.55))
	add_theme_color_override("caret_color", Color(1.0, 0.85, 0.55))
	add_theme_color_override("font_placeholder_color", Color(0.75, 0.65, 0.48))
	add_theme_color_override("selection_color", Color(0.45, 0.34, 0.20))
	add_theme_color_override("font_selected_color", Color(1.0, 0.94, 0.80))
	_frame = NinePatchRect.new()
	_frame.name = "Nameplate"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.show_behind_parent = true
	add_child(_frame)
	if ResourceLoader.exists(FRAME_PATH):
		_frame.texture = ResourceLoader.load(FRAME_PATH) as Texture2D
	if _frame.texture != null:
		var texture_size := _frame.texture.get_size()
		var side := mini(roundi(texture_size.y * FRAME_SIDE_RATIO), floori(texture_size.x * 0.5))
		var vertical := roundi(texture_size.y * FRAME_VERTICAL_RATIO)
		_frame.patch_margin_left = side
		_frame.patch_margin_right = side
		_frame.patch_margin_top = vertical
		_frame.patch_margin_bottom = vertical
		_field_style = StyleBoxEmpty.new()
	else:
		var fallback := StyleBoxFlat.new()
		fallback.bg_color = Color(0.10, 0.09, 0.08, 0.92)
		fallback.border_color = Color(0.55, 0.40, 0.23)
		fallback.set_border_width_all(1)
		fallback.set_corner_radius_all(4)
		_field_style = fallback
	add_theme_stylebox_override("normal", _field_style)
	add_theme_stylebox_override("read_only", _field_style)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	focus_entered.connect(_refresh_appearance)
	focus_exited.connect(_refresh_appearance)
	resized.connect(_layout_frame)
	visibility_changed.connect(_refresh_appearance)
	_layout_frame()
	_refresh_appearance()


func fit_to_viewport(available: Vector2) -> void:
	var font_size := clampi(roundi(available.x * 0.022), 17, 28)
	add_theme_font_size_override("font_size", font_size)
	custom_minimum_size = Vector2(
		minf(maxf(0.0, available.x - 64.0), clampf(available.x * 0.68, 280.0, 880.0)),
		maxf(48.0, font_size + 24.0))
	_layout_frame()


func _layout_frame() -> void:
	if not is_instance_valid(_frame):
		return
	var height := maxf(size.y, custom_minimum_size.y)
	var side_padding := ceilf(height * FRAME_SIDE_RATIO + EDIT_ICON_SIZE + TEXT_PADDING)
	_field_style.content_margin_left = side_padding
	_field_style.content_margin_right = side_padding
	_field_style.content_margin_top = TEXT_PADDING
	_field_style.content_margin_bottom = TEXT_PADDING
	if _frame.texture != null and height > 0.0:
		var frame_scale := height / _frame.texture.get_height()
		_frame.scale = Vector2.ONE * frame_scale
		_frame.size = Vector2(size.x, height) / frame_scale
	queue_redraw()


func _on_hover_changed(value: bool) -> void:
	_hovered = value
	_refresh_appearance()


func _refresh_appearance() -> void:
	if not is_instance_valid(_frame):
		return
	var highlighted := editable and (_hovered or has_focus()) and is_visible_in_tree()
	_frame.self_modulate = Color.WHITE if highlighted else Color(0.86, 0.84, 0.80)
	if _field_style is StyleBoxFlat:
		_field_style.border_color = Color(0.85, 0.66, 0.38) if highlighted else Color(0.55, 0.40, 0.23)
	queue_redraw()


func _draw() -> void:
	if not editable:
		return
	var center := Vector2(size.x - size.y * FRAME_SIDE_RATIO - EDIT_ICON_SIZE * 0.5, size.y * 0.5)
	var radius := EDIT_ICON_SIZE * 0.35
	var color := Color(0.98, 0.80, 0.47) if _hovered or has_focus() else Color(0.75, 0.60, 0.37)
	var start := center + Vector2(-radius, radius - 3.0)
	var end := center + Vector2(radius - 3.0, -radius)
	var offset := Vector2(3.0, 3.0)
	var tip := center + Vector2(-radius - 2.0, radius + 2.0)
	draw_polyline(PackedVector2Array([tip, start, end, end + offset, start + offset, tip]), color, 1.5, true)
	draw_line(end.lerp(start, 0.22), (end + offset).lerp(start + offset, 0.22), color, 1.5, true)
