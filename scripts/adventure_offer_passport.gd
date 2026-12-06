class_name AdventureOfferPassport
extends RefCounted

const METADATA_KEY := "adventure_offer"
const VERSION := 1


static func offer_id(expedition_id: String, raid_number: int, index: int) -> String:
	return "%s_raid_%d_offer_%d" % [expedition_id, raid_number, index + 1]


static func seal(dungeon: DungeonMap, floor_style_id: String, wall_style_id: String, theme_id: String = "") -> void:
	dungeon.metadata[METADATA_KEY] = {"version": VERSION, "floor_style_id": floor_style_id, "wall_style_id": wall_style_id}
	if not theme_id.is_empty():
		dungeon.metadata[METADATA_KEY]["theme_id"] = theme_id
	dungeon.metadata[METADATA_KEY]["signature"] = _signature(dungeon.to_dict())


static func _signature(snapshot: Dictionary) -> String:
	var payload := snapshot.duplicate(true)
	payload.metadata[METADATA_KEY].erase("signature")
	return ExpeditionPreparation._signature(payload)


static func is_sealed(snapshot: Dictionary) -> bool:
	return snapshot.get("metadata") is Dictionary and snapshot.metadata.has(METADATA_KEY)


static func describe(snapshot: Dictionary) -> Dictionary:
	if not is_sealed(snapshot):
		return {}
	var passport: Variant = snapshot.metadata[METADATA_KEY]
	var generation: Variant = snapshot.metadata.get(DungeonGenerationParameters.METADATA_KEY)
	if not passport is Dictionary or passport.get("version") != VERSION or not generation is Dictionary:
		return {}
	for key in ["floor_style_id", "wall_style_id"]:
		if not passport.get(key) is String or not ResourceCatalog.is_valid_id(passport[key]):
			return {}
	if passport.has("theme_id") and (not passport.theme_id is String or not ResourceCatalog.is_valid_id(passport.theme_id)):
		return {}
	if not passport.get("signature") is String or passport.signature != _signature(snapshot):
		return {}
	if not snapshot.get("id") is String or not snapshot.get("name") is String or snapshot.name.strip_edges().is_empty():
		return {}
	if not ProgressSnapshotCodec.valid_random_integer(generation.get("seed")) or not generation.get("profile_id") is String or not snapshot.metadata.get("theme") is String:
		return {}
	if not ProgressSnapshotCodec._is_integer(snapshot.get("width")) or not ProgressSnapshotCodec._is_integer(snapshot.get("height")) or generation.get("width") != snapshot.width or generation.get("height") != snapshot.height:
		return {}
	return {"id": snapshot.id, "name": snapshot.name, "seed": generation.seed,
		"width": int(snapshot.width), "height": int(snapshot.height), "architecture_id": generation.profile_id,
		"theme_id": passport.get("theme_id", snapshot.metadata.theme), "floor_style_id": passport.floor_style_id,
		"wall_style_id": passport.wall_style_id, "signature": passport.signature}


static func describe_legacy(snapshot: Dictionary) -> Dictionary:
	var metadata: Dictionary = snapshot.get("metadata", {}) if snapshot.get("metadata") is Dictionary else {}
	var generation: Dictionary = metadata.get(DungeonGenerationParameters.METADATA_KEY, {}) if metadata.get(DungeonGenerationParameters.METADATA_KEY) is Dictionary else {}
	var styles := {"floor": TerrainStyleCatalog.default_id("floor"), "wall": TerrainStyleCatalog.default_id("wall")}
	for entry in snapshot.get("terrain_styles", []):
		if entry is Dictionary and styles.has(entry.get("kind")):
			styles[entry.kind] = entry.style
	return {"id": snapshot.id, "name": str(snapshot.get("name", "Безымянное подземелье")), "seed": generation.get("seed", ""),
		"width": int(snapshot.width), "height": int(snapshot.height), "architecture_id": generation.get("profile_id", ""),
		"theme_id": metadata.get("theme", DungeonMap.DEFAULT_THEME), "floor_style_id": styles.floor,
		"wall_style_id": styles.wall, "signature": ExpeditionPreparation._signature(snapshot)}


static func matches_variant(snapshot: Dictionary, variant: Dictionary, expected_id: String) -> bool:
	var passport := describe(snapshot)
	if passport.is_empty() or passport.id != expected_id or not variant.get("generation") is Dictionary:
		return false
	if variant.has("name") and passport.name != variant.name:
		return false
	var generation: Dictionary = variant.generation
	if ExpeditionPreparation._signature(snapshot.metadata[DungeonGenerationParameters.METADATA_KEY]) != ExpeditionPreparation._signature(generation):
		return false
	if passport.theme_id != variant.get("theme_id", generation.get("settings", {}).get("theme")):
		return false
	for kind in ["floor", "wall"]:
		var key: String = kind + "_style_id"
		if passport[key] != variant.get(key):
			return false
	return AdventureThemeZones.matches_palette(snapshot.metadata.get(AdventureThemeZones.METADATA_KEY), variant)


static func matches_materials(dungeon: DungeonMap, variant: Dictionary) -> bool:
	if dungeon.metadata.has(AdventureThemeZones.METADATA_KEY):
		return AdventureThemeZones.validate(dungeon, variant)
	if not variant.has("theme_id"):
		return true
	for y in range(dungeon.height):
		for x in range(dungeon.width):
			var cell := Vector2i(x, y)
			if dungeon.terrain_style_at("floor", cell, true) != variant.get("floor_style_id"):
				return false
			if dungeon.get_terrain(x, y) == "wall" and dungeon.terrain_style_at("wall", cell, true) != variant.get("wall_style_id"):
				return false
	return true
