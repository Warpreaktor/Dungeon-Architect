class_name ExpeditionState
extends RefCounted

const HIRE := "hire"
const OFFERS := "offers"
const SELECTION := "selection"
const PREPARATION := "preparation"
const EXPLORATION := "exploration"
const CREDIT := "credit"
const RESULT := "result"

var expedition_id: String
var stage: String = HIRE
var random := RandomNumberGenerator.new()
var selected_difficulty_id: String = ""
var _selected_map: Dictionary = {}
var history: Array[Dictionary] = []
var completed_count: int:
	get:
		return history.size()
var next_raid_number: int:
	get:
		return completed_count + 1
var selected_map_id: String:
	get:
		return str(_selected_map.get("id", ""))


static func create(seed_value: Variant = null) -> ExpeditionState:
	if seed_value != null and not seed_value is int:
		return null
	var result := ExpeditionState.new()
	result.expedition_id = PlaythroughIdentity.create("expedition_")
	if seed_value == null:
		result.random.randomize()
	else:
		result.random.seed = seed_value
	return result


static func valid_stage(value: Variant) -> bool:
	return value is String and value in [HIRE, OFFERS, SELECTION, PREPARATION, EXPLORATION, CREDIT, RESULT]


func set_selection(map_ref: DungeonMap, difficulty_id: String) -> bool:
	if map_ref == null or difficulty_id.is_empty() or map_ref.map_id.is_empty():
		return false
	var data := map_ref.to_dict().duplicate(true)
	if _decode_map(data) == null:
		return false
	_selected_map = data
	selected_difficulty_id = difficulty_id
	return true


func selected_map() -> DungeonMap:
	return _decode_map(_selected_map) if not _selected_map.is_empty() else null


func clear_selection() -> void:
	_selected_map.clear()
	selected_difficulty_id = ""


func to_snapshot() -> Dictionary:
	return {
		"expedition_id": expedition_id,
		"stage": stage,
		"seed": str(random.seed),
		"random_state": str(random.state),
		"completed_count": completed_count,
		"next_raid_number": next_raid_number,
		"selected_map": _selected_map.duplicate(true),
		"selected_difficulty_id": selected_difficulty_id,
		"history": history.duplicate(true)
	}


static func from_snapshot(raw: Variant) -> ExpeditionState:
	if not raw is Dictionary or not PlaythroughIdentity.is_valid(raw.get("expedition_id"), "expedition_") or not valid_stage(raw.get("stage")):
		return null
	if not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or not ProgressSnapshotCodec.valid_random_integer(raw.get("random_state")):
		return null
	if not raw.get("history") is Array or not raw.get("selected_map") is Dictionary or not raw.get("selected_difficulty_id") is String:
		return null
	if not ProgressSnapshotCodec._is_integer(raw.get("completed_count")) or not ProgressSnapshotCodec._is_integer(raw.get("next_raid_number")):
		return null
	if raw.completed_count != raw.history.size() or raw.next_raid_number != raw.history.size() + 1:
		return null
	var result := ExpeditionState.new()
	result.expedition_id = raw.expedition_id
	result.stage = raw.stage
	result.random.seed = int(raw.seed)
	result.random.state = int(raw.random_state)
	var seen_maps := {}
	for record in raw.history:
		if not record is Dictionary or not ProgressSnapshotCodec._is_integer(record.get("raid_number")) or record.raid_number != result.history.size() + 1:
			return null
		if not record.get("map_id") is String or record.map_id.is_empty() or seen_maps.has(record.map_id) or not record.get("difficulty_id") is String or record.difficulty_id.is_empty():
			return null
		if not record.get("statistics") is Dictionary or not _json_value(record.statistics):
			return null
		seen_maps[record.map_id] = true
		result.history.append({"raid_number": int(record.raid_number), "map_id": record.map_id, "difficulty_id": record.difficulty_id, "statistics": record.statistics.duplicate(true)})
	if raw.selected_map.is_empty():
		if not raw.selected_difficulty_id.is_empty() or result.stage in [PREPARATION, EXPLORATION, CREDIT]:
			return null
	else:
		var selected := _decode_map(raw.selected_map)
		if selected == null or raw.selected_difficulty_id.is_empty():
			return null
		result._selected_map = raw.selected_map.duplicate(true)
		result.selected_difficulty_id = raw.selected_difficulty_id
	return result


static func _decode_map(data: Dictionary) -> DungeonMap:
	if not data.get("id") is String or data.id.is_empty():
		return null
	var map_ref := DungeonMap.from_dict(data.duplicate(true))
	if map_ref == null or map_ref.map_id != data.id or not DungeonMap.valid_arrival_cell(map_ref, map_ref.find_entity_position("player_spawn")):
		return null
	return map_ref


static func _json_value(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for entry in value:
				if not _json_value(entry):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if not key is String or not _json_value(value[key]):
					return false
			return true
	return false
