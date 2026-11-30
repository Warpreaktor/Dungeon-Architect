class_name DungeonPopulationPreview
extends DungeonCanvas

const RETAINED_COLOR := Color("#e6b966")
const NEW_COLOR := Color("#63e2a5")
const REPLACED_COLOR := Color("#ef7777")

var _retained: Dictionary = {}
var _added: Dictionary = {}
var _replaced: Dictionary = {}


func show_population(source: DungeonMap, draft: Dictionary = {}) -> bool:
	_retained.clear()
	_added.clear()
	_replaced.clear()
	if source == null:
		set_preview_map(null)
		return true
	var replaced_ids := {}
	for id in draft.get("replace_ids", []):
		replaced_ids[id] = true
	var preview := source.copy_for_population(not replaced_ids.is_empty())
	for entity in source.entities:
		if entity["type"] != "monster":
			continue
		var cell := Vector2i(entity["x"], entity["y"])
		var count := DungeonMap.monster_party_ids(entity).size()
		if replaced_ids.has(entity["id"]):
			_replaced[cell] = count
		else:
			_retained[cell] = count
	var entities := preview.entities
	for encounter: Dictionary in draft.get("encounters", []):
		var cell: Vector2i = encounter["cell"]
		var party: Array[String] = encounter["party"]
		entities.append({"id": encounter["id"], "type": "monster", "x": cell.x, "y": cell.y, "properties": DungeonMap.monster_spawn_properties(party, MonsterPopulationOrigin.EDITOR)})
		_added[cell] = party.size()
	preview.entities = entities
	set_preview_map(preview)
	return true


func _draw() -> void:
	super._draw()
	if map_data == null:
		return
	draw_set_transform(Vector2.ZERO)
	for cell: Vector2i in _retained:
		_draw_population_marker(cell, _retained[cell], RETAINED_COLOR, false)
	for cell: Vector2i in _added:
		_draw_population_marker(cell, _added[cell], NEW_COLOR, false)
	for cell: Vector2i in _replaced:
		_draw_population_marker(cell, _replaced[cell], REPLACED_COLOR, true)


func _draw_population_marker(cell: Vector2i, count: int, color: Color, removed: bool) -> void:
	var extent := TILE_SIZE * zoom
	var center := camera_offset + (Vector2(cell) + Vector2.ONE * 0.5) * extent
	if not Rect2(Vector2.ZERO, size).grow(extent).has_point(center):
		return
	var radius := clampf(extent * 0.27, 2.0, 10.0)
	if removed:
		if _added.has(cell):
			center += Vector2(radius, -radius)
		var offset := Vector2.ONE * radius
		draw_line(center - offset, center + offset, Color("#131a22"), 4.0, true)
		draw_line(center + Vector2(-radius, radius), center + Vector2(radius, -radius), Color("#131a22"), 4.0, true)
		draw_line(center - offset, center + offset, color, 2.0, true)
		draw_line(center + Vector2(-radius, radius), center + Vector2(radius, -radius), color, 2.0, true)
		return
	if extent >= 24.0:
		center += Vector2(extent * 0.30, extent * 0.30)
	draw_circle(center, radius + 1.0, Color("#131a22"))
	draw_circle(center, radius, color)
	if count > 1 and radius >= 5.0:
		var font := get_theme_default_font()
		var font_size := maxi(9, int(radius * 1.5))
		var caption := str(count)
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, center + Vector2(-width * 0.5, font.get_ascent(font_size) * 0.5), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#131a22"))
