class_name DungeonTrapPreview
extends DungeonCanvas

const RETAINED_COLOR := DungeonPopulationPreview.RETAINED_COLOR
const NEW_COLOR := DungeonPopulationPreview.NEW_COLOR
const REPLACED_COLOR := DungeonPopulationPreview.REPLACED_COLOR

var _retained: Dictionary = {}
var _added: Dictionary = {}
var _replaced: Dictionary = {}


func show_traps(source: DungeonMap, draft: Dictionary = {}) -> bool:
	if source == null:
		_retained.clear()
		_added.clear()
		_replaced.clear()
		set_preview_map(null)
		return true
	var retained := {}
	var added := {}
	var replaced := {}
	var preview := source.copy_for_population()
	var floor_ids: Array = draft.get("replace_floor_ids", [])
	var door_ids: Array = draft.get("replace_door_ids", [])
	for entity in source.entities:
		var definition := TrapCatalog.from_entity(entity) if TrapCatalog.is_floor_entity(entity) else TrapCatalog.from_door(entity)
		if definition == null:
			continue
		var cell := Vector2i(entity.x, entity.y)
		var record := {"cell": cell, "trap_id": definition.trap_id, "door_id": entity.id if entity.type == "door" else ""}
		if entity.id in floor_ids or entity.id in door_ids:
			replaced[entity.id] = record
		else:
			retained[entity.id] = record
	if not floor_ids.is_empty() or not door_ids.is_empty():
		var removed := preview.remove_editor_traps()
		if removed.floor_ids != floor_ids or removed.door_ids != door_ids:
			return false
	for placement: Dictionary in draft.get("floor_traps", []):
		if not preview.place_generated_floor_trap(placement.trap_id, placement.cell, placement.id):
			return false
		added[placement.id] = placement.duplicate(true)
	for placement: Dictionary in draft.get("door_traps", []):
		if not preview.attach_door_trap(placement.door_id, placement.trap_id, DungeonTrapOrigin.EDITOR):
			return false
		added[placement.door_id] = placement.duplicate(true)
	_retained = retained
	_added = added
	_replaced = replaced
	set_preview_map(preview)
	return true


func _draw() -> void:
	super._draw()
	if map_data == null:
		return
	draw_set_transform(Vector2.ZERO)
	for record: Dictionary in _retained.values():
		_draw_marker(record, RETAINED_COLOR, false)
	for record: Dictionary in _added.values():
		_draw_marker(record, NEW_COLOR, false)
	for record: Dictionary in _replaced.values():
		_draw_marker(record, REPLACED_COLOR, true)


func _draw_marker(record: Dictionary, color: Color, removed: bool) -> void:
	var extent := TILE_SIZE * zoom
	var center := camera_offset + (Vector2(record.cell) + Vector2.ONE * 0.5) * extent
	if not Rect2(Vector2.ZERO, size).grow(extent).has_point(center):
		return
	var radius := clampf(extent * 0.18, 2.0, 9.0)
	var door: bool = not record.door_id.is_empty()
	if extent >= 14.0:
		center += Vector2(-extent * 0.26 if door else extent * 0.26, -extent * 0.26 if removed else extent * 0.26)
	elif removed:
		center += Vector2(radius, -radius)
	if removed:
		if extent >= 24.0:
			var icon := TrapCatalog.get_trap(record.trap_id).icon
			if icon != null:
				var rect := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
				draw_texture_rect(icon, rect, false, Color(1.0, 1.0, 1.0, 0.7))
		for direction: Vector2 in [Vector2.ONE * radius, Vector2(-radius, radius)]:
			draw_line(center - direction, center + direction, Color("#131a22"), 4.0, true)
			draw_line(center - direction, center + direction, color, 2.0, true)
		return
	if not door:
		draw_circle(center, radius + 1.0, Color("#131a22"))
		draw_circle(center, radius, color)
	else:
		var marker := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		draw_rect(marker.grow(1.0), Color("#131a22"))
		draw_rect(marker, color)
