class_name MonsterTierIcon
extends RefCounted

const SKULL: Texture2D = preload("res://assets/icons/shared/monster_tier.png")
const ICON_SIZE := Vector2i(256, 256)
const SKULL_HEIGHT := 58.0
const ROW_WIDTH := 218.0
const ROW_TOP := 2.0
const GAP_RATIO := 0.06

static var _overlays: Dictionary = {}
static var _icons: Dictionary = {}


static func badge_rects(tier: int) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	if tier <= 0:
		return rects
	var aspect := float(SKULL.get_width()) / SKULL.get_height()
	var width := minf(SKULL_HEIGHT * aspect, ROW_WIDTH / (tier + (tier - 1) * GAP_RATIO))
	var height := width / aspect
	var stride := width * (1.0 + GAP_RATIO)
	var start := (ICON_SIZE.x - width - stride * (tier - 1)) * 0.5
	var extent := Vector2i(maxi(1, roundi(width)), maxi(1, roundi(height)))
	for index in range(tier):
		rects.append(Rect2i(Vector2i(roundi(start + index * stride), roundi(ROW_TOP)), extent))
	return rects


static func overlay(tier: int) -> Texture2D:
	if tier <= 0:
		return null
	if _overlays.has(tier):
		return _overlays[tier] as Texture2D
	var rects := badge_rects(tier)
	var image := Image.create_empty(ICON_SIZE.x, ICON_SIZE.y, false, Image.FORMAT_RGBA8)
	var skull := SKULL.get_image()
	skull.convert(Image.FORMAT_RGBA8)
	skull.resize(rects[0].size.x, rects[0].size.y, Image.INTERPOLATE_LANCZOS)
	for rect in rects:
		image.blend_rect(skull, Rect2i(Vector2i.ZERO, skull.get_size()), rect.position)
	var result := ImageTexture.create_from_image(image)
	_overlays[tier] = result
	return result


static func compose(monster: MonsterDefinition) -> Texture2D:
	if monster == null or monster.icon == null:
		return null
	if monster.tier <= 0:
		return monster.icon
	var art := monster.icon
	var by_tier: Dictionary = _icons.get(art, {})
	if by_tier.has(monster.tier):
		return by_tier[monster.tier] as Texture2D
	var image := art.get_image()
	if image == null or image.is_empty():
		return art
	if image.is_compressed() and image.decompress() != OK:
		return art
	image.convert(Image.FORMAT_RGBA8)
	image.resize(ICON_SIZE.x, ICON_SIZE.y, Image.INTERPOLATE_LANCZOS)
	var badges := overlay(monster.tier).get_image()
	image.blend_rect(badges, Rect2i(Vector2i.ZERO, ICON_SIZE), Vector2i.ZERO)
	var result := ImageTexture.create_from_image(image)
	by_tier[monster.tier] = result
	_icons[art] = by_tier
	return result


static func draw_badges(canvas: CanvasItem, rect: Rect2, tier: int) -> void:
	var badges := overlay(tier)
	if badges != null:
		canvas.draw_texture_rect(badges, rect, false)
