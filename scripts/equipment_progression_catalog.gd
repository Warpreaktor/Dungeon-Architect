class_name EquipmentProgressionCatalog
extends RefCounted

const DIRECTORY := "res://data/equipment_progression"


static func list_ids() -> Array[String]:
	return ResourceCatalog.list_ids(DIRECTORY)


static func get_profile(profile_id: String) -> EquipmentProgressionProfile:
	var profile := ResourceCatalog.load_by_id(DIRECTORY, profile_id) as EquipmentProgressionProfile
	if profile == null or profile.profile_id != profile_id or not profile.validation_error().is_empty():
		return null
	return profile


static func validation_error() -> String:
	var slots := {}
	for id in list_ids():
		var profile := ResourceCatalog.load_by_id(DIRECTORY, id) as EquipmentProgressionProfile
		if profile == null or profile.profile_id != id:
			return "Invalid equipment progression profile: %s" % id
		var error := profile.validation_error()
		if not error.is_empty():
			return error
		slots[profile.equipment_slot] = true
	for slot in ItemDefinition.EquipmentSlot.values():
		if slot != ItemDefinition.EquipmentSlot.NONE and not slots.has(slot):
			return "Missing equipment progression profile for slot: %d" % slot
	return ""
