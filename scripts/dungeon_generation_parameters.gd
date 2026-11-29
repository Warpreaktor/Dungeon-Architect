class_name DungeonGenerationParameters
extends RefCounted

var _metadata: Dictionary


static func prepare(size: Vector2i = Vector2i.ZERO, profile_id: String = DungeonGenerationCatalog.DEFAULT_PROFILE_ID, seed_value: Variant = null) -> Dictionary:
	var profile := DungeonGenerationCatalog.definition(profile_id)
	if profile == null:
		return {"ok": false, "error": "invalid_profile"}
	var resolved_size := profile.default_size if size == Vector2i.ZERO else size
	if not profile.accepts_size(resolved_size):
		return {"ok": false, "error": "invalid_size"}
	var rng := RandomNumberGenerator.new()
	if seed_value == null:
		rng.randomize()
	else:
		if not seed_value is int and not seed_value is String:
			return {"ok": false, "error": "invalid_seed"}
		if seed_value is String and (not seed_value.is_valid_int() or str(int(seed_value)) != seed_value):
			return {"ok": false, "error": "invalid_seed"}
		rng.seed = int(seed_value)
	var parameters := DungeonGenerationParameters.new()
	parameters._metadata = {
		"profile_id": profile_id,
		"strategy_id": profile.strategy_id,
		"algorithm_version": profile.algorithm_version,
		"width": resolved_size.x,
		"height": resolved_size.y,
		"seed": str(rng.seed),
		"settings": profile.settings_for(resolved_size)
	}
	return {"ok": true, "parameters": parameters}


func to_dict() -> Dictionary:
	return _metadata.duplicate(true)


func create_rng(attempt_index: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_metadata["seed"])
	if attempt_index > 0:
		var attempt_seed: int
		for index in range(attempt_index):
			attempt_seed = (int(rng.randi()) << 32) | int(rng.randi())
		rng.seed = attempt_seed
	return rng
