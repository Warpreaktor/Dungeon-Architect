class_name DungeonHeroForecastStage
extends RefCounted

var stage_id: String
var cell: Vector2i
var depth: float
var travel_steps: int
var encounter_ids: Array[String] = []
var rewards_before: Array[Dictionary] = []
var rewards_after: Array[Dictionary] = []


func _init(id: String = "", position: Vector2i = Vector2i.ZERO, relative_depth: float = 0.0) -> void:
	stage_id = id
	cell = position
	depth = relative_depth
