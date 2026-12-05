class_name DungeonTrapConfiguration
extends RefCounted

const METADATA_KEY := "random_traps"

var enabled := false
var parameters: DungeonTrapParameters


static func from_metadata(metadata: Dictionary) -> DungeonTrapConfiguration:
	var configuration := DungeonTrapConfiguration.new()
	var raw: Variant = metadata.get(METADATA_KEY)
	if raw is Dictionary and raw.size() == 2 and raw.get("enabled") is bool:
		var restored := DungeonTrapParameters.restore(raw.get("parameters"))
		if restored.ok:
			configuration.enabled = raw.enabled
			configuration.parameters = restored.parameters
			return configuration
	configuration.parameters = DungeonTrapParameters.prepare().get("parameters")
	return configuration


static func encode(active: bool, traps: DungeonTrapParameters) -> Dictionary:
	if traps == null:
		return {}
	var restored := DungeonTrapParameters.restore(traps.to_dict())
	if not restored.ok:
		return {}
	return {"enabled": active, "parameters": restored.parameters.to_dict()}
