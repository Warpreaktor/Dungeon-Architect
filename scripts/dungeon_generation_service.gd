class_name DungeonGenerationService
extends RefCounted


static func generate(parameters: DungeonGenerationParameters) -> Dictionary:
	if parameters == null or parameters.to_dict().is_empty():
		return {"ok": false, "error": "invalid_parameters"}
	var draft := DungeonGenerationDraft.new(parameters)
	return {
		"ok": true,
		"draft": draft,
		"seed": parameters.to_dict()["seed"],
		"validation": {"ok": false, "error": "geometry_not_built"}
	}
