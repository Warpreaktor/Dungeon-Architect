class_name DungeonRewardPreview
extends DungeonCanvas

signal reward_selected(placement: Dictionary)

const RETAINED_COLOR := DungeonPopulationPreview.RETAINED_COLOR
const NEW_COLOR := DungeonPopulationPreview.NEW_COLOR
const REPLACED_COLOR := DungeonPopulationPreview.REPLACED_COLOR

var _retained: Dictionary = {}
var _added: Dictionary = {}
var _replaced: Dictionary = {}
var _tap_start := Vector2.ZERO
var _tap_pointer := -2
var _tap_valid := false


func show_rewards(source: DungeonMap, draft: Dictionary = {}) -> bool:
	_tap_valid = false
	_retained.clear()
	_added.clear()
	_replaced.clear()
	if source == null:
		set_preview_map(null)
		return true
	var replaced_ids: Array = draft.get("replace_ids", [])
	var preview := source.copy_for_population()
	if preview.sliding_plates_is_shifted():
		preview.switch_sliding_plates({})
	var entities: Array[Dictionary] = []
	for entity in preview.entities:
		var definition := DungeonRewardSourceCatalog.for_entity(entity)
		var cell := Vector2i(entity.x, entity.y)
		if entity.id in replaced_ids:
			_replaced[cell] = entity
			continue
		entities.append(entity)
		if definition != null and definition.placement_weight > 0.0:
			_retained[cell] = entity
	for placement: Dictionary in draft.get("placements", []):
		var cell: Vector2i = placement.cell
		var properties: Dictionary = placement.options.duplicate(true)
		var contents: Array[String] = []
		var quantities := {}
		for reward: Dictionary in placement.rewards:
			if reward.item_id not in contents:
				contents.append(reward.item_id)
			quantities[reward.item_id] = int(quantities.get(reward.item_id, 0)) + int(reward.quantity)
		properties.merge({"contents": contents, "item_quantities": quantities, "loot_mode": "fixed", "hidden": placement.hidden}, true)
		entities.append({"id": placement.id, "type": placement.entity_type, "x": cell.x, "y": cell.y, "properties": properties})
		_added[cell] = placement.duplicate(true)
	preview.entities = entities
	set_preview_map(preview)
	return true


func _draw() -> void:
	super._draw()
	if map_data == null:
		return
	draw_set_transform(Vector2.ZERO)
	for cell: Vector2i in _retained:
		_draw_marker(cell, RETAINED_COLOR, false)
	for cell: Vector2i in _added:
		_draw_marker(cell, NEW_COLOR, false)
	for cell: Vector2i in _replaced:
		_draw_marker(cell, REPLACED_COLOR, true)


func _draw_marker(cell: Vector2i, color: Color, removed: bool) -> void:
	var extent := TILE_SIZE * zoom
	var center := camera_offset + (Vector2(cell) + Vector2.ONE * 0.5) * extent
	if not Rect2(Vector2.ZERO, size).grow(extent).has_point(center):
		return
	var radius := clampf(extent * 0.24, 2.0, 9.0)
	if removed:
		if _added.has(cell):
			center += Vector2(radius, -radius)
		var offset := Vector2.ONE * radius
		for direction: Vector2 in [offset, Vector2(-radius, radius)]:
			draw_line(center - direction, center + direction, Color("#131a22"), 4.0, true)
			draw_line(center - direction, center + direction, color, 2.0, true)
		return
	if extent >= 24.0:
		center += Vector2(extent * 0.30, extent * 0.30)
	var marker := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	draw_rect(marker.grow(1.0), Color("#131a22"))
	draw_rect(marker, color)


func _gui_input(event: InputEvent) -> void:
	var selected_cell := Vector2i(-1, -1)
	if event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and _touch_positions.is_empty():
			if event.pressed:
				_tap_start = event.position
				_tap_pointer = -1
				_tap_valid = not event.canceled
			elif _tap_pointer == -1:
				selected_cell = _tap_cell(event.position, event.canceled)
				_tap_valid = false
		elif event is InputEventScreenTouch:
			if event.pressed:
				_tap_start = event.position
				_tap_pointer = event.index
				_tap_valid = not event.canceled and _touch_positions.is_empty()
			elif event.index == _tap_pointer:
				selected_cell = _tap_cell(event.position, event.canceled)
				_tap_valid = false
		elif event is InputEventMouseMotion or event is InputEventScreenDrag:
			if event.position.distance_to(_tap_start) >= TAP_MOVE_LIMIT:
				_tap_valid = false
	super._gui_input(event)
	if _added.has(selected_cell):
		reward_selected.emit(_added[selected_cell].duplicate(true))


func _tap_cell(point: Vector2, canceled: bool) -> Vector2i:
	if not _tap_valid or canceled or point.distance_to(_tap_start) >= TAP_MOVE_LIMIT:
		return Vector2i(-1, -1)
	return Vector2i(((point - camera_offset) / (TILE_SIZE * zoom)).floor())


static func describe_reward(placement: Dictionary) -> String:
	var definition := DungeonRewardSourceCatalog.definition(placement.source_id)
	var lines: PackedStringArray = [definition.display_name, "Ценность: %.2f" % placement.value, ""]
	for reward: Dictionary in placement.rewards:
		var item := ItemCatalog.get_item(reward.item_id)
		var instances: Array = reward.get("instances", [])
		if instances.is_empty():
			lines.append("%s ×%d" % [item.display_name, reward.quantity])
			lines.append(item.get_description())
		else:
			for data in instances:
				var instance := ItemInstance.from_dict(data)
				if instance != null:
					lines.append(instance.display_name())
					lines.append(item.get_description(instance))
		lines.append("")
	return "\n".join(lines)
