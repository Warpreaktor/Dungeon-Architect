class_name GameConfirmationDialog
extends Window

signal confirmed
signal canceled

const ART_PATH := "res://assets/ui/confirmation_dialog.png"
const DISPLAY_FONT := preload("res://themes/battle_display_font.tres")
const ASPECT := 1447.0 / 1087.0
const BODY_RECT := Rect2(0.10, 0.205, 0.80, 0.465)
const CANCEL_RECT := Rect2(0.145, 0.713, 0.337, 0.155)
const OK_RECT := Rect2(0.525, 0.713, 0.337, 0.155)
const CLOSE_RECT := Rect2(0.855, 0.065, 0.135, 0.165)

var dialog_text := ""
var ok_button_text := "Подтвердить"
var cancel_button_text := "Отмена"
var dialog_hide_on_ok := true
var _art: TextureRect
var _surface: Control
var _body: ScrollContainer
var _content: VBoxContainer
var _heading: Label
var _message: Label
var _ok: Button
var _cancel: Button
var _close: Button
var _event_icon: TextureRect
var _requested_size := Vector2i.ZERO
var _size_ratio := 0.92


func _init() -> void:
	visible = false
	borderless = true
	unresizable = true
	transient = true
	exclusive = true
	transparent_bg = true
	transparent = true
	wrap_controls = false


func _ready() -> void:
	_surface = Control.new()
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art = TextureRect.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if ResourceLoader.exists(ART_PATH, "Texture2D"):
		_art.texture = ResourceLoader.load(ART_PATH) as Texture2D
	_surface.add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _art.texture == null:
		var panel := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color("151e29")
		style.border_color = Color("c19755")
		style.set_border_width_all(3)
		style.set_corner_radius_all(8)
		panel.add_theme_stylebox_override("panel", style)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_surface.add_child(panel)
		_place(panel, Rect2(0.025, 0.09, 0.95, 0.85))
	_body = ScrollContainer.new()
	_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body.follow_focus = true
	_surface.add_child(_body)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_body.add_child(_content)
	_heading = _make_label(true)
	_message = _make_label(false)
	_content.add_child(_heading)
	_event_icon = TextureRect.new()
	_event_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_event_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_event_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_event_icon.hide()
	_content.add_child(_event_icon)
	_content.add_child(_message)
	_cancel = _make_button()
	_ok = _make_button()
	_close = _make_button()
	_close.text = "×" if _art.texture == null else ""
	_close.tooltip_text = "Закрыть"
	_close.accessibility_name = "Закрыть"
	_cancel.pressed.connect(_cancel_action)
	_ok.pressed.connect(_confirm_action)
	_close.pressed.connect(_cancel_action)
	close_requested.connect(_cancel_action)
	size_changed.connect(_layout)
	get_parent().get_window().size_changed.connect(_resize_open_dialog)
	_layout()


func _make_label(heading: bool) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("e8d1a3") if heading else Color("e4e6eb"))
	if heading:
		label.add_theme_font_override("font", DISPLAY_FONT)
	return label


func _make_button() -> Button:
	var button := Button.new()
	button.add_theme_font_override("font", DISPLAY_FONT)
	button.add_theme_color_override("font_color", Color("f3dbac"))
	button.add_theme_color_override("font_hover_color", Color("fff1ce"))
	button.add_theme_color_override("font_pressed_color", Color("ffe5ad"))
	button.add_theme_color_override("font_disabled_color", Color("8b8985"))
	button.clip_text = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color.TRANSPARENT
		style.set_corner_radius_all(5)
		if _art.texture == null:
			style.bg_color = Color("332719")
			style.border_color = Color("c19755")
			style.set_border_width_all(1)
		if state == "hover":
			style.bg_color = Color(1.0, 0.75, 0.35, 0.12)
		elif state == "pressed":
			style.bg_color = Color(0.0, 0.0, 0.0, 0.24)
		elif state == "disabled":
			style.bg_color = Color(0.0, 0.0, 0.0, 0.35)
		elif state == "focus":
			style.bg_color = Color(1.0, 0.75, 0.35, 0.12)
			style.set_border_width_all(0)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			style.set_content_margin(side, 0)
		button.add_theme_stylebox_override(state, style)
	_surface.add_child(button)
	return button


