class_name TouchInfoOverlay
extends CanvasLayer

const PANEL_BOTTOM_MARGIN: float = 18.0
const TOUCH_HOLD_SECONDS: float = 0.55
const TOUCH_MOVE_TOLERANCE: float = 20.0

var _backdrop: ColorRect
var _panel: GameTooltip
var _heading: Label
var _description: Label
var _scroll: ScrollContainer
var _root: Control
var _touch_holds: Dictionary = {}
var _live_provider: Callable
var _shown_title: String = ""
var _shown_description: String = ""


func _ready() -> void:
	layer = 50
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.01, 0.02, 0.04, 0.65)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_input)
	_root.add_child(_backdrop)
	_panel = GameTooltip.new()
	_panel.interactive = true
	_root.add_child(_panel)
	_heading = _panel.heading
	_description = _panel.description
	_scroll = _panel.scroll
	_panel.close_requested.connect(hide_info)
	_panel.resized.connect(_place_panel)
	_root.hide()
	get_viewport().size_changed.connect(_position_panel)


func show_text(content: String) -> void:
	if content.strip_edges().is_empty():
		return
	var lines: PackedStringArray = content.split("\n", false, 1)
	show_info(lines[0], lines[1] if lines.size() > 1 else "")


func show_info(title: String, description: String) -> void:
	_live_provider = Callable()
	_shown_title = title
	_shown_description = description
	_panel.set_content(title, description)
	_root.show()
	_position_panel()


func show_live_text(provider: Callable) -> void:
	if not provider.is_valid():
		return
	var content := str(provider.call())
	if content.strip_edges().is_empty():
		return
	show_text(content)
	_live_provider = provider


func refresh_live_text() -> void:
	if not is_open() or not _live_provider.is_valid():
		return
	var provider := _live_provider
	var content := str(provider.call())
	if content.strip_edges().is_empty():
		hide_info()
		return
	var lines := content.split("\n", false, 1)
	if lines[0] != _shown_title or (lines[1] if lines.size() > 1 else "") != _shown_description:
		show_live_text(provider)


func hide_info() -> void:
	_live_provider = Callable()
	_root.hide()


func is_open() -> bool:
	return _root.visible


func _position_panel() -> void:
	if _panel == null or not _root.visible:
		return
	_panel.fit_to_viewport(get_viewport().get_visible_rect().size)
	_place_panel()


func _place_panel() -> void:
	if _panel == null or not _root.visible:
		return
	var area := get_viewport().get_visible_rect()
	var wanted := Vector2(area.get_center().x - _panel.size.x * 0.5, area.end.y - _panel.size.y - PANEL_BOTTOM_MARGIN)
	_panel.position = _panel.clamp_position(wanted, area)


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		hide_info()
	elif event is InputEventScreenTouch and event.pressed:
		hide_info()


func _unhandled_key_input(event: InputEvent) -> void:
	if _root.visible and event.is_action_pressed("ui_cancel"):
		hide_info()
		get_viewport().set_input_as_handled()


func attach_long_press(button: BaseButton, detail: Callable) -> void:
	if button == null or not is_instance_valid(button):
		return
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = TOUCH_HOLD_SECONDS
	button.add_child(timer)
	var state: Dictionary = {"active": false, "origin": Vector2.ZERO, "triggered": false}
	_touch_holds[button.get_instance_id()] = state
	timer.timeout.connect(_on_long_press.bind(button, detail))
	button.gui_input.connect(_on_touch_input.bind(button, timer))
	button.tree_exiting.connect(_forget_button.bind(button.get_instance_id()))


func _on_touch_input(event: InputEvent, button: BaseButton, timer: Timer) -> void:
	var state: Dictionary = _touch_holds.get(button.get_instance_id(), {})
	if state.is_empty():
		return
	if event is InputEventScreenTouch:
		if event.pressed and event.index == 0:
			state["origin"] = event.position
			state["active"] = true
			state["triggered"] = false
			timer.start()
		elif not event.pressed and event.index == 0:
			timer.stop()
			state["active"] = false
			if bool(state["triggered"]):
				button.accept_event()
	elif event is InputEventScreenDrag and bool(state.get("active", false)):
		if event.position.distance_to(Vector2(state["origin"])) > TOUCH_MOVE_TOLERANCE:
			timer.stop()
			state["active"] = false
	_touch_holds[button.get_instance_id()] = state


func _on_long_press(button: BaseButton, detail: Callable) -> void:
	if not is_instance_valid(button):
		return
	var state: Dictionary = _touch_holds.get(button.get_instance_id(), {})
	if state.is_empty() or not bool(state.get("active", false)):
		return
	state["triggered"] = true
	_touch_holds[button.get_instance_id()] = state
	if detail.is_valid():
		show_text(str(detail.call()))


func _forget_button(id: int) -> void:
	_touch_holds.erase(id)


func consume_long_press(button: BaseButton) -> bool:
	if button == null or not is_instance_valid(button):
		return false
	var id: int = button.get_instance_id()
	var state: Dictionary = _touch_holds.get(id, {})
	if not bool(state.get("triggered", false)):
		return false
	state["triggered"] = false
	_touch_holds[id] = state
	return true


func attach_tap(control: Control, provider: Callable, live: bool = false) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.gui_input.connect(_on_tap.bind(provider, live))


func _on_tap(event: InputEvent, provider: Callable, live: bool) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed and event.index == 0):
		if live:
			show_live_text(provider)
		else:
			show_text(str(provider.call()))
