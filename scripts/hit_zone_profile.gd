class_name HitZoneProfile
extends Resource

@export var zones: Array[HitZoneDefinition] = []


func validation_error() -> String:
	var ids: Dictionary = {}
	var total: int = 0
	for zone in zones:
		if zone == null or zone.zone_id.is_empty() or zone.zone_id.strip_edges() != zone.zone_id:
			return "Missing hit zone ID"
		if ids.has(zone.zone_id):
			return "Duplicate hit zone ID: %s" % zone.zone_id
		if not EquipmentSlotIds.ARMOR_WEAR_SLOT_IDS.has(zone.equipment_slot_id):
			return "Invalid hit zone equipment slot: %s" % zone.equipment_slot_id
		if zone.weight < 0 or zone.weight > 1000000:
			return "Invalid hit zone weight: %s" % zone.zone_id
		ids[zone.zone_id] = true
		total += zone.weight
		if total > 2147483647:
			return "Hit zone weight total exceeds RNG range"
	if total <= 0:
		return "No weighted hit zones"
	return ""


func zone_for_id(zone_id: String) -> HitZoneDefinition:
	for zone in zones:
		if zone != null and zone.zone_id == zone_id:
			return zone
	return null


func choose_zone(rng: RandomNumberGenerator) -> HitZoneDefinition:
	if rng == null or not validation_error().is_empty():
		return null
	var total: int = 0
	for zone in zones:
		total += zone.weight
	var roll: int = rng.randi_range(0, total - 1)
	for zone in zones:
		if roll < zone.weight:
			return zone
		roll -= zone.weight
	return null
