@tool
class_name AdventureDepthView
extends Control

@export var floor_scene: PackedScene
@export_range(2, 12) var visible_floor_limit := 6
@export var maximum_extent := Vector2(120, 156)
@export var platform_extent := Vector2(80, 28)
@export var platform_thickness := 5.0
@export var stair_gap := 12.0
@export var edge_padding := 4.0
@export var minimum_extent := Vector2(32, 24)
@export var completed_tint := Color.WHITE
@export var current_tint := Color(1.0, 0.82, 0.47)
@export var current_surface := Color(0.52, 0.39, 0.22)
@export var current_rim := Color(0.87, 0.7, 0.42)
@export var oldest_opacity := 0.28
@export var preview_dimensions: Array[Vector2i] = [Vector2i(20, 20), Vector2i(22, 22), Vector2i(23, 23), Vector2i(25, 25), Vector2i(27, 27)]

var _completed: Array[Vector2i] = []
var _candidate := Vector2i.ZERO
var _older_hidden := false
var _preview_signature := 0
var _floors: Node2D


func _ready() -> void:
	_floors = $Floors
	set_process(Engine.is_editor_hint())
	resized.connect(_refresh)
	if Engine.is_editor_hint():
		_refresh_preview()
	else:
		_refresh()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		var signature := hash([floor_scene, visible_floor_limit, maximum_extent, platform_extent,
			platform_thickness, stair_gap, edge_padding, minimum_extent, completed_tint, current_tint,
			current_surface, current_rim, oldest_opacity, preview_dimensions])
		if signature != _preview_signature:
			_preview_signature = signature
			_refresh_preview()


func configure(history: Array[Dictionary]) -> void:
	_completed.clear()
	_candidate = Vector2i.ZERO
	_older_hidden = false
	for index in range(history.size() - 1, -1, -1):
		if _completed.size() >= visible_floor_limit:
			_older_hidden = true
			break
		var record := history[index]
		var dimensions := Vector2i(int(record.get("width", 0)), int(record.get("height", 0)))
		if dimensions.x <= 0 or dimensions.y <= 0:
			_older_hidden = true
			break
		_completed.push_front(dimensions)
	_refresh()


func set_candidate(dimensions: Vector2i) -> void:
	if _candidate == dimensions:
		return
	_candidate = dimensions
	_refresh()


func _refresh_preview() -> void:
	_completed.assign(preview_dimensions)
	_candidate = _completed.pop_back() if not _completed.is_empty() else Vector2i.ZERO
	_older_hidden = _completed.size() >= visible_floor_limit
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_floors):
		return
	for child in _floors.get_children():
		_floors.remove_child(child)
		child.queue_free()
	var dimensions: Array[Vector2i] = _completed.duplicate()
	var has_candidate := _candidate.x > 0 and _candidate.y > 0
	if has_candidate:
		dimensions.append(_candidate)
	var truncated := _older_hidden or dimensions.size() > visible_floor_limit
	while dimensions.size() > visible_floor_limit:
		dimensions.pop_front()
	var available := size.min(maximum_extent)
	if floor_scene == null or dimensions.is_empty() or available.x < minimum_extent.x or available.y < minimum_extent.y:
		return
	var largest := 1.0
	for extent in dimensions:
		largest = maxf(largest, float(extent.x + extent.y) * 0.5)
	var heights: Array[float] = []
	var total_height := stair_gap * (dimensions.size() - 1)
	var widest := 0.0
	for extent in dimensions:
		var ratio := float(extent.x + extent.y) / (2.0 * largest)
		var width := platform_extent.x * ratio
		var height := platform_extent.y * ratio + platform_thickness
		heights.append(height)
		total_height += height
		widest = maxf(widest, width)
	var factor := minf(1.0, minf((available.x - edge_padding * 2.0) / widest,
		(available.y - edge_padding * 2.0) / total_height))
	if factor <= 0.0:
		return
	_floors.scale = Vector2.ONE * factor
	_floors.position = Vector2(edge_padding + widest * factor * 0.5, edge_padding)
	var y := 0.0
	for index in dimensions.size():
		var extent: Vector2i = dimensions[index]
		var floor_node := floor_scene.instantiate() as Node2D
		_floors.add_child(floor_node)
		var platform: Node2D = floor_node.get_node("Platform")
		var stairs: Node2D = floor_node.get_node("Stairs")
		var width_scale := float(extent.x) / largest
		var depth_scale := float(extent.y) / largest
		var x_basis := Vector2((width_scale + depth_scale) * 0.5,
			(width_scale - depth_scale) * platform_extent.y / (2.0 * platform_extent.x))
		var y_basis := Vector2((width_scale - depth_scale) * platform_extent.x / (2.0 * platform_extent.y),
			(width_scale + depth_scale) * 0.5)
		platform.transform = Transform2D(x_basis, y_basis, Vector2.ZERO)
		floor_node.position = Vector2(0, y + (heights[index] - platform_thickness) * 0.5)
		stairs.visible = index < dimensions.size() - 1
		stairs.position.y = (heights[index] - platform_thickness) * 0.5 + platform_thickness
		stairs.scale.y = stair_gap / 18.0
		var is_current := has_candidate and index == dimensions.size() - 1
		platform.modulate = current_tint if is_current else completed_tint
		if is_current:
			(platform.get_node("Surface") as Polygon2D).color = current_surface
			(platform.get_node("Rim") as Line2D).default_color = current_rim
		if truncated and index < 2 and not is_current:
			floor_node.modulate.a = lerpf(oldest_opacity, 1.0, float(index) * 0.5)
		y += heights[index] + stair_gap
