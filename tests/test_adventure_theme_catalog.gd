extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_catalog()
	_test_resolution()
	_test_resource_roundtrip()
	_test_missing_assets()
	print("Adventure theme catalog OK")
	quit()


func _test_catalog() -> void:
	var ids := AdventureThemeCatalog.list_ids()
	assert(ids.has(AdventureThemeCatalog.DEFAULT_ID))
	var materials_used := {"floor": {}, "wall": {}}
	for id in ids:
		var theme := AdventureThemeCatalog.definition(id)
		assert(theme != null and theme.theme_id == id and theme.is_valid())
		if not theme.enabled:
			continue
		assert(not theme.semantic_tags.is_empty() and not theme.name_places.is_empty() and not theme.name_epithets.is_empty())
		assert(theme.available_material_sets().size() == theme.material_sets.size())
		for materials in theme.available_material_sets():
			assert(materials.weight > 0)
			materials_used.floor[materials.floor_style_id] = true
			materials_used.wall[materials.wall_style_id] = true
			assert(TerrainStyleCatalog.definition(materials.floor_style_id).terrain_kind == "floor")
			assert(TerrainStyleCatalog.definition(materials.wall_style_id).terrain_kind == "wall")
	for kind in ["floor", "wall"]:
		for material in TerrainStyleCatalog.definitions(kind):
			assert(materials_used[kind].has(material.style_id), material.display_name)
	for architecture in DungeonGenerationCatalog.list_ids():
		var themes := AdventureThemeCatalog.available_themes(architecture)
		assert(not themes.is_empty())
		for theme in themes:
			assert(theme.supports_architecture(architecture))
			assert(theme.weight > 0 and not theme.available_material_sets().is_empty())
	assert(AdventureThemeCatalog.available_themes("unknown_architecture").is_empty())
	assert(AdventureThemeCatalog.definition("../stone_dungeon") == null)
	assert(AdventureThemeCatalog.definition("unknown_theme") == null)


func _test_resolution() -> void:
	var fallback := AdventureThemeCatalog.resolve_materials("unknown_theme", "catacombs")
	assert(fallback.theme_id == AdventureThemeCatalog.DEFAULT_ID)
	assert(fallback.floor_style_id == TerrainStyleCatalog.default_id("floor"))
	assert(fallback.wall_style_id == TerrainStyleCatalog.default_id("wall"))
	assert(AdventureThemeCatalog.resolve_materials("paved_passages", "burrows") == fallback)
	assert(AdventureThemeCatalog.resolve_materials("paved_passages", "unknown_architecture").is_empty())
	var exact := AdventureThemeCatalog.resolve_materials("ruined_dungeon", "catacombs", "small_cobblestone", "ruined_walls")
	assert(exact.theme_id == "ruined_dungeon" and exact.floor_style_id == "small_cobblestone" and exact.wall_style_id == "ruined_walls")
	var replaced := AdventureThemeCatalog.resolve_materials("ruined_dungeon", "catacombs", "missing_floor", "ruined_walls")
	assert(replaced.theme_id == exact.theme_id and replaced.floor_style_id == "crypt_floor" and replaced.wall_style_id == exact.wall_style_id)
	assert(AdventureThemeCatalog.resolve_materials("ruined_dungeon", "catacombs", "stone_walls", "crypt_floor") == replaced)


func _test_resource_roundtrip() -> void:
	var theme := AdventureThemeCatalog.definition("ruined_dungeon").duplicate(true) as AdventureThemeDefinition
	theme.theme_id = "future_theme"
	theme.display_name = "Будущая тематика"
	theme.weight = 7
	theme.architecture_ids = ["catacombs"]
	assert(theme.is_valid() and theme.supports_architecture("catacombs") and not theme.supports_architecture("burrows"))
	var path := "user://future_theme.tres"
	assert(ResourceSaver.save(theme, path) == OK)
	var restored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AdventureThemeDefinition
	assert(restored != null and restored.is_valid() and restored.weight == 7)
	assert(restored.available_material_sets().size() == theme.material_sets.size())
	assert(restored.semantic_tags == theme.semantic_tags and restored.name_places == theme.name_places and restored.name_epithets == theme.name_epithets)
	restored.material_sets[0].floor_style_id = "missing_floor"
	assert(restored.is_valid() and restored.available_material_sets().size() == 1)
	restored.material_sets[1].wall_style_id = "crypt_floor"
	assert(restored.available_material_sets().is_empty())
	restored.enabled = false
	restored.material_sets.clear()
	restored.name_places.clear()
	restored.name_epithets.clear()
	assert(restored.is_valid() and restored.available_material_sets().is_empty())
	restored.enabled = true
	assert(not restored.is_valid())
	assert(AdventureThemeCatalog.definition("ruined_dungeon").available_material_sets().size() == 2)


func _test_missing_assets() -> void:
	var cobble := TerrainStyleCatalog.definition("small_cobblestone")
	var missing_cobble := cobble.duplicate() as TerrainStyleDefinition
	missing_cobble.tile_set = null
	var cached: Dictionary = ResourceCatalog._resources_by_directory[TerrainStyleCatalog.DIRECTORY]
	cached[cobble.style_id] = missing_cobble
	var within_theme := AdventureThemeCatalog.resolve_materials("ruined_dungeon", "catacombs", "small_cobblestone", "ruined_walls")
	cached[cobble.style_id] = cobble
	assert(within_theme.theme_id == "ruined_dungeon" and within_theme.floor_style_id == "crypt_floor" and within_theme.wall_style_id == "ruined_walls")
	var original := TerrainStyleCatalog.definition("ruined_walls")
	var broken := original.duplicate() as TerrainStyleDefinition
	broken.tile_set = null
	cached[original.style_id] = broken
	var unavailable := AdventureThemeCatalog.resolve_materials("ruined_dungeon", "catacombs", "crypt_floor", "ruined_walls")
	var available := AdventureThemeCatalog.available_themes("catacombs")
	cached[original.style_id] = original
	assert(unavailable.theme_id == AdventureThemeCatalog.DEFAULT_ID)
	for theme in available:
		assert(theme.theme_id != "ruined_dungeon")
	var theme_cache: Dictionary = ResourceCatalog._resources_by_directory[AdventureThemeCatalog.DIRECTORY]
	var previous := AdventureThemeCatalog.definition(AdventureThemeCatalog.DEFAULT_ID)
	var disabled := previous.duplicate() as AdventureThemeDefinition
	disabled.enabled = false
	theme_cache[previous.theme_id] = disabled
	var alternative := AdventureThemeCatalog.resolve_materials("missing_theme", "catacombs")
	theme_cache[previous.theme_id] = previous
	assert(not alternative.is_empty() and alternative.theme_id != previous.theme_id)
	var stone := TerrainStyleCatalog.definition("stone_walls")
	var missing_stone := stone.duplicate() as TerrainStyleDefinition
	missing_stone.tile_set = null
	cached[original.style_id] = broken
	cached[stone.style_id] = missing_stone
	var unavailable_all := AdventureThemeCatalog.resolve_materials("ruined_dungeon", "catacombs")
	cached[original.style_id] = original
	cached[stone.style_id] = stone
	assert(unavailable_all.is_empty())
