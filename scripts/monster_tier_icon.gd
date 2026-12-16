class_name MonsterTierIcon
extends RefCounted

const SKULL: Texture2D = preload("res://assets/icons/shared/monster_tier.png")
const BOSS_BADGE_PATH := "res://assets/icons/shared/boss_tier.png"
const ICON_SIZE := Vector2i(256, 256)
const SKULL_HEIGHT := 58.0
const ROW_WIDTH := 218.0
const ROW_TOP := 2.0
const GAP_RATIO := 0.06

static var _overlays: Dictionary = {}
static var _icons: Dictionary = {}
static var _boss_badge: Texture2D
static var _boss_badge_checked := false


static func _badge_texture(boss: bool) -> Texture2D:
	if not boss:
		return SKULL
	if not _boss_badge_checked:
		_boss_badge_checked = true
		if ResourceLoader.exists(BOSS_BADGE_PATH, "Texture2D"):
			_boss_badge = ResourceLoader.load(BOSS_BADGE_PATH, "Texture2D") as Texture2D
	return _boss_badge if _boss_badge != null else SKULL


static func badge_rects(tier: int, boss: bool = false) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	if tier <= 0:
		return rects
	var texture := _badge_texture(boss)
	var aspect := float(texture.get_width()) / texture.get_height()
	var width := minf(SKULL_HEIGHT * aspect, ROW_WIDTH / (tier + (tier - 1) * GAP_RATIO))
	var height := width / aspect
	var stride := width * (1.0 + GAP_RATIO)
	var start := (ICON_SIZE.x - width - stride * (tier - 1)) * 0.5
	var extent := Vector2i(maxi(1, roundi(width)), maxi(1, roundi(height)))
	for index in range(tier):
		rects.append(Rect2i(Vector2i(roundi(start + index * stride), roundi(ROW_TOP)), extent))
	return rects


static func overlay(tier: int, boss: bool = false) -> Texture2D:
	if tier <= 0:
		return null
	var texture := _badge_texture(boss)
	var by_tier: Dictionary = _overlays.get(texture, {})
	if by_tier.has(tier):
		return by_tier[tier] as Texture2D
	var rects := badge_rects(tier, boss)
	var image := Image.create_empty(ICON_SIZE.x, ICON_SIZE.y, false, Image.FORMAT_RGBA8)
	var badge_image := texture.get_image()
	if badge_image == null or badge_image.is_empty():
		return overlay(tier) if boss and texture != SKULL else null
	if badge_image.is_compressed() and badge_image.decompress() != OK:
		return overlay(tier) if boss and texture != SKULL else null
	badge_image.convert(Image.FORMAT_RGBA8)
	badge_image.resize(rects[0].size.x, rects[0].size.y, Image.INTERPOLATE_LANCZOS)
	for rect in rects:
		image.blend_rect(badge_image, Rect2i(Vector2i.ZERO, badge_image.get_size()), rect.position)
	var result := ImageTexture.create_from_image(image)
	by_tier[tier] = result
	_overlays[texture] = by_tier
	return result


static func compose(monster: MonsterDefinition) -> Texture2D:
	if monster == null or monster.icon == null:
		return null
	if monster.tier <= 0:
		return monster.icon
	var art := monster.icon
	var badges := overlay(monster.tier, monster.rank == MonsterDefinition.Rank.BOSS)
	if badges == null:
		return art
	var by_overlay: Dictionary = _icons.get(art, {})
	if by_overlay.has(badges):
		return by_overlay[badges] as Texture2D
	var image := art.get_image()
	if image == null or image.is_empty():
		return art
	if image.is_compressed() and image.decompress() != OK:
		return art
	image.convert(Image.FORMAT_RGBA8)
	image.resize(ICON_SIZE.x, ICON_SIZE.y, Image.INTERPOLATE_LANCZOS)
	image.blend_rect(badges.get_image(), Rect2i(Vector2i.ZERO, ICON_SIZE), Vector2i.ZERO)
	var result := ImageTexture.create_from_image(image)
	by_overlay[badges] = result
	_icons[art] = by_overlay
	return result


static func draw_badges(canvas: CanvasItem, rect: Rect2, tier: int, boss: bool = false) -> void:
	var badges := overlay(tier, boss)
	if badges != null:
		canvas.draw_texture_rect(badges, rect, false)
