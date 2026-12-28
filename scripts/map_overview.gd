@tool
class_name MapOverview
extends Control

## Общий вид исследованной карты: одно представление для окна карты и миникарты.
## Не использует игровую камеру и не раскрывает туман войны.

const WALL_COLOR := Color("#637584")
const FLOOR_COLOR := Color("#283947")
const UNKNOWN_COLOR := Color("#090f17")

@export var miniature: bool = false:
	set(value):
		miniature = value
		queue_redraw()
@export_range(1.0, 100.0, 0.1, "or_greater") var cell_size: float = 18.0:
	set(value):
		cell_size = value
		queue_redraw()
@export_group("Minimap")
@export_range(0.1, 4.0, 0.01) var miniature_scale: float = 0.62:
	set(value):
		miniature_scale = value
		queue_redraw()
@export var outline_color: Color = Color(0.48, 0.88, 0.99, 0.78):
	set(value):
		outline_color = value
		queue_redraw()
@export_range(0.5, 12.0, 0.05) var outline_width: float = 1.65:
	set(value):
		outline_width = value
		queue_redraw()
@export_range(0.5, 20.0, 0.1) var marker_radius: float = 2.8:
	set(value):
		marker_radius = value
		queue_redraw()
@export_range(0.5, 30.0, 0.1) var hero_outline_radius: float = 5.2:
	set(value):
		hero_outline_radius = value
		queue_redraw()
@export_range(0.5, 30.0, 0.1) var hero_radius: float = 3.5:
	set(value):
		hero_radius = value
		queue_redraw()
@export var hero_outline_color: Color = Color(0.02, 0.10, 0.15, 0.9):
	set(value):
		hero_outline_color = value
		queue_redraw()
@export var hero_color: Color = Color(0.55, 1.0, 0.86, 1.0):
	set(value):
		hero_color = value
		queue_redraw()
@export var monster_color: Color = Color(1.0, 0.38, 0.38, 0.95):
	set(value):
		monster_color = value
		queue_redraw()
@export var chest_color: Color = Color(1.0, 0.75, 0.32, 0.95):
	set(value):
		chest_color = value
		queue_redraw()
@export var trap_color: Color = Color(0.88, 0.44, 0.88, 0.95):
	set(value):
		trap_color = value
		queue_redraw()
@export var door_color: Color = Color(1.0, 0.77, 0.39, 0.90):
	set(value):
		door_color = value
		queue_redraw()
@export var merchant_color: Color = Color("#e9ca76"):
	set(value):
		merchant_color = value
		queue_redraw()
@export var energy_source_color: Color = EnergySourceCatalog.MAP_COLOR:
	set(value):
		energy_source_color = value
		queue_redraw()
@export var exit_color: Color = Color(0.45, 1.0, 0.70, 0.95):
	set(value):
		exit_color = value
		queue_redraw()
@export var portal_color: Color = Color(0.60, 0.47, 1.0, 0.95):
	set(value):
		portal_color = value
		queue_redraw()

var session: GameSession
var _zoom_factor: float = 1.0
var _pan := Vector2.ZERO
var _dragging: bool = false
var _touches: Dictionary = {}


func _ready() -> void:
	if not Engine.is_editor_hint():
		mouse_filter = Control.MOUSE_FILTER_IGNORE if miniature else Control.MOUSE_FILTER_STOP
		clip_contents = true
	resized.connect(queue_redraw)


func show_session(value: GameSession) -> void:
	if session != null and session.visibility_changed.is_connected(refresh):
		session.visibility_changed.disconnect(refresh)
	session = value
	if session != null:
		session.visibility_changed.connect(refresh)
	_zoom_factor = 1.0
	_pan = Vector2.ZERO
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func _view_scale() -> float:
	if session == null or session.map_data == null:
		return 1.0
	var data: DungeonMap = session.map_data
	var world := Vector2(data.width, data.height) * cell_size
	if miniature:
		# Ближний радар вокруг героя, не план всего уровня в 200 пикселях.
		return miniature_scale
	return maxf(0.001, minf((size.x - 20.0) / world.x, (size.y - 20.0) / world.y)) * _zoom_factor


func _view_offset(scale: float) -> Vector2:
	var data: DungeonMap = session.map_data
	var world := Vector2(data.width, data.height) * cell_size
	if miniature:
		var hero_center := (Vector2(session.player_pos) + Vector2.ONE * 0.5) * cell_size
		return size * 0.5 - hero_center * scale
	return (size - world * scale) * 0.5 + _pan


