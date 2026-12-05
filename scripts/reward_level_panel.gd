class_name RewardLevelPanel
extends Control

signal item_selected(index: int)

const SLOT_COUNT := 3
const MINIMUM_HEIGHT := 68.0
const PANEL_TEXTURE_PATH := "res://assets/ui/reward_level/panel.png"
const STAR_TEXTURE_PATH := "res://assets/ui/reward_level/star.png"

var _selected_level: int = 1
var _hover_level: int = 0
var _panel_texture: Texture2D
var _star_texture: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE
	tooltip_text = "Уровень награды"
	_panel_texture = _load_texture(PANEL_TEXTURE_PATH)
	_star_texture = _load_texture(STAR_TEXTURE_PATH)
	queue_redraw()


func _get_minimum_size() -> Vector2:
	var texture_size := Vector2(2048.0, 682.0)
	if _panel_texture != null:
		texture_size = _panel_texture.get_size()
	if texture_size.y <= 0.0:
		return Vector2(210.0, MINIMUM_HEIGHT)
	return Vector2(MINIMUM_HEIGHT * texture_size.x / texture_size.y, MINIMUM_HEIGHT)


func select(index: int) -> void:
	_selected_level = clampi(index + 1, 1, SLOT_COUNT)
	queue_redraw()


func get_selected_id() -> int:
	return _selected_level


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered: int = _level_at(event.position)
		if hovered != _hover_level:
			_hover_level = hovered
			queue_redraw()
		accept_event()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var picked: int = _level_at(event.position)
		if picked > 0:
			_set_level(picked)
			accept_event()
		return
	if event is InputEventScreenTouch and event.pressed:
		var touch_level: int = _level_at(event.position)
		if touch_level > 0:
			_set_level(touch_level)
			accept_event()


func _mouse_exited() -> void:
	if _hover_level != 0:
		_hover_level = 0
		queue_redraw()


func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var visible_level: int = _hover_level if _hover_level > 0 else _selected_level
	var content := bounds.grow_individual(-size.x * 0.11, -size.y * 0.14, -size.x * 0.11, -size.y * 0.14)
	var slot_width: float = content.size.x / float(SLOT_COUNT)
	var draw_star_size: float = minf(slot_width * 0.82, content.size.y * 0.9)
	for slot_index in range(SLOT_COUNT):
		if slot_index >= visible_level or _star_texture == null:
			continue
		var center := Vector2(content.position.x + slot_width * (float(slot_index) + 0.5), size.y * 0.505)
		var rect := Rect2(center - Vector2.ONE * draw_star_size * 0.5, Vector2.ONE * draw_star_size)
		draw_texture_rect(_star_texture, rect, true)
	if _panel_texture != null:
		draw_texture_rect(_panel_texture, bounds, true)


func _level_at(point: Vector2) -> int:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return 0
	var horizontal_margin: float = size.x * 0.08
	var vertical_margin: float = size.y * 0.16
	var active_rect := Rect2(Vector2(horizontal_margin, vertical_margin), Vector2(maxf(size.x - horizontal_margin * 2.0, 1.0), maxf(size.y - vertical_margin * 2.0, 1.0)))
	if not active_rect.has_point(point):
		return 0
	var local_x: float = clampf(point.x - active_rect.position.x, 0.0, active_rect.size.x - 0.001)
	return int(floor(local_x / active_rect.size.x * float(SLOT_COUNT))) + 1


func _set_level(level: int) -> void:
	var normalized: int = clampi(level, 1, SLOT_COUNT)
	if normalized == _selected_level:
		return
	_selected_level = normalized
	queue_redraw()
	item_selected.emit(_selected_level - 1)


func _load_texture(path: String) -> Texture2D:
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image.is_empty():
		return null
	return ImageTexture.create_from_image(image)
