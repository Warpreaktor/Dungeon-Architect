class_name TerrainStyleCatalog
extends RefCounted

const DIRECTORY := "res://data/terrain_styles"
const DEFAULT_IDS := {"floor": "crypt_floor", "wall": "stone_walls"}

static var _icons: Dictionary = {}


static func definition(style_id: String) -> TerrainStyleDefinition:
	var style := ResourceCatalog.load_by_id(DIRECTORY, style_id) as TerrainStyleDefinition
	if style == null or style.style_id != style_id or not DEFAULT_IDS.has(style.terrain_kind) or style.display_name.strip_edges().is_empty():
		return null
	var atlas := style.atlas()
	return style if atlas != null and atlas.texture != null and atlas.has_tile(style.icon_tile) else null


static func default_id(kind: String) -> String:
	return DEFAULT_IDS.get(kind, "")


static func resolve_id(kind: String, style_id: String) -> String:
	var style := definition(style_id)
	return style_id if style != null and style.terrain_kind == kind else default_id(kind)


static func definitions(kind: String) -> Array[TerrainStyleDefinition]:
	var result: Array[TerrainStyleDefinition] = []
	for id in ResourceCatalog.list_ids(DIRECTORY):
		var style := definition(id)
		if style != null and style.terrain_kind == kind:
			result.append(style)
	result.sort_custom(func(a: TerrainStyleDefinition, b: TerrainStyleDefinition) -> bool: return a.style_id < b.style_id if a.sort_order == b.sort_order else a.sort_order < b.sort_order)
	return result


static func icon(style_id: String) -> Texture2D:
	if _icons.has(style_id):
		return _icons[style_id]
	var style := definition(style_id)
	if style == null:
		return null
	var atlas := style.atlas()
	var texture := AtlasTexture.new()
	texture.atlas = atlas.texture
	texture.region = Rect2(atlas.get_tile_texture_region(style.icon_tile))
	texture.filter_clip = true
	_icons[style_id] = texture
	return texture
