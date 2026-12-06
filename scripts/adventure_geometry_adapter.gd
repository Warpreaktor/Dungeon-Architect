class_name AdventureGeometryAdapter
extends RefCounted


static func prepare(request: Dictionary, expedition_id: String, raid_number: int, revision: int) -> Dictionary:
	if not PlaythroughIdentity.is_valid(expedition_id, "expedition_") or raid_number < 1 or revision < 0:
		return {}
	var variants := AdventureOfferParameters.restore(request, request.get("variants"))
	if variants.is_empty():
		return {}
	var inputs: Array[Dictionary] = []
	var names := AdventureOfferParameters.names_for_request(request)
	for index in range(variants.size()):
		var variant := AdventureOfferParameters.resolve_materials(variants[index])
		if variant.is_empty():
			return {}
		var restored := DungeonGenerationParameters.restore(variant.generation)
		if not restored.ok:
			return {}
		inputs.append({"parameters": restored.parameters, "name": variant.get("name", names[index]),
			"floor_style_id": TerrainStyleCatalog.resolve_id("floor", variant.floor_style_id),
			"wall_style_id": TerrainStyleCatalog.resolve_id("wall", variant.wall_style_id)})
	return {"expedition_id": expedition_id, "raid_number": raid_number, "revision": revision,
		"request": request.duplicate(true), "inputs": inputs}


static func generate(job: Dictionary, cancellation: DungeonGenerationService.Cancellation = null) -> Dictionary:
	if job.is_empty() or not job.get("request") is Dictionary or not AdventureOfferParameters.valid_request(job.request) or not job.get("inputs") is Array or job.inputs.size() != int(job.request.count):
		return {"ok": false, "error": "invalid_parameters", "message": "Недопустимые параметры генерации."}
	var result := {"ok": false, "expedition_id": job.expedition_id, "raid_number": job.raid_number,
		"revision": job.revision, "request": job.request, "attempts": 0}
	var maps: Array[DungeonMap] = []
	for index in range(job.inputs.size()):
		if GenerationCancellation.requested(cancellation):
			result["error"] = "cancelled"
			return result
		var input: Dictionary = job.inputs[index]
		var generated := DungeonGenerationService.generate(input.parameters, cancellation)
		result.attempts += int(generated.get("attempts", 0))
		if not generated.ok:
			result["error"] = generated.error
			result["message"] = generated.get("message", "Не удалось создать лабиринт.")
			result["offer_index"] = index
			return result
		var draft: DungeonGenerationDraft = generated.draft
		var dungeon := draft.map_data
		dungeon.map_id = AdventureOfferPassport.offer_id(job.expedition_id, job.raid_number, index)
		dungeon.display_name = input.name
		dungeon.metadata[DungeonGenerationParameters.METADATA_KEY] = draft.parameters.to_dict()
		var styles: Array = []
		for y in range(dungeon.height):
			if GenerationCancellation.requested(cancellation):
				result["error"] = "cancelled"
				return result
			for x in range(dungeon.width):
				var kind := dungeon.get_terrain(x, y)
				var style: String = input[kind + "_style_id"]
				if style != TerrainStyleCatalog.default_id(kind):
					styles.append({"x": x, "y": y, "kind": kind, "style": style})
		if not dungeon.restore_terrain_styles(styles):
			result["error"] = "invalid_terrain_styles"
			result["message"] = "Не удалось применить оформление лабиринта."
			return result
		AdventureOfferPassport.seal(dungeon, input.floor_style_id, input.wall_style_id, input.theme_id)
		maps.append(dungeon)
	if GenerationCancellation.requested(cancellation):
		result["error"] = "cancelled"
		return result
	result["ok"] = true
	result["maps"] = maps
	return result
