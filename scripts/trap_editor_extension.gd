class_name TrapEditorExtension
extends Resource


func palette_group() -> Dictionary:
	return {}


func apply_tool(_map: DungeonMap, _tool: String, _cell: Vector2i, _scope: Callable) -> Dictionary:
	return {"changed": false}


func marks(_map: DungeonMap) -> Array[Dictionary]:
	return []


func placement_scope_error(_map: DungeonMap, _scope: Dictionary) -> String:
	return ""


func erase_mark(_map: DungeonMap, _cell: Vector2i) -> bool:
	return false


func reservation_error(_map: DungeonMap, _cell: Vector2i) -> String:
	return ""


func candidate_error(_map: DungeonMap, _scope: Dictionary, _official: bool) -> String:
	return ""


func scope_issues(_map: DungeonMap, _scope: Dictionary) -> Array[Dictionary]:
	return []


func launch_error(_map: DungeonMap, _scope: Dictionary) -> String:
	return ""
