class_name DungeonGenerationDraft
extends RefCounted

var map_data: DungeonMap
var parameters: DungeonGenerationParameters
var graph: DungeonGenerationGraph
var area_centers: Array[Vector2i] = []
var area_rooms: Array[Rect2i] = []
var corridor_paths: Array[PackedVector2Array] = []
var secret_gates: Dictionary = {}


func _init(prepared: DungeonGenerationParameters) -> void:
	parameters = prepared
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
