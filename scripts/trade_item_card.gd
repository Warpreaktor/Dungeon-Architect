class_name TradeItemCard
extends Control

const GOLD_ICON := preload("res://assets/icons/stats/24x24/gold.png")
const EQUIPPED_BADGE_PATH := "res://assets/ui/shop/equipped_badge.png"
const MIN_SIDE := 60.0
const MAX_SIDE := 76.0
const GAP := 6.0

static var _equipped_badge: Texture2D
static var _badge_checked := false

var _item: ItemDefinition
var _instance: ItemInstance
var _quantity := 0
var _quote: Dictionary = {}
var _owner_name := ""
var _selected := false
var _drop_state := 0
var _hovered := false
var _focused := false
var _highlight := 0.0
var _highlight_tween: Tween
var _frame := StyleBoxFlat.new()


static func columns_for(width: float) -> int:
	return maxi(1, floori((width + GAP) / (MIN_SIDE + GAP)))


static func side_for(width: float, columns: int) -> float:
	return clampf(floorf((width - GAP * (columns - 1)) / columns), 28.0, MAX_SIDE)


static func card_size(side: float) -> Vector2:
	return Vector2(side, side + maxf(17.0, roundf(side * 0.26)))


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_corner_radius_all(4)
	if not _badge_checked:
		_badge_checked = true
		if ResourceLoader.exists(EQUIPPED_BADGE_PATH, "Texture2D"):
			_equipped_badge = load(EQUIPPED_BADGE_PATH) as Texture2D
	resized.connect(queue_redraw)


func configure(item: ItemDefinition, instance: ItemInstance, quantity: int, quote: Dictionary, owner_name: String = "") -> void:
	_item = item
	_instance = instance
	_quantity = quantity
	_quote = quote
	_owner_name = owner_name
	queue_redraw()


func set_state(selected: bool, drop_state: int = 0, hovered: bool = false, focused: bool = false) -> void:
	if _selected == selected and _drop_state == drop_state and _hovered == hovered and _focused == focused:
		return
	_selected = selected
	_drop_state = drop_state
	_hovered = hovered
	_focused = focused
	if _highlight_tween != null and _highlight_tween.is_valid():
		_highlight_tween.kill()
	var target := 1.0 if _hovered and _item != null else 0.0
	if not is_equal_approx(_highlight, target):
		_highlight_tween = create_tween()
		_highlight_tween.tween_method(_set_highlight, _highlight, target, 0.12)
	queue_redraw()


func _set_highlight(value: float) -> void:
	_highlight = value
	queue_redraw()


static func quality_description(instance: ItemInstance) -> String:
	if instance == null:
		return ""
	var quality := ItemMagicCatalog.quality(instance.quality_id)
	var rarity := ItemMagicCatalog.rarity(instance.rarity)
	var values := PackedStringArray()
	if quality != null:
		values.append(quality.display_name)
	if rarity != null and instance.rarity != ItemInstance.Rarity.COMMON:
		values.append(rarity.display_name)
	return " · ".join(values)


func description() -> String:
	if _item == null:
		return ""
	var lines := PackedStringArray([ItemMagicCatalog.display_name(_item, _instance)])
	var quality := quality_description(_instance)
	if not quality.is_empty():
		lines.append(quality)
	if not _owner_name.is_empty():
		lines.append("Надето: " + _owner_name)
	if not _quote.get("available", false) and not str(_quote.get("reason", "")).is_empty():
		lines.append(str(_quote.reason))
	return "\n".join(lines)


