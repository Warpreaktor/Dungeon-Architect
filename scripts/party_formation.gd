class_name PartyFormation
extends RefCounted

const SLOT_COUNT: int = HeroPartyRules.MAX_PARTY_SIZE


static func slots(ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	result.resize(SLOT_COUNT)
	result.fill("")
	var seen: Dictionary = {}
	for index in mini(ids.size(), SLOT_COUNT):
		var id := ids[index]
		if not id.is_empty() and not seen.has(id):
			result[index] = id
			seen[id] = true
	return result


static func members(ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for id in ids:
		if not id.is_empty():
			result.append(id)
	return result


static func first_free(ids: Array[String]) -> int:
	for index in mini(ids.size(), SLOT_COUNT):
		if ids[index].is_empty():
			return index
	return -1


static func swap(ids: Array[String], source: int, target: int) -> void:
	if source < 0 or source >= ids.size() or target < 0 or target >= ids.size():
		return
	var id := ids[source]
	ids[source] = ids[target]
	ids[target] = id


static func occupied_slots(ids: Array[String]) -> Array[String]:
	var result := slots(ids)
	while not result.is_empty() and result.back().is_empty():
		result.pop_back()
	return result
