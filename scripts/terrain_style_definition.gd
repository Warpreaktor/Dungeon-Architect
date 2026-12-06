class_name TerrainStyleDefinition
extends Resource

@export var style_id: String
@export_enum("floor", "wall") var terrain_kind: String = "floor"
@export var display_name: String
@export var tile_set: TileSet
@export var icon_tile: Vector2i = Vector2i.ZERO
@export var sort_order: int
@export var semantic_tags: Array[String] = []


func atlas() -> TileSetAtlasSource:
	if tile_set == null or not tile_set.has_source(0):
		return null
	return tile_set.get_source(0) as TileSetAtlasSource
