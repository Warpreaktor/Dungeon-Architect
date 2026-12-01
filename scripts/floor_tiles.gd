class_name FloorTiles
extends RefCounted

const TILE_SET: TileSet = preload("res://assets/tilesets/crypt_floor.tres")
const SOURCE_ID := 0

static var _indexes: Dictionary = {}


static func atlas(style_id: String = "") -> TileSetAtlasSource:
	if not style_id.is_empty() and style_id != TerrainStyleCatalog.default_id("floor"):
		var style := TerrainStyleCatalog.definition(style_id)
		if style != null and style.terrain_kind == "floor":
			return style.atlas()
	return TILE_SET.get_source(SOURCE_ID) as TileSetAtlasSource


static func atlas_for_cell(data: DungeonMap, cell: Vector2i) -> TileSetAtlasSource:
	return atlas(data.terrain_style_at("floor", cell))


static func texture_region(data: DungeonMap, cell: Vector2i, source: TileSetAtlasSource = null) -> Rect2i:
	if source == null:
		source = atlas_for_cell(data, cell)
	var source_id := source.get_instance_id()
	if not _indexes.has(source_id):
		_index_tiles(source)
	var index: Dictionary = _indexes[source_id]
	var regions: Array[Rect2i] = index["regions"]
	var weights: Array[float] = index["weights"]
	var total: float = weights.back()
	if total <= 0.0:
		return regions[0]
	var roll: float = float(_cell_hash(data.map_id, cell)) / 4294967296.0 * total
	return regions[mini(weights.bsearch(roll, false), regions.size() - 1)]


static func _cell_hash(map_id: String, cell: Vector2i) -> int:
	var value: int = (map_id.trim_prefix(OfficialCampaignLibrary.ID_PREFIX).hash() ^ (cell.x * 0x1f123bb5) ^ (cell.y * 0x5f356495)) & 0xffffffff
	value = ((value ^ (value >> 16)) * 0x45d9f3b) & 0xffffffff
	value = ((value ^ (value >> 16)) * 0x45d9f3b) & 0xffffffff
	return value ^ (value >> 16)


static func _invalidate_index(source_id: int) -> void:
	_indexes.erase(source_id)


static func _index_tiles(source: TileSetAtlasSource) -> void:
	var source_id := source.get_instance_id()
	var invalidate := _invalidate_index.bind(source_id)
	if not source.changed.is_connected(invalidate):
		source.changed.connect(invalidate)
	var coords: Array[Vector2i] = []
	for index in range(source.get_tiles_count()):
		coords.append(source.get_tile_id(index))
	coords.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var total: float = 0.0
	var regions: Array[Rect2i] = []
	var weights: Array[float] = []
	for tile in coords:
		var tile_data: TileData = source.get_tile_data(tile, 0)
		total += maxf(0.0, tile_data.probability)
		regions.append(source.get_tile_texture_region(tile))
		weights.append(total)
	_indexes[source_id] = {"regions": regions, "weights": weights}
