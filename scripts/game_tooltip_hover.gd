extends CanvasLayer

const HOVER_DELAY: float = 0.35
const MOVE_TOLERANCE: float = 4.0

var _popup: GameTooltip
var _source: Control
var _content: String = ""
var _elapsed: float = 0.0
var _mouse_origin: Vector2
var _mouse_active: bool = not OS.has_feature("mobile")


func _ready() -> void:
	layer = 100
	_popup = GameTooltip.new()
	add_child(_popup)
	_popup.hide()
	_popup.resized.connect(_position_popup)
	get_viewport().size_changed.connect(_reset)
	var window := get_viewport() as Window
	if window != null:
		window.mouse_exited.connect(_reset)
		window.focus_exited.connect(_reset)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_mouse_active = false
		_reset()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse_active = true
	elif event is InputEventMouseButton:
		if event.pressed and _popup.visible and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var bar := _popup.scroll.get_v_scroll_bar()
			if _popup.scroll.visible and bar.visible:
				_popup.scroll.scroll_vertical += -36 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 36
				get_viewport().set_input_as_handled()
				return
		_reset()
	elif event.is_action_pressed("ui_cancel"):
		_reset()


func _process(delta: float) -> void:
	var viewport := get_viewport()
	var window := viewport as Window
	if not _mouse_active or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or viewport.gui_is_dragging() or (window != null and not window.has_focus()):
		_reset()
		return
	var pointer := viewport.get_mouse_position()
	if not viewport.get_visible_rect().has_point(pointer):
		_reset()
		return
	var control := viewport.gui_get_hovered_control()
	var content := ""
	while is_instance_valid(control) and control.is_visible_in_tree():
		content = control.get_tooltip(control.get_local_mouse_position()).strip_edges()
		if not content.is_empty():
			break
		if control.mouse_filter == Control.MOUSE_FILTER_STOP or control.top_level:
			break
		control = control.get_parent_control()
	if content.is_empty() or not is_instance_valid(control):
		_reset()
		return
	if not is_instance_valid(_source) or control != _source or content != _content:
		_reset()
		_source = control
		_content = content
		_mouse_origin = pointer
	elif not _popup.visible and pointer.distance_to(_mouse_origin) > MOVE_TOLERANCE:
		_elapsed = 0.0
		_mouse_origin = pointer
	_elapsed += delta
	if _elapsed < HOVER_DELAY:
		return
	if not _popup.visible:
		var lines := content.split("\n", false, 1)
		var icon: Texture2D = (control as Button).icon if control is Button else null
		_popup.set_content(lines[0], lines[1] if lines.size() > 1 else "", icon)
		_popup.show()
		_popup.fit_to_viewport(viewport.get_visible_rect().size)
		_position_popup()
		call_deferred("_position_popup")


func _position_popup() -> void:
	if not _popup.visible or not is_instance_valid(_source):
		return
	var viewport := get_viewport()
	var anchor := _source.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _source.size)
	if anchor.size.y > viewport.get_visible_rect().size.y * 0.25:
		anchor = Rect2(viewport.get_mouse_position(), Vector2.ZERO)
	_popup.place_above(anchor, viewport.get_visible_rect())


func _reset() -> void:
	_source = null
	_content = ""
	_elapsed = 0.0
	if is_instance_valid(_popup):
		_popup.hide()
