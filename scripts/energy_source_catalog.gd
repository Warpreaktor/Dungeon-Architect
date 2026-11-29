class_name EnergySourceCatalog
extends RefCounted

const ENTITY_TYPE := "energy_fountain"
const DEFAULT_PROFILE_ID := "fountain"
const DIRECTORY := "res://data/energy_sources"
const MAX_VALUE := 999999
const RECIPIENTS := {"hero": "Один герой", "party": "Весь живой отряд"}
const MAP_COLOR := Color("#45cde8")


static func list_ids() -> Array[String]:
	return ResourceCatalog.list_ids(DIRECTORY)


static func definition(profile_id: String) -> EnergySourceDefinition:
	return ResourceCatalog.load_by_id(DIRECTORY, profile_id) as EnergySourceDefinition


static func settings(properties: Dictionary) -> Dictionary:
	var profile_id: Variant = properties.get("profile_id", DEFAULT_PROFILE_ID)
	if not profile_id is String:
		return {}
	var profile := definition(profile_id)
	if profile == null:
		return {}
	var amount: Variant = properties.get("energy_amount", profile.energy_amount)
	var uses: Variant = properties.get("uses", profile.uses)
	var recipient: Variant = properties.get("recipient", profile.recipient)
	var depleted: Variant = properties.get("initially_depleted", profile.initially_depleted)
	if not _valid_count(amount) or not _valid_count(uses) or not recipient is String or not RECIPIENTS.has(recipient) or not depleted is bool:
		return {}
	return {"profile_id": profile_id, "energy_amount": int(amount), "uses": int(uses), "recipient": recipient, "initially_depleted": depleted}


static func overrides(properties: Dictionary) -> Dictionary:
	var values := settings(properties)
	if values.is_empty():
		return {}
	var defaults := settings({"profile_id": values["profile_id"]})
	for field in defaults:
		if field != "profile_id" and values[field] == defaults[field]:
			values.erase(field)
	return values


static func _valid_count(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 1 and value <= MAX_VALUE and floorf(float(value)) == float(value)
