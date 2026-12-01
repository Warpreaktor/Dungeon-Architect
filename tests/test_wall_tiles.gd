extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var center := Vector2i(3, 3)
	var data: DungeonMap = DungeonMap.create_blank(7, 7)
	assert(data.set_terrain(center.x, center.y, "wall"))
	assert(WallTiles.TILE_SET.get_terrain_set_mode(0) == TileSet.TERRAIN_MODE_MATCH_SIDES)
	assert(WallTiles.atlas().get_tiles_count() == 16)
	var wall_image: Image = WallTiles.atlas().texture.get_image()
	assert(wall_image.detect_alpha() == Image.ALPHA_NONE)
	for mask in range(16):
		for index in range(4):
			var neighbor: Vector2i = center + WallTiles.SIDES[index]
			data.set_terrain(neighbor.x, neighbor.y, "wall" if mask & (1 << index) else "floor")
		assert(WallTiles.connection_mask(data, center) == mask)
		var coords := Vector2i(mask & 3, mask >> 2)
		assert(WallTiles.atlas_coords(data, center) == coords)
		var region: Rect2i = WallTiles.texture_region(data, center)
		assert(region == Rect2i(coords * 256, Vector2i(256, 256)))

	_test_ruined_walls()

	# Угол внешней границы не соединяется с клетками за картой.
	assert(WallTiles.connection_mask(data, Vector2i.ZERO) == 6)
	var canvas := DungeonCanvas.new()
	root.add_child(canvas)
	canvas.map_data = data
	var before := canvas.capture_edit_state()
	assert(data.erase_at(3, 2))
	assert(WallTiles.connection_mask(data, center) == 14)
	assert(data.set_terrain(4, 3, "floor"))
	assert(WallTiles.connection_mask(data, center) == 12)
	assert(data.move_existing("wall", "", Vector2i(3, 4), Vector2i(4, 4)))
	assert(WallTiles.connection_mask(data, center) == 8)
	canvas.restore_edit_state(before)
	assert(WallTiles.connection_mask(data, center) == 15)
	assert(WallTiles.connection_mask(data, Vector2i(3, 2)) == 4)
	var restored := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data.to_dict())))
	assert(restored != null and restored.terrain == data.terrain)
	assert(WallTiles.atlas_coords(restored, center) == Vector2i(3, 3))
	assert(MapPreview.make_preview(restored) != null)
	canvas.queue_free()
	print("Wall terrain connections: OK")
	quit()


func _test_ruined_walls() -> void:
	var style_id := "ruined_walls"
	var style := TerrainStyleCatalog.definition(style_id)
	assert(style != null and style.display_name == "Разрушенная стена")
	assert(style.tile_set.get_terrain_set_mode(0) == TileSet.TERRAIN_MODE_MATCH_SIDES)
	var atlas := style.atlas()
	assert(atlas != WallTiles.atlas() and atlas.get_tiles_count() == 16)
	assert(atlas.texture.get_size() == Vector2(1024, 1024))
	assert(atlas.texture_region_size == Vector2i(256, 256))
	var center := Vector2i(3, 3)
	var data := DungeonMap.create_blank(7, 7)
	assert(data.set_terrain(center.x, center.y, "wall", style_id))
	for mask in range(16):
		for index in range(WallTiles.SIDES.size()):
			var neighbor: Vector2i = center + WallTiles.SIDES[index]
			var connected := (mask & (1 << index)) != 0
			data.set_terrain(neighbor.x, neighbor.y, "wall" if connected else "floor")
			if connected:
				data.set_terrain(neighbor.x, neighbor.y, "wall", style_id if index % 2 == 0 else TerrainStyleCatalog.default_id("wall"))
		assert(WallTiles.atlas_for_cell(data, center) == atlas)
		assert(WallTiles.connection_mask(data, center) == mask)
		var coords := Vector2i(mask & 3, mask >> 2)
		assert(WallTiles.atlas_coords(data, center) == coords)
		assert(WallTiles.texture_region(data, center) == Rect2i(coords * 256, Vector2i(256, 256)))
		var tile := atlas.get_tile_data(coords, 0)
		for index in range(WallTiles.PEERING_BITS.size()):
			assert((tile.get_terrain_peering_bit(WallTiles.PEERING_BITS[index]) == tile.terrain) == ((mask & (1 << index)) != 0))
	var right := center + Vector2i.RIGHT
	assert(WallTiles.atlas_for_cell(data, right) == WallTiles.atlas())
	assert(WallTiles.connection_mask(data, right) & 8)
	assert(WallTiles.atlas_coords(data, center, {right: "floor"}) == Vector2i(1, 3))
	var original := MapPreview.make_preview(data).get_image().get_data()
	var restored := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data.to_dict())))
	assert(restored != null and restored.to_dict() == data.to_dict())
	assert(restored.terrain_style_at("wall", center) == style_id)
	assert(MapPreview.make_preview(restored).get_image().get_data() == original)
	assert(restored.set_terrain(center.x, center.y, "wall", TerrainStyleCatalog.default_id("wall")))
	assert(MapPreview.make_preview(restored).get_image().get_data() != original)
	assert(restored.set_terrain(center.x, center.y, "wall", style_id))
	assert(restored.move_existing("wall", "", center, Vector2i(2, 2)))
	assert(restored.terrain_style_at("wall", Vector2i(2, 2)) == style_id)
	assert(restored.terrain_style_at("wall", center) == TerrainStyleCatalog.default_id("wall"))