func _draw() -> void:
	var side := minf(size.x, size.y)
	var icon_rect := Rect2(Vector2((size.x - side) * 0.5, 0), Vector2(side, side))
	var available: bool = _quote.get("available", false)
	var rarity := ItemMagicCatalog.display_color(_instance) if _instance != null and _instance.rarity != ItemInstance.Rarity.COMMON else Color(0.35, 0.44, 0.47)
	_frame.bg_color = Color(0.19, 0.23, 0.24) if _selected else Color(0.065, 0.095, 0.12).lerp(Color(0.15, 0.19, 0.20), _highlight)
	_frame.border_color = Color(0.83, 0.29, 0.31) if _drop_state == 2 else (Color(0.91, 0.72, 0.37) if _selected or _drop_state == 1 else rarity)
	_frame.set_border_width_all(2 if _selected or _drop_state != 0 else 1)
	draw_style_box(_frame, icon_rect)
	if _focused:
		var focus_rect := icon_rect.grow(-3.0)
		var length := minf(8.0, side * 0.2)
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var start: Vector2 = focus_rect.position + focus_rect.size * corner
			draw_line(start, start + Vector2((1.0 - 2.0 * corner.x) * length, 0), Color("f6e1ab"), 2.0, true)
			draw_line(start, start + Vector2(0, (1.0 - 2.0 * corner.y) * length), Color("f6e1ab"), 2.0, true)
	if _item == null:
		return
	var font := get_theme_default_font()
	var font_size := clampi(roundi(side * 0.19), 9, 14)
	if _item.icon != null:
		var bounds := icon_rect.grow(-5.0)
		var texture_size := _item.icon.get_size()
		var fitted := texture_size * minf(bounds.size.x / maxf(texture_size.x, 1.0), bounds.size.y / maxf(texture_size.y, 1.0))
		var tint := Color.WHITE if available else Color(0.64, 0.64, 0.64)
		if ItemDurabilityService.is_broken(_instance, _item):
			tint = Color(0.48, 0.48, 0.48)
		draw_texture_rect(_item.icon, Rect2(bounds.get_center() - fitted * 0.5, fitted), false, tint)
	if _instance != null and ItemDurabilityService.tracks(_item):
		var durability := DescriptionTemplate.resource_amount(_instance.durability, ItemDurabilityService.maximum(_item, _instance))
		var baseline := icon_rect.end.y - 3.0
		var position := Vector2(icon_rect.position.x, baseline)
		draw_string_outline(font, position, durability, HORIZONTAL_ALIGNMENT_CENTER, side, font_size, 4, Color.BLACK)
		draw_string(font, position, durability, HORIZONTAL_ALIGNMENT_CENTER, side, font_size, Color("ff8c85") if ItemDurabilityService.is_broken(_instance, _item) else Color("e4e9ef"))
	if _instance != null and _instance.quality_id != ItemMagicCatalog.RULES.default_quality_id:
		var quality := ItemMagicCatalog.quality(_instance.quality_id)
		if quality != null:
			var tier := ItemMagicCatalog.RULES.qualities.find(quality)
			var dot_size := clampf(side * 0.075, 2.0, 5.0)
			for index in range(maxi(1, tier)):
				var position := Vector2(icon_rect.position.x + 4.0 + index * (dot_size + 2.0), 4.0)
				draw_rect(Rect2(position - Vector2.ONE, Vector2.ONE * (dot_size + 2.0)), Color(0.08, 0.08, 0.08))
				draw_rect(Rect2(position, Vector2.ONE * dot_size), Color("edc77a"))
	if not _owner_name.is_empty():
		var badge_size := clampf(side * 0.32, 12.0, 24.0)
		var badge_rect := Rect2(icon_rect.end.x - badge_size - 2.0, 2.0, badge_size, badge_size)
		if _equipped_badge != null:
			draw_texture_rect(_equipped_badge, badge_rect, false)
		else:
			var center := badge_rect.get_center()
			var radius := badge_size * 0.4
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0)]), Color("edc77a"))
	var price := str(_quote.price) if available and _quote.has("price") else "–"
	if _quote.has("section") and _quote.has("price"):
		price = str(_quote.price)
	var quantity := "×%d" % _quantity
	var content := price + "  " + quantity
	var coin_side := float(font_size)
	while font_size > 8 and font.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + coin_side + 4.0 > size.x:
		font_size -= 1
		coin_side = float(font_size)
	var text_width := font.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var start := maxf(0.0, (size.x - text_width - coin_side - 3.0) * 0.5)
	var y := side + (size.y - side - font.get_height(font_size)) * 0.5
	draw_texture_rect(GOLD_ICON, Rect2(start, y + (font.get_height(font_size) - coin_side) * 0.5, coin_side, coin_side), false)
	draw_string(font, Vector2(start + coin_side + 3.0, y + font.get_ascent(font_size)), content, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, size.x - start - coin_side - 3.0), font_size, Color("ecd09a") if available else Color("a0a5a9"))
