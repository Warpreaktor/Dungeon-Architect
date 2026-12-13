class_name PartyFormation
extends RefCounted

const SLOT_COUNT: int = HeroPartyRules.MAX_PARTY_SIZE


static func positions(ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	result.resize(SLOT_COUNT)
	result.fill("")
	for index in mini(ids.size(), SLOT_COUNT):
		result[index] = ids[index]
	return result


static func slots(ids: Array[String]) -> Array[String]:
	var result := positions([])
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


static func member_slots(members: Array[HeroState]) -> Array[HeroState]:
	var result: Array[HeroState] = []
	result.resize(SLOT_COUNT)
	for member in members:
		if member == null:
			continue
		var slot: int = member.formation_slot
		if slot < 0 or slot >= SLOT_COUNT or result[slot] != null:
			slot = result.find(null)
		if slot >= 0:
			member.formation_slot = slot
			result[slot] = member
	return result


static func swap_members(members: Array[HeroState], source: int, target: int) -> bool:
	if source < 0 or source >= SLOT_COUNT or target < 0 or target >= SLOT_COUNT or source == target:
		return false
	var current := member_slots(members)
	var moving: HeroState = current[source]
	if moving == null:
		return false
	var other: HeroState = current[target]
	moving.formation_slot = target
	if other != null:
		other.formation_slot = source
	return true
