extends SceneTree

const COBBLESTONE := "small_cobblestone"
const RUINED_WALL := "ruined_walls"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_map()

	print("Terrain style catalog, brushes and persistence: OK")
	quit()


func _test_map() -> void:
	var floor_default := TerrainStyleCatalog.default_id("floor")
	var wall_default := TerrainStyleCatalog.default_id("wall")


	var new_style := TerrainStyleCatalog.definition(COBBLESTONE)
	assert(new_style != null)
	var new_atlas := new_style.atlas()
	assert(new_atlas.get_tiles_count() == 20 and new_atlas.texture.get_size() == Vector2(1280, 1024))
	assert(new_atlas.texture_region_size == Vector2i(256, 256))
	var data := DungeonMap.create_blank(12, 12)
	data.map_id = "terrain_styles_test"
	var cell := Vector2i(3, 3)
	var neighbor := cell + Vector2i.RIGHT
	assert(data.terrain_style_at("floor", cell) == floor_default)
	assert(data.terrain_style_at("wall", Vector2i.ZERO) == wall_default)
	assert(not data.to_dict().has("terrain_styles"))
	assert(data.place_entity("chest", cell.x, cell.y))
	var original_preview := MapPreview.make_preview(data).get_image().get_data()
	var entities_before := data.entities.duplicate(true)
	assert(data.set_terrain(cell.x, cell.y, "floor", COBBLESTONE))
	assert(not data.set_terrain(cell.x, cell.y, "floor", COBBLESTONE))
	assert(not data.set_terrain(cell.x, cell.y, "wall", COBBLESTONE))
	assert(data.entities == entities_before)
	assert(data.get_terrain(cell.x, cell.y) == "floor")
	assert(FloorTiles.atlas_for_cell(data, cell) == new_atlas)
	assert(FloorTiles.atlas_for_cell(data, neighbor) == FloorTiles.atlas())
	var new_region := FloorTiles.texture_region(data, cell)
	var restored := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data.to_dict())))
	assert(restored != null and restored.to_dict() == data.to_dict())
	assert(restored.terrain_style_at("floor", cell) == COBBLESTONE)
	assert(FloorTiles.texture_region(restored, cell) == new_region)
	assert(restored.copy_for_population().terrain_styles() == data.terrain_styles())
	var changed_preview := MapPreview.make_preview(data).get_image().get_data()
	assert(changed_preview != original_preview)
	assert(changed_preview == MapPreview.make_preview(restored).get_image().get_data())
	var missing := data.to_dict().duplicate(true)
	missing["terrain_styles"][0]["style"] = "missing_style"
	var fallback := DungeonMap.from_dict(missing)
	assert(fallback != null and fallback.terrain_style_at("floor", cell) == floor_default)
	var invalid := data.to_dict().duplicate(true)
	invalid["terrain_styles"][0]["x"] = -1
	assert(DungeonMap.from_dict(invalid) == null)
	assert(data.set_terrain(cell.x, cell.y, "wall", wall_default))
	assert(data.terrain_style_at("floor", cell) == COBBLESTONE)
	assert(data.set_terrain(cell.x, cell.y, "floor"))
	assert(data.terrain_style_at("floor", cell) == COBBLESTONE)
	assert(data.set_terrain(cell.x, cell.y, "floor", floor_default))
	assert(not data.to_dict().has("terrain_styles"))
