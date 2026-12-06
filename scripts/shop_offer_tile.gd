class_name ShopOfferTile
extends Button

signal inspected(offer_id: String)
signal purchase_requested(offer_id: String)

var offer_id := ""
var section := "stock"
var quote: Dictionary = {}
var _double_press := false
var sale_validator: Callable
var sale_handler: Callable


func configure(data: Dictionary, offer_section: String, current_quote: Dictionary) -> void:
	offer_id = data.id
	section = offer_section
	quote = current_quote.duplicate(true)
	var item := ItemCatalog.get_item(data.item_id)
	var instance := ItemInstance.from_dict(quote.get("instance", {})) if not quote.get("instance", {}).is_empty() else null
	custom_minimum_size = Vector2(76, 80)
	icon = item.icon if item != null else null
	expand_icon = true
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	text = "%d  ·  ×%d" % [data.price, data.remaining]
	add_theme_constant_override("icon_max_width", 48)
	add_theme_font_size_override("font_size", 13)
	var display := ItemMagicCatalog.display_name(item, instance) if item != null else ""
	tooltip_text = display + ("\n" + str(quote.get("reason", "")) if not quote.get("available", false) else "")
	if instance != null and instance.rarity != ItemInstance.Rarity.COMMON:
		add_theme_color_override("font_color", ItemMagicCatalog.display_color(instance))
	modulate = Color.WHITE if quote.get("available", false) else Color(0.55, 0.55, 0.55)
	pressed.connect(_on_pressed)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_double_press = event.double_click


func _on_pressed() -> void:
	if _double_press:
		if quote.get("available", false):
			purchase_requested.emit(offer_id)
		_double_press = false
	else:
		inspected.emit(offer_id)


func _get_drag_data(_position: Vector2) -> Variant:
	if not quote.get("available", false):
		return null
	var preview := TextureRect.new()
	preview.texture = icon
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(48, 48)
	set_drag_preview(preview)
	return {"kind": section, "slot": offer_id}


func _can_drop_data(position: Vector2, data: Variant) -> bool:
	return sale_validator.is_valid() and bool(sale_validator.call(position, data))


func _drop_data(position: Vector2, data: Variant) -> void:
	if _can_drop_data(position, data) and sale_handler.is_valid():
		sale_handler.call(position, data)
