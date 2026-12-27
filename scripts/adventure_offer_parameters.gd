class_name AdventureOfferParameters
extends RefCounted

const SIZE_POLICY_BOUNDS := "bounds"


static func choose(request: Dictionary, profile: AdventureOfferProfile) -> Array[Dictionary]:
	var variants: Array[Dictionary] = []
	if not valid_request(request) or profile == null or not profile.is_valid():
		return variants
	var rng := RandomNumberGenerator.new()
	rng.seed = int(request.seed)
	var architecture_rng := RandomNumberGenerator.new()
	architecture_rng.seed = _domain_seed(request.seed, "architecture")
	var profiles: Dictionary[String, DungeonGenerationProfile] = {}
	var themes_by_architecture := {}
	for id in profile.architecture_ids:
		var themes := AdventureThemeCatalog.available_themes(id, profile.theme_ids)
		if not themes.is_empty():
			profiles[id] = DungeonGenerationCatalog.definition(id)
			themes_by_architecture[id] = themes
	var sizes: Array[Vector2i] = []
	for width in range(int(request.min_size[0]), int(request.max_size[0]) + 1):
		for height in range(int(request.min_size[1]), int(request.max_size[1]) + 1):
			var size := Vector2i(width, height)
			for definition in profiles.values():
				if definition.accepts_adventure_size(size):
					sizes.append(size)
					break
	if sizes.is_empty():
		return variants
	var remaining_sizes := sizes.duplicate()
	var used_architectures := {}
	var shapes := {}
	var lexicon := AdventureNameGenerator.lexicon_for(profile.name_locale)
	if lexicon == null:
		return []
	var used_names := {}
	for index in range(int(request.count)):
		if remaining_sizes.is_empty():
			remaining_sizes = sizes.duplicate()
		var size: Vector2i
		if request.get("size_policy") == SIZE_POLICY_BOUNDS and int(request.count) >= 2 and index < 2:
			size = remaining_sizes.front() if index == 0 else remaining_sizes.back()
		elif request.get("size_policy") == SIZE_POLICY_BOUNDS and index == 2:
			var lower: Vector2i = sizes.front()
			var upper: Vector2i = sizes.back()
			var interior: Array[Vector2i] = []
			for candidate in remaining_sizes:
				if candidate.x > lower.x and candidate.x < upper.x and candidate.y > lower.y and candidate.y < upper.y:
					interior.append(candidate)
			size = _choose_size(rng, interior if not interior.is_empty() else remaining_sizes, shapes)
		else:
			size = _choose_size(rng, remaining_sizes, shapes)
		remaining_sizes.erase(size)
		shapes[size.x == size.y] = true
		var compatible: Array[String] = []
		var unused: Array[String] = []
		for id in profile.architecture_ids:
			if profiles.has(id) and profiles[id].accepts_adventure_size(size):
				compatible.append(id)
				if not used_architectures.has(id):
					unused.append(id)
		var candidates := unused if not unused.is_empty() else compatible
		var architecture := candidates[architecture_rng.randi_range(0, candidates.size() - 1)]
		used_architectures[architecture] = true
		var style := AdventureThemeCatalog.choose_materials(themes_by_architecture[architecture],
			_offer_rng(request.seed, "theme", index), _offer_rng(request.seed, "style", index))
		if style.is_empty():
			return []
		var seed_value := _domain_seed(request.seed, "geometry:%d" % index)
		var prepared := DungeonGenerationParameters.prepare_adventure(size, architecture, seed_value)
		if not prepared.ok:
			return []
		var parameters: DungeonGenerationParameters = prepared.parameters
		style["generation"] = parameters.to_dict()
		var context := AdventureNameGenerator.context_for(architecture, style)
		var name := AdventureNameGenerator.generate(lexicon, context, _offer_rng(request.seed, "names", index), used_names)
		if name.is_empty():
			return []
		style["name"] = name
		used_names[name] = true
		var zone_count := profile.zone_count(size)
		if zone_count > 1:
			var palette := AdventureThemeZones.palette_for(style, themes_by_architecture[architecture], zone_count, _domain_seed(request.seed, "zones:%d" % index))
			if palette.size() > 1:
				style["zone_palette"] = palette
		variants.append(style)
	return variants


static func legacy_names_for_request(request: Dictionary) -> Array[String]:
	var names: Array[String] = []
	if not valid_request(request):
		return names
	var pool: Array[String] = []
	for place in DungeonMap.NAME_PLACES:
		for epithet in DungeonMap.NAME_SECRETS:
			pool.append("%s %s" % [place, epithet])
	var remaining := pool.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = _domain_seed(request.seed, "names")
	for index in range(int(request.count)):
		if remaining.is_empty():
			remaining = pool.duplicate()
		names.append(remaining.pop_at(rng.randi_range(0, remaining.size() - 1)))
	return names


static func _domain_seed(seed_value: String, domain: String) -> int:
	return ("%s:%s" % [seed_value, domain]).sha256_text().left(15).hex_to_int()


