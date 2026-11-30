class_name DungeonGenerationDraft
extends RefCounted

var map_data: DungeonMap
var parameters: DungeonGenerationParameters
var graph: DungeonGenerationGraph
var attempt_index: int
var area_centers: Array[Vector2i] = []
var area_rooms: Array[Rect2i] = []
var corridor_paths: Array[PackedVector2Array] = []
var secret_gates: Dictionary = {}
var density_cells: Array[Vector2i] = []
var density_rooms: Dictionary = {}


func _init(prepared: DungeonGenerationParameters, attempt: int = 0) -> void:
	parameters = prepared
	attempt_index = attempt
	var settings := prepared.to_dict()
	map_data = DungeonMap.new()
	map_data.display_name = ""
	map_data.width = int(settings["width"])
	map_data.height = int(settings["height"])
	map_data.metadata["theme"] = settings["settings"]["theme"]
	for y in range(map_data.height):
		var row: Array = []
		row.resize(map_data.width)
		row.fill("wall")
		map_data.terrain.append(row)


func create_rng() -> RandomNumberGenerator:
	return parameters.create_rng(attempt_index)
