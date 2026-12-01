class_name WallTiles
extends RefCounted

const TILE_SET: TileSet = preload("res://assets/tilesets/stone_walls.tres")
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const PEERING_BITS := [TileSet.CELL_NEIGHBOR_TOP_SIDE, TileSet.CELL_NEIGHBOR_RIGHT_SIDE, TileSet.CELL_NEIGHBOR_BOTTOM_SIDE, TileSet.CELL_NEIGHBOR_LEFT_SIDE]
const SOURCE_ID := 0

static var _tiles_by_source: Dictionary = {}


static func atlas(style_id: String = "") -> TileSetAtlasSource:
	if not style_id.is_empty() and style_id != TerrainStyleCatalog.default_id("wall"):
		var style := TerrainStyleCatalog.definition(style_id)
		if style != null and style.terrain_kind == "wall":
			return style.atlas()
	return TILE_SET.get_source(SOURCE_ID) as TileSetAtlasSource


static func atlas_for_cell(data: DungeonMap, cell: Vector2i) -> TileSetAtlasSource:
	return atlas(data.terrain_style_at("wall", cell))


static func connection_mask(data: DungeonMap, cell: Vector2i, terrain_overrides: Dictionary = {}) -> int:
	var mask: int = 0
	for index in range(SIDES.size()):
		var neighbor: Vector2i = cell + SIDES[index]
		if data.contains(neighbor.x, neighbor.y) and terrain_overrides.get(neighbor, data.get_terrain(neighbor.x, neighbor.y)) == "wall":
			mask |= 1 << index
	return mask


static func atlas_coords(data: DungeonMap, cell: Vector2i, terrain_overrides: Dictionary = {}, source: TileSetAtlasSource = null) -> Vector2i:
	if source == null:
		source = atlas_for_cell(data, cell)
	if not _tiles_by_source.has(source):
		_index_tiles(source)
	return _tiles_by_source[source].get(connection_mask(data, cell, terrain_overrides), source.get_tile_id(0))


static func texture_region(data: DungeonMap, cell: Vector2i, terrain_overrides: Dictionary = {}, source: TileSetAtlasSource = null) -> Rect2i:
	if source == null:
		source = atlas_for_cell(data, cell)
	return source.get_tile_texture_region(atlas_coords(data, cell, terrain_overrides, source))


static func _index_tiles(source: TileSetAtlasSource) -> void:
	var tiles_by_mask: Dictionary = {}
	for index in range(source.get_tiles_count()):
		var coords: Vector2i = source.get_tile_id(index)
		var tile: TileData = source.get_tile_data(coords, 0)
		if tile.terrain_set != 0 or tile.terrain != 0:
			continue
		var mask: int = 0
		for side in range(PEERING_BITS.size()):
			if tile.get_terrain_peering_bit(PEERING_BITS[side]) == tile.terrain:
				mask |= 1 << side
		tiles_by_mask[mask] = coords
	_tiles_by_source[source] = tiles_by_mask