static func _offer_rng(seed_value: String, domain: String, index: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = _domain_seed(seed_value, "%s:%d" % [domain, index])
	return rng


static func valid_request(request: Dictionary) -> bool:
	if request.has("size_policy") and (not request.size_policy is String or request.size_policy != SIZE_POLICY_BOUNDS):
		return false
	if not ProgressSnapshotCodec.valid_random_integer(request.get("seed")) or not ProgressSnapshotCodec._is_integer(request.get("count")) or request.count < 1 or request.count > AdventureProfile.MAX_OFFER_COUNT:
		return false
	for key in ["min_size", "max_size"]:
		if not request.get(key) is Array or request[key].size() != 2:
			return false
		for value in request[key]:
			if not ProgressSnapshotCodec._is_integer(value) or value < 3 or value > DungeonMap.MAX_SIZE:
				return false
	return request.min_size[0] <= request.max_size[0] and request.min_size[1] <= request.max_size[1]


static func _choose_size(rng: RandomNumberGenerator, sizes: Array[Vector2i], shapes: Dictionary) -> Vector2i:
	if shapes.size() == 1:
		var alternatives: Array[Vector2i] = []
		for size in sizes:
			if not shapes.has(size.x == size.y):
				alternatives.append(size)
		if not alternatives.is_empty():
			return alternatives[rng.randi_range(0, alternatives.size() - 1)]
	return sizes[rng.randi_range(0, sizes.size() - 1)]


static func restore(request: Dictionary, raw: Variant, frozen: bool = false) -> Array[Dictionary]:
	var variants: Array[Dictionary] = []
	if not valid_request(request) or not raw is Array or raw.size() != int(request.count):
		return variants
	for entry in raw:
		if not entry is Dictionary:
			return []
		for key in ["floor_style_id", "wall_style_id"]:
			if not entry.get(key) is String or not ResourceCatalog.is_valid_id(entry[key]):
				return []
			if not frozen:
				var style := TerrainStyleCatalog.definition(entry[key])
				if style != null and style.terrain_kind != key.trim_suffix("_style_id"):
					return []
		var metadata: Dictionary
		if frozen:
			metadata = _frozen_generation(entry.get("generation"))
			if metadata.is_empty():
				return []
		else:
			var restored := DungeonGenerationParameters.restore(entry.get("generation"))
			if not restored.ok:
				return []
			var parameters: DungeonGenerationParameters = restored.parameters
			metadata = parameters.to_dict()
		if metadata.width < request.min_size[0] or metadata.width > request.max_size[0] or metadata.height < request.min_size[1] or metadata.height > request.max_size[1] or metadata.seed != str(_domain_seed(request.seed, "geometry:%d" % variants.size())):
			return []
		var variant := {"floor_style_id": entry.floor_style_id, "wall_style_id": entry.wall_style_id, "generation": metadata}
		if entry.has("theme_id"):
			if not entry.theme_id is String or not ResourceCatalog.is_valid_id(entry.theme_id):
				return []
			variant["theme_id"] = entry.theme_id
		if entry.has("name"):
			if not entry.name is String or entry.name.strip_edges().is_empty():
				return []
			variant["name"] = entry.name
		if entry.has("zone_palette"):
			if not variant.has("theme_id") or not AdventureThemeZones.valid_palette(entry.zone_palette, variant):
				return []
			if not frozen:
				for pair in entry.zone_palette:
					for kind in ["floor", "wall"]:
						var definition := TerrainStyleCatalog.definition(pair[kind + "_style_id"])
						if definition != null and definition.terrain_kind != kind:
							return []
			variant["zone_palette"] = entry.zone_palette.duplicate(true)
		variants.append(variant)
	return variants


static func _frozen_generation(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not ExpeditionState._json_value(raw):
		return {}
	for key in ["profile_id", "strategy_id"]:
		if not raw.get(key) is String or not ResourceCatalog.is_valid_id(raw[key]):
			return {}
	for key in ["width", "height", "algorithm_version"]:
		if not ProgressSnapshotCodec._is_integer(raw.get(key)) or raw[key] < 1:
			return {}
	if not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or not raw.get("settings") is Dictionary or not raw.settings.get("theme") is String:
		return {}
	return raw.duplicate(true)


static func resolve_materials(variant: Dictionary) -> Dictionary:
	var result := variant.duplicate(true)
	if not variant.has("theme_id"):
		for kind in ["floor", "wall"]:
			var key: String = kind + "_style_id"
			result[key] = TerrainStyleCatalog.resolve_id(kind, variant[key])
		return result
	var floor_style := TerrainStyleCatalog.definition(variant.floor_style_id)
	var wall_style := TerrainStyleCatalog.definition(variant.wall_style_id)
	if floor_style != null and floor_style.terrain_kind == "floor" and wall_style != null and wall_style.terrain_kind == "wall":
		AdventureThemeZones.resolve_palette(result)
		return result
	var replacement := AdventureThemeCatalog.resolve_materials(variant.theme_id, variant.generation.profile_id, variant.floor_style_id, variant.wall_style_id)
	if replacement.is_empty():
		return {}
	result.merge(replacement, true)
	AdventureThemeZones.resolve_palette(result)
	return result