func _draw() -> void:
	if Engine.is_editor_hint():
		_draw_editor_preview()
		return
	if not miniature:
		draw_rect(Rect2(Vector2.ZERO, size), UNKNOWN_COLOR)
	if session == null or session.map_data == null or size.x <= 0.0 or size.y <= 0.0:
		return
	if miniature:
		_draw_minimap_overlay()
		return
	var data: DungeonMap = session.map_data
	var scale := _view_scale()
	var offset := _view_offset(scale)
	var cell_pixels := cell_size * scale
	var start_x := clampi(floori(-offset.x / cell_pixels) - 1, 0, data.width)
	var start_y := clampi(floori(-offset.y / cell_pixels) - 1, 0, data.height)
	var end_x := clampi(ceili((size.x - offset.x) / cell_pixels) + 1, 0, data.width)
	var end_y := clampi(ceili((size.y - offset.y) / cell_pixels) + 1, 0, data.height)
	draw_set_transform(offset, 0.0, Vector2.ONE * scale)
	for y in range(start_y, end_y):
		for x in range(start_x, end_x):
			if not session.is_revealed(x, y):
				continue
			var location := Vector2(x, y) * cell_size
			var rect := Rect2(location, Vector2.ONE * cell_size)
			var is_wall := session.visible_terrain(Vector2i(x, y)) == "wall"
			draw_rect(rect, WALL_COLOR if is_wall else FLOOR_COLOR)
			if is_wall:
				continue
			for entity in session.entities_at(x, y):
				if session.is_entity_removed(entity):
					continue
				if session.is_entity_hidden_from_hero(entity):
					continue
				var kind := str(entity.get("type", ""))
				var mark := Color.TRANSPARENT
				match kind:
					"door":
						mark = Color("#c782c8") if session.is_door_trap_visible(entity) else Color("#dfb777")
					"chest":
						if not session.is_chest_open(entity):
							mark = Color("#e49c54")
					"monster":
						if not session.is_visible(x, y):
							continue
						mark = Color("#b95059")
					"trap", SlidingPlates.TRIGGER:
						mark = Color("#c782c8")
					"merchant":
						mark = Color("#e9ca76")
					EnergySourceCatalog.ENTITY_TYPE:
						mark = EnergySourceCatalog.MAP_COLOR
					"stairs_down":
						mark = Color("#6bca9d")
					"portal", "portal_local":
						mark = Color("#977eff")
				if mark.a > 0.0:
					draw_rect(rect.grow(-cell_size * 0.26), mark)
	var hero_center := (Vector2(session.player_pos) + Vector2.ONE * 0.5) * cell_size
	draw_circle(hero_center, cell_size * 0.38, Color("#111a24"))
	draw_circle(hero_center, cell_size * 0.27, Color("#75f0d6"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Прозрачная миникарта в духе ARPG: только контуры открытых проходов
# и маркеры замеченных объектов, без закрашенного прямоугольника.
func _draw_minimap_overlay() -> void:
	var data: DungeonMap = session.map_data
	var scale := _view_scale()
	var origin := _view_offset(scale)
	var cell_pixels := cell_size * scale
	var start_x := maxi(0, floori(-origin.x / cell_pixels) - 1)
	var start_y := maxi(0, floori(-origin.y / cell_pixels) - 1)
	var end_x := mini(data.width, ceili((size.x - origin.x) / cell_pixels) + 1)
	var end_y := mini(data.height, ceili((size.y - origin.y) / cell_pixels) + 1)
	for y in range(start_y, end_y):
		for x in range(start_x, end_x):
			if not session.is_revealed(x, y) or session.visible_terrain(Vector2i(x, y)) == "wall":
				continue
			var top_left := origin + Vector2(x, y) * cell_pixels
			_draw_outline(top_left, cell_pixels,
				not _is_open_neighbor(data, x, y - 1),
				not _is_open_neighbor(data, x, y + 1),
				not _is_open_neighbor(data, x - 1, y),
				not _is_open_neighbor(data, x + 1, y))
			for entity in session.entities_at(x, y):
				if session.is_entity_removed(entity) or session.is_entity_hidden_from_hero(entity):
					continue
				var mark := Color.TRANSPARENT
				match str(entity.get("type", "")):
					"monster":
						if not session.is_visible(x, y):
							continue
						mark = monster_color
					"chest":
						if not session.is_chest_open(entity):
							mark = chest_color
					"trap", SlidingPlates.TRIGGER:
						mark = trap_color
					"door":
						mark = trap_color if session.is_door_trap_visible(entity) else door_color
					"merchant":
						mark = merchant_color
					EnergySourceCatalog.ENTITY_TYPE:
						mark = energy_source_color
					"stairs_down":
						mark = exit_color
					"portal", "portal_local":
						mark = portal_color
				if mark.a > 0.0:
					draw_circle(top_left + Vector2.ONE * cell_pixels * 0.5, marker_radius, mark)
	# Метка героя остаётся в центре, даже если карта намного больше экрана.
	_draw_minimap_hero(size * 0.5)


func _draw_outline(top_left: Vector2, side: float, top: bool, bottom: bool, left: bool, right: bool) -> void:
	var top_right := top_left + Vector2(side, 0.0)
	var bottom_left := top_left + Vector2(0.0, side)
	var bottom_right := top_left + Vector2.ONE * side
	if top:
		draw_line(top_left, top_right, outline_color, outline_width, true)
	if bottom:
		draw_line(bottom_left, bottom_right, outline_color, outline_width, true)
	if left:
		draw_line(top_left, bottom_left, outline_color, outline_width, true)
	if right:
		draw_line(top_right, bottom_right, outline_color, outline_width, true)


func _draw_minimap_hero(center: Vector2) -> void:
	draw_circle(center, hero_outline_radius, hero_outline_color)
	draw_circle(center, hero_radius, hero_color)


func _draw_editor_preview() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var rows := [
		"#############",
		"#.....#.....#",
		"#.###.#.###.#",
		"#...#...#...#",
		"###.##.##.###",
		"#...........#",
		"#.##.#.#.##.#",
		"#....#.#....#",
		"#############",
	]
	var open: Dictionary = {}
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == ".":
				open[Vector2i(x, y)] = true
	var hero := Vector2(6.5, 5.5)
	var side := cell_size * miniature_scale if miniature else maxf(0.001, minf((size.x - 20.0) / rows[0].length(), (size.y - 20.0) / rows.size()))
	var origin := size * 0.5 - hero * side if miniature else (size - Vector2(rows[0].length(), rows.size()) * side) * 0.5
	if not miniature:
		draw_rect(Rect2(Vector2.ZERO, size), UNKNOWN_COLOR)
		for y in rows.size():
			for x in rows[y].length():
				draw_rect(Rect2(origin + Vector2(x, y) * side, Vector2.ONE * side), FLOOR_COLOR if open.has(Vector2i(x, y)) else WALL_COLOR)
	else:
		for cell: Vector2i in open:
			_draw_outline(origin + Vector2(cell) * side, side,
				not open.has(cell + Vector2i.UP), not open.has(cell + Vector2i.DOWN),
				not open.has(cell + Vector2i.LEFT), not open.has(cell + Vector2i.RIGHT))
	var markers := {Vector2i(1, 1): chest_color, Vector2i(11, 1): monster_color,
		Vector2i(6, 3): door_color, Vector2i(1, 5): trap_color,
		Vector2i(11, 5): merchant_color, Vector2i(3, 7): energy_source_color,
		Vector2i(9, 7): exit_color, Vector2i(6, 7): portal_color}
	for cell: Vector2i in markers:
		draw_circle(origin + (Vector2(cell) + Vector2.ONE * 0.5) * side, marker_radius, markers[cell])
	_draw_minimap_hero(origin + hero * side)


func _is_open_neighbor(data: DungeonMap, x: int, y: int) -> bool:
	return data.contains(x, y) and session.is_revealed(x, y) and session.visible_terrain(Vector2i(x, y)) != "wall"


func _zoom_at(point: Vector2, factor: float) -> void:
	if miniature or session == null:
		return
	var previous := _view_scale()
	var origin := _view_offset(previous)
	_zoom_factor = clampf(_zoom_factor * factor, 0.6, 10.0)
	var next := _view_scale()
	var next_origin := _view_offset(next)
	# Точка под курсором остаётся на том же месте после масштабирования.
	_pan = point - (point - origin) * (next / previous) - (next_origin - _pan)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or miniature:
		return
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.15)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / 1.15)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_dragging = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_pan += event.relative
		queue_redraw()
		accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		accept_event()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var old_points: Array = _touches.values()
		var old_position: Vector2 = _touches[event.index]
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_pan += event.position - old_position
		else:
			var new_points: Array = _touches.values()
			var old_a: Vector2 = old_points[0]
			var old_b: Vector2 = old_points[1]
			var new_a: Vector2 = new_points[0]
			var new_b: Vector2 = new_points[1]
			var old_dist := old_a.distance_to(old_b)
			if old_dist > 20.0:
				_zoom_at((old_a + old_b) * 0.5, new_a.distance_to(new_b) / old_dist)
			_pan += (new_a + new_b - old_a - old_b) * 0.5
		queue_redraw()
		accept_event()
