class_name DungeonGenerationGraph
extends RefCounted

var grid_size: Vector2i
var areas: Array[Dictionary] = []
var transitions: Array[Dictionary] = []
var main_route: Array[int] = []
var entrance_id: int = -1
var exit_id: int = -1


func add_area(slot: Vector2i, kind: String, required: bool) -> int:
	var id := areas.size()
	areas.append({"id": id, "slot": slot, "kind": kind, "required": required})
	return id


func add_transition(from_id: int, to_id: int, kind: String) -> void:
	transitions.append({"from": from_id, "to": to_id, "kind": kind})


func to_dict() -> Dictionary:
	return {
		"grid_size": grid_size,
		"areas": areas.duplicate(true),
		"transitions": transitions.duplicate(true),
		"main_route": main_route.duplicate(),
		"entrance_id": entrance_id,
		"exit_id": exit_id
	}


func validation_error() -> String:
	if grid_size.x < 1 or grid_size.y < 1 or main_route.size() < 2 or entrance_id != main_route.front() or exit_id != main_route.back():
		return "invalid_main_route"
	var slots := {}
	var required := {}
	var adjacency: Array[Array] = []
	for id in range(areas.size()):
		var area := areas[id]
		if not area.has_all(["id", "slot", "kind", "required"]) or not area["id"] is int or not area["slot"] is Vector2i or not area["required"] is bool:
			return "invalid_area"
		var slot: Vector2i = area["slot"]
		if area["id"] != id or slots.has(slot) or not Rect2i(Vector2i.ZERO, grid_size).has_point(slot):
			return "invalid_area"
		if area["kind"] not in ["room", "junction", "secret"] or (area["required"] and area["kind"] == "secret"):
			return "invalid_area_kind"
		slots[slot] = id
		if area["required"]:
			required[id] = true
		adjacency.append([])
	var links := {}
	for transition in transitions:
		if not transition.has_all(["from", "to", "kind"]) or not transition["from"] is int or not transition["to"] is int or not transition["kind"] is String:
			return "invalid_transition"
		var a: int = transition["from"]
		var b: int = transition["to"]
		if a < 0 or b < 0 or a >= areas.size() or b >= areas.size() or a == b:
			return "invalid_transition"
		var key := Vector2i(mini(a, b), maxi(a, b))
		var difference: Vector2i = areas[a]["slot"] - areas[b]["slot"]
		if links.has(key) or absi(difference.x) + absi(difference.y) != 1:
			return "invalid_transition"
		var a_secret: bool = areas[a]["kind"] == "secret"
		var b_secret: bool = areas[b]["kind"] == "secret"
		var kind: String = transition["kind"]
		if kind not in ["route", "branch", "bypass", "loop", "secret"] or (a_secret and b_secret) or ((a_secret or b_secret) != (kind == "secret")):
			return "invalid_transition_kind"
		links[key] = kind
		if kind not in ["loop", "bypass"]:
			adjacency[a].append(b)
			adjacency[b].append(a)
	var route_ids := {}
	for i in range(main_route.size()):
		var id := main_route[i]
		if not required.has(id) or route_ids.has(id):
			return "invalid_main_route"
		route_ids[id] = true
		if i > 0:
			var previous := main_route[i - 1]
			if links.get(Vector2i(mini(previous, id), maxi(previous, id))) != "route":
				return "invalid_main_route"
	if route_ids.size() != required.size():
		return "invalid_main_route"
	var reached := {entrance_id: true}
	var queue: Array[int] = [entrance_id]
	var cursor := 0
	while cursor < queue.size():
		var id := queue[cursor]
		cursor += 1
		for neighbor: int in adjacency[id]:
			if not reached.has(neighbor) and areas[neighbor]["kind"] != "secret":
				reached[neighbor] = true
				queue.append(neighbor)
	for id in range(areas.size()):
		if areas[id]["kind"] == "secret":
			if adjacency[id].size() != 1:
				return "invalid_secret_area"
		elif not reached.has(id):
			return "disconnected_area"
	return ""
