extends "res://tests/adventure_profile_matrix.gd"

const SIZES: Array[Vector2i] = [Vector2i(8, 8), Vector2i(8, 64), Vector2i(16, 24), Vector2i(31, 33), Vector2i(32, 32), Vector2i(64, 8), Vector2i(64, 64), Vector2i(24, 40)]
const SEEDS: Array[int] = [73, 9007199254740993]


func _themed_geometry(profile: AdventureProfile, architecture: String, theme_id: String, size: Vector2i, seed_value: int) -> DungeonMap:
	var restricted := profile.offer_profile.duplicate() as AdventureOfferProfile
	restricted.architecture_ids = [architecture]
	restricted.theme_ids = [theme_id]
	var request := {"seed": str(seed_value), "count": 1, "min_size": [size.x, size.y], "max_size": [size.x, size.y]}
	var variants := AdventureOfferParameters.choose(request, restricted)
	assert(variants.size() == 1, str(request))
	var variant := variants[0]
	var themes := AdventureThemeCatalog.available_themes(architecture)
	var palette := AdventureThemeZones.palette_for(variant, themes, restricted.zone_count(size), seed_value)
	if palette.size() > 1:
		variant.zone_palette = palette
	request.variants = variants
	var expedition_id := "expedition_" + ("matrix:%s:%s:%d" % [architecture, theme_id, seed_value]).sha256_text().left(32)
	var job := AdventureGeometryAdapter.prepare(request, expedition_id, 1, 1)
	assert(not job.is_empty(), str(request))
	var result := AdventureGeometryAdapter.generate(job)
	assert(result.ok, str(result))
	var dungeon: DungeonMap = result.maps[0]
	assert(result.attempts <= int(variant.generation.settings.max_attempts))
	assert(dungeon.width == size.x and dungeon.height == size.y)
	assert(DungeonGenerationValidator.validate_skeleton(dungeon).ok)
	assert(AdventureOfferPassport.matches_variant(dungeon.to_dict(), variant, dungeon.map_id))
	assert(AdventureOfferPassport.matches_materials(dungeon, variant))
	if dungeon.metadata.has(AdventureThemeZones.METADATA_KEY):
		assert(AdventureThemeZones.validate(dungeon, variant))
	var repeated := AdventureGeometryAdapter.generate(job)
	assert(repeated.ok and repeated.attempts == result.attempts)
	assert(ExpeditionPreparation._signature(dungeon.to_dict()) == ExpeditionPreparation._signature(repeated.maps[0].to_dict()))
	return dungeon


func run_matrix(difficulty_id: String) -> void:
	var population_only := OS.get_cmdline_user_args().has("--population-only")
	var profile := AdventureProfile.default_profile()
	var difficulty := profile.difficulty_settings.profile(difficulty_id)
	assert(difficulty != null)
	var pairs: Array[Dictionary] = []
	for architecture in profile.offer_profile.architecture_ids:
		for theme in AdventureThemeCatalog.available_themes(architecture):
			pairs.append({"architecture": architecture, "theme": theme.theme_id})
	var tiers := profile.progression_profile.tiers
	var case_count := 0
	var zone_count := 0
	var sizes_seen := {}
	var tier_seen := {}
	var difficulty_index := profile.difficulty_settings.profiles.find(difficulty)
	for round_index in range(SEEDS.size()):
		for pair_index in range(pairs.size()):
			var pair := pairs[pair_index]
			var size := SIZES[(pair_index + round_index + difficulty_index) % SIZES.size()]
			var tier := tiers[(pair_index + round_index * 2 + difficulty_index) % tiers.size()]
			var raid := tier.first_raid
			var seed_value := SEEDS[round_index]
			print("Matrix input: ", difficulty_id, "/", pair.architecture, "/", pair.theme, "/", size, "/seed ", seed_value, "/raid ", raid)
			var dungeon := _themed_geometry(profile, pair.architecture, pair.theme, size, seed_value)
			var stats := _case(profile, difficulty, tier, raid, dungeon, seed_value, population_only)
			assert(not stats.is_empty())
			if not dungeon.metadata.get(AdventureThemeZones.METADATA_KEY, {}).is_empty():
				zone_count += 1
			sizes_seen[size] = true
			tier_seen[tier.tier_id] = true
			case_count += 1
	assert(sizes_seen.size() == SIZES.size() and tier_seen.size() == tiers.size() and zone_count > 0)
	var reference := _themed_geometry(profile, profile.offer_profile.architecture_ids[0], AdventureThemeCatalog.DEFAULT_ID, Vector2i(24, 24), SEEDS[0])
	var first: Dictionary = {}
	var saturated: Dictionary = {}
	var late_tier: AdventureProgressionTier = tiers.back()
	var late_raid := late_tier.first_raid
	while late_raid % profile.progression_profile.boss_interval == 0:
		late_raid += 1
	var raids: Array[int] = [1, 8, 20, 40, 60, late_raid, late_raid + profile.progression_profile.boss_interval * 13]
	for raid in raids:
		var stats := _case(profile, difficulty, profile.progression_profile.tier_for_raid(raid), raid, reference, SEEDS[0], population_only)
		if raid == 1:
			first = stats
		if raid == late_raid:
			saturated = stats
		if raid == raids.back():
			assert(stats == saturated, "Last tier must saturate for the same non-boss map and seed")
		case_count += 1
	assert(saturated.danger >= first.danger and saturated.early >= first.early)
	print("Population matrix " if population_only else "Full generation matrix ", difficulty_id, ": ", case_count, " cases; architecture/theme pairs=", pairs.size(), "; multi-zone maps=", zone_count)
	quit()
