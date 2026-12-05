class_name RewardLevelPanel
extends Control

signal item_selected(index: int)

const SLOT_COUNT := 3
const MINIMUM_HEIGHT := 68.0
const PANEL_TEXTURE: Texture2D = preload("res://assets/ui/reward_level/panel.png")
const STAR_TEXTURE: Texture2D = preload("res://assets/ui/reward_level/star.png")
const SLOT_CENTERS := [0.269, 0.5, 0.731]
const STAR_SCALE := 0.61
const DISABLED_MODULATE := Color(0.42, 0.42, 0.42, 1.0)

var disabled: bool = false:
	set(value):
		disabled = value
		_update_interaction()

var _selected_level: int = 1
var _hover_level: int = 0
var _touch_index: int = -1
var _touch_origin: Vector2
var _touch_level: int = 0


func _ready() -> void:
	_update_interaction()
	focus_mode = Control.FOCUS_NONE
	mouse_exited.connect(_mouse_exited)
	visibility_changed.connect(_reset_preview)


func _update_interaction() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE if disabled else Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	self_modulate = DISABLED_MODULATE if disabled else Color.WHITE
	_reset_preview()


func _get_minimum_size() -> Vector2:
	var aspect: float = float(PANEL_TEXTURE.get_width()) / PANEL_TEXTURE.get_height()
	return Vector2(MINIMUM_HEIGHT * aspect, MINIMUM_HEIGHT)


func select(index: int) -> void:
	_selected_level = clampi(index + 1, 1, SLOT_COUNT)
	_reset_preview()


func get_selected_id() -> int:
	return _selected_level


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var hovered := _level_at(event.position)
		if hovered != _hover_level:
			_hover_level = hovered
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			var picked := _level_at(event.position)
			if picked > 0:
				_set_level(picked)
				accept_event()
	elif event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and _touch_index < 0:
			_touch_level = _level_at(event.position)
			if _touch_level > 0:
				_touch_index = event.index
				_touch_origin = event.position
				_hover_level = 0
				queue_redraw()
		elif not event.pressed and event.index == _touch_index:
			var picked := _level_at(event.position)
			var valid: bool = not event.canceled and picked == _touch_level and event.position.distance_to(_touch_origin) <= _scroll_deadzone()
			_touch_index = -1
			_touch_level = 0
			if valid:
				_set_level(picked)
				accept_event()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		if event.position.distance_to(_touch_origin) > _scroll_deadzone():
			_touch_index = -1
			_touch_level = 0


func _scroll_deadzone() -> float:
	var parent := get_parent()
	while parent != null:
		if parent is ScrollContainer:
			return maxf(1.0, parent.scroll_deadzone)
		parent = parent.get_parent()
	return 12.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN:
		_reset_preview()


func _mouse_exited() -> void:
	if _hover_level != 0:
		_hover_level = 0
		queue_redraw()


func _reset_preview() -> void:
	_hover_level = 0
	_touch_index = -1
	_touch_level = 0
	queue_redraw()


func _panel_rect() -> Rect2:
	var texture_size := PANEL_TEXTURE.get_size()
	var scale_factor := minf(size.x / texture_size.x, size.y / texture_size.y)
	var panel_size := texture_size * scale_factor
	return Rect2((size - panel_size) * 0.5, panel_size)


func _star_rect(slot_index: int) -> Rect2:
	var panel := _panel_rect()
	var star_size := Vector2.ONE * panel.size.y * STAR_SCALE
	var center := panel.position + panel.size * Vector2(SLOT_CENTERS[slot_index], 0.487)
	return Rect2(center - star_size * 0.5, star_size)


func _draw() -> void:
	var panel := _panel_rect()
	if panel.size.x <= 0.0 or panel.size.y <= 0.0:
		return
	draw_texture_rect(PANEL_TEXTURE, panel, false)
	var visible_level := _hover_level if _hover_level > 0 else _selected_level
	for slot_index in range(visible_level):
		draw_texture_rect(STAR_TEXTURE, _star_rect(slot_index), false)


func _level_at(point: Vector2) -> int:
	var panel := _panel_rect()
	if not panel.has_point(point):
		return 0
	var relative := (point - panel.position) / panel.size
	if relative.x < 0.15 or relative.x > 0.85 or relative.y < 0.12 or relative.y > 0.88:
		return 0
	for slot_index in range(SLOT_COUNT - 1):
		if relative.x < (SLOT_CENTERS[slot_index] + SLOT_CENTERS[slot_index + 1]) * 0.5:
			return slot_index + 1
	return SLOT_COUNT


func _set_level(level: int) -> void:
	if disabled:
		return
	var normalized := clampi(level, 1, SLOT_COUNT)
	if normalized == _selected_level:
		return
	_selected_level = normalized
	queue_redraw()
	item_selected.emit(_selected_level - 1)
