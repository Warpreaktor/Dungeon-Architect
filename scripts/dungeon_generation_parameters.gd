class_name DungeonGenerationParameters
extends RefCounted

const METADATA_KEY := "generation"
const DENSITY_VERSION := 1

var _metadata: Dictionary


static func prepare(size: Vector2i = Vector2i.ZERO, profile_id: String = DungeonGenerationCatalog.DEFAULT_PROFILE_ID, seed_value: Variant = null, dense: bool = false) -> Dictionary:
	return _prepare(size, profile_id, seed_value, dense, false)


static func prepare_adventure(size: Vector2i, profile_id: String, seed_value: int) -> Dictionary:
	return _prepare(size, profile_id, seed_value, false, true)


static func _prepare(size: Vector2i, profile_id: String, seed_value: Variant, dense: bool, allow_compact: bool) -> Dictionary:
	var profile := DungeonGenerationCatalog.definition(profile_id)
	if profile == null:
		return {"ok": false, "error": "invalid_profile"}
	var resolved_size := profile.default_size if size == Vector2i.ZERO else size
	var compact := not profile.accepts_size(resolved_size)
	if compact and (not allow_compact or not profile.accepts_adventure_size(resolved_size)):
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
		"settings": profile.settings_for(resolved_size, compact)
	}
	if dense:
		parameters._metadata["density"] = {"version": DENSITY_VERSION, "floor_target": profile.dense_floor_target, "run_length": profile.dense_run_length}
	return {"ok": true, "parameters": parameters}


static func restore(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {"ok": false, "error": "invalid_generation_metadata"}
	var profile_id: Variant = value.get("profile_id")
	var strategy_id: Variant = value.get("strategy_id")
	var version: Variant = value.get("algorithm_version")
	if not profile_id is String or not strategy_id is String or not _is_integer(version):
		return {"ok": false, "error": "invalid_generation_metadata"}
	var profile := DungeonGenerationCatalog.definition(profile_id)
	if profile == null or profile.strategy_id != strategy_id or profile.algorithm_version != version:
		return {"ok": false, "error": "unsupported_generation_version"}
	var width: Variant = value.get("width")
	var height: Variant = value.get("height")
	if not _is_integer(width) or not _is_integer(height) or width < 3 or height < 3 or width > DungeonMap.MAX_SIZE or height > DungeonMap.MAX_SIZE:
		return {"ok": false, "error": "invalid_size"}
	var seed_value: Variant = value.get("seed")
	if not seed_value is String or not seed_value.is_valid_int() or str(int(seed_value)) != seed_value:
		return {"ok": false, "error": "invalid_seed"}
	var size := Vector2i(int(width), int(height))
	var settings: Variant = value.get("settings")
	var expected := profile.settings_for(size)
	if not settings is Dictionary or settings.size() != expected.size():
		return {"ok": false, "error": "invalid_generation_settings"}
	var snapshot := profile.duplicate() as DungeonGenerationProfile
	snapshot.default_size = size
	snapshot.minimum_size = mini(size.x, size.y)
	snapshot.compact_minimum_size = 0
	var typed_settings := {}
	for key in expected:
		var setting: Variant = settings.get(key)
		match typeof(expected[key]):
			TYPE_INT:
				if not _is_integer(setting):
					return {"ok": false, "error": "invalid_generation_settings"}
				setting = int(setting)
			TYPE_FLOAT:
				if typeof(setting) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(setting)):
					return {"ok": false, "error": "invalid_generation_settings"}
				setting = float(setting)
			_:
				if typeof(setting) != typeof(expected[key]):
					return {"ok": false, "error": "invalid_generation_settings"}
		snapshot.set(key, setting)
		typed_settings[key] = setting
	var normalized := snapshot.settings_for(size)
	if not snapshot.validation_error().is_empty() or normalized != typed_settings:
		return {"ok": false, "error": "invalid_generation_settings"}
	var parameters := DungeonGenerationParameters.new()
	parameters._metadata = {
		"profile_id": profile_id, "strategy_id": strategy_id,
		"algorithm_version": int(version), "width": size.x, "height": size.y,
		"seed": seed_value, "settings": normalized
	}
	if value.has("density"):
		var density: Variant = value["density"]
		if not density is Dictionary or density.size() != 3 or not _is_integer(density.get("version")) or density["version"] != DENSITY_VERSION:
			return {"ok": false, "error": "unsupported_density_version"}
		var target: Variant = density.get("floor_target")
		var run_length: Variant = density.get("run_length")
		if typeof(target) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(target)) or target <= 0.0 or target >= 1.0 or not _is_integer(run_length) or run_length < 1 or run_length > 32:
			return {"ok": false, "error": "invalid_density_settings"}
		parameters._metadata["density"] = {"version": DENSITY_VERSION, "floor_target": float(target), "run_length": int(run_length)}
	return {"ok": true, "parameters": parameters}


static func _is_integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and value == floorf(float(value)) and value >= -2147483648 and value <= 2147483647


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
