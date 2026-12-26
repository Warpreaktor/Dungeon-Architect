class_name DungeonGenerationService
extends RefCounted


class Cancellation extends GenerationCancellation:
	pass


static func _cancelled(cancellation: Cancellation) -> bool:
	return GenerationCancellation.requested(cancellation)


static func _cancelled_result(metadata: Dictionary, attempts: int) -> Dictionary:
	return {"ok": false, "error": "cancelled", "seed": metadata["seed"], "attempts": attempts}


static func choose_materials(parameters: DungeonGenerationParameters) -> Dictionary:
	if parameters == null:
		return {}
	var metadata := parameters.to_dict()
	if metadata.is_empty():
		return {}
	var themes := AdventureThemeCatalog.available_themes(metadata.profile_id)
	var theme_rng := RandomNumberGenerator.new()
	theme_rng.seed = AdventureOfferParameters._domain_seed(metadata.seed, "editor_theme")
	var material_rng := RandomNumberGenerator.new()
	material_rng.seed = AdventureOfferParameters._domain_seed(metadata.seed, "editor_materials")
	return AdventureThemeCatalog.choose_materials(themes, theme_rng, material_rng)


static func generate(parameters: DungeonGenerationParameters, cancellation: Cancellation = null, materials: Dictionary = {}) -> Dictionary:
	if parameters == null or parameters.to_dict().is_empty():
		return DungeonGenerationValidator.failure("invalid_parameters")
	var metadata := parameters.to_dict()
	var limit: int = metadata["settings"]["max_attempts"]
	var failures: Array[Dictionary] = []
	for attempt in range(limit):
		if _cancelled(cancellation):
			return _cancelled_result(metadata, attempt)
		var graph_result := DungeonGenerationGraphBuilder.build(parameters, attempt)
		if _cancelled(cancellation):
			return _cancelled_result(metadata, attempt + 1)
		var validation: Dictionary
		if not graph_result["ok"]:
			validation = DungeonGenerationValidator.failure(graph_result["error"])
			validation["stage"] = "graph"
		else:
			var draft := DungeonGenerationDraft.new(parameters, attempt)
			draft.graph = graph_result["graph"]
			validation = DungeonGenerationGeometryBuilder.build(draft)
			if _cancelled(cancellation):
				return _cancelled_result(metadata, attempt + 1)
			if validation["ok"]:
				validation = DungeonGenerationValidator.validate(draft)
				validation["stage"] = "validation"
			else:
				validation = DungeonGenerationValidator.failure(validation["error"])
				validation["stage"] = "geometry"
			if _cancelled(cancellation):
				return _cancelled_result(metadata, attempt + 1)
			if validation["ok"]:
				if not materials.is_empty() and not AdventureThemeZones.apply(draft, materials, [], cancellation):
					if _cancelled(cancellation):
						return _cancelled_result(metadata, attempt + 1)
					return DungeonGenerationValidator.failure("invalid_parameters")
				return {
					"ok": true, "draft": draft, "seed": metadata["seed"],
					"attempts": attempt + 1, "failures": failures, "validation": validation
				}
		failures.append(validation)
	var last: Dictionary = failures.back()
	return {
		"ok": false, "error": last["error"], "seed": metadata["seed"],
		"message": "Не удалось создать лабиринт за %d попыток. %s" % [limit, last["message"]],
		"attempts": limit, "failures": failures, "validation": last
	}