func set_event_icon(texture: Texture2D) -> void:
	_event_icon.texture = texture
	_event_icon.visible = texture != null


func add_content(control: Control) -> void:
	_content.add_child(control)


func get_ok_button() -> Button:
	return _ok


func get_cancel_button() -> Button:
	return _cancel


func get_close_button() -> Button:
	return _close


func present(requested_size: Vector2i = Vector2i.ZERO, ratio: float = 0.92) -> void:
	_heading.text = title
	_heading.visible = not title.is_empty()
	_message.text = dialog_text
	_message.visible = not dialog_text.is_empty()
	_ok.text = ok_button_text
	_cancel.text = cancel_button_text
	_requested_size = requested_size
	_size_ratio = ratio
	popup_centered(_fitted_size())
	_layout()
	_body.scroll_vertical = 0
	_body.scroll_horizontal = 0
	_cancel.grab_focus()


func _parent_scale() -> float:
	return maxf(0.01, get_parent().get_window().get_screen_transform().get_scale().x)


func _fitted_size() -> Vector2i:
	var available := get_parent().get_window().get_visible_rect().size * _size_ratio
	var width := maxf(480.0 / _parent_scale(), float(_requested_size.x))
	width = maxf(width, float(_requested_size.y) * ASPECT)
	for child in _content.get_children():
		if child != _heading and child != _message and child != _event_icon:
			width = maxf(width, child.get_combined_minimum_size().x / BODY_RECT.size.x + 24.0)
	width = maxf(1.0, minf(width, minf(available.x, available.y * ASPECT)))
	return Vector2i(roundi(width), roundi(width / ASPECT))


func _resize_open_dialog() -> void:
	if visible:
		size = _fitted_size()
		move_to_center()
		_layout()


func _place(control: Control, rect: Rect2) -> void:
	control.anchor_left = rect.position.x
	control.anchor_top = rect.position.y
	control.anchor_right = rect.end.x
	control.anchor_bottom = rect.end.y
	control.offset_left = 0
	control.offset_top = 0
	control.offset_right = 0
	control.offset_bottom = 0


func _layout() -> void:
	if not is_instance_valid(_body):
		return
	_place(_body, BODY_RECT)
	_place(_cancel, CANCEL_RECT)
	_place(_ok, OK_RECT)
	_place(_close, CLOSE_RECT)
	var scale_factor := _parent_scale()
	var font_size := roundi(clampf(size.x * scale_factor * 0.035, 14.0, 24.0) / scale_factor)
	var message_size := roundi(clampf(size.x * scale_factor * 0.035, 12.0, 24.0) / scale_factor)
	_heading.add_theme_font_size_override("font_size", message_size + roundi(2.0 / scale_factor))
	_message.add_theme_font_size_override("font_size", message_size)
	_event_icon.custom_minimum_size = Vector2.ONE * (clampf(size.x * scale_factor * 0.08, 24.0, 48.0) / scale_factor)
	var simple := _content.get_child_count() == 3
	_content.alignment = BoxContainer.ALIGNMENT_CENTER if simple else BoxContainer.ALIGNMENT_BEGIN
	_content.custom_minimum_size.y = size.y * BODY_RECT.size.y if simple else 0.0
	for button in [_ok, _cancel, _close]:
		var fitted := font_size
		var font: Font = button.get_theme_font("font")
		var width := size.x * (CLOSE_RECT.size.x if button == _close else OK_RECT.size.x) * 0.77
		while fitted > roundi(10.0 / scale_factor) and font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x > width:
			fitted -= 1
		button.add_theme_font_size_override("font_size", fitted)
	for child in _content.get_children():
		if child is ScrollContainer:
			child.custom_minimum_size.y = maxf(100.0, size.y * BODY_RECT.size.y - font_size * 3.0)


func _confirm_action() -> void:
	if not visible or _ok.disabled:
		return
	if dialog_hide_on_ok:
		hide()
	confirmed.emit()


func _cancel_action() -> void:
	if not visible:
		return
	hide()
	canceled.emit()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		_cancel_action()
