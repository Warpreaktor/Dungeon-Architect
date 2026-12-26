class_name DungeonTrapConfiguration
extends RefCounted

const METADATA_KEY := "random_traps"

var enabled := false
var parameters: DungeonTrapParameters


static func from_metadata(metadata: Dictionary) -> DungeonTrapConfiguration:
	var configuration := DungeonTrapConfiguration.new()
	var raw: Variant = metadata.get(METADATA_KEY)
	if raw is Dictionary and raw.get("enabled") is bool and (raw.size() == 2 or (raw.size() == 3 and raw.has("catalog_ids"))):
		var data: Variant = raw.get("parameters")
		if raw.has("catalog_ids") and data is Dictionary and data.get("settings") is Dictionary and data.settings.get("trap_weights") is Dictionary:
			var ids: Variant = raw.catalog_ids
			if not ids is Array or not ids.all(func(id: Variant) -> bool: return id is String and ResourceCatalog.is_valid_id(id)):
				configuration.parameters = DungeonTrapParameters.prepare().get("parameters")
				return configuration
			data = data.duplicate(true)
			var defaults := DungeonTrapCatalog.default_trap_weights()
			for id in defaults:
				if id not in ids and not data.settings.trap_weights.has(id):
					data.settings.trap_weights[id] = defaults[id]
		var restored := DungeonTrapParameters.restore(data)
		if restored.ok:
			configuration.enabled = raw.enabled
			configuration.parameters = restored.parameters
			return configuration
	configuration.parameters = DungeonTrapParameters.prepare().get("parameters")
	return configuration


static func encode(active: bool, traps: DungeonTrapParameters, inherit_catalog: bool = false) -> Dictionary:
	if traps == null:
		return {}
	var restored := DungeonTrapParameters.restore(traps.to_dict())
	if not restored.ok:
		return {}
	var result := {"enabled": active, "parameters": restored.parameters.to_dict()}
	if inherit_catalog:
		result["catalog_ids"] = Array(DungeonTrapCatalog.eligible_trap_ids())
	return result
