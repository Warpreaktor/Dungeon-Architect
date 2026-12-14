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
var _card: TradeItemCard
var _selected := false
var _texture: Texture2D


func configure(data: Dictionary, offer_section: String, current_quote: Dictionary) -> void:
	offer_id = data.id
	section = offer_section
	quote = current_quote.duplicate(true)
	var item := ItemCatalog.get_item(data.item_id)
	var instance := ItemInstance.from_dict(quote.get("instance", {})) if not quote.get("instance", {}).is_empty() else null
	_texture = item.icon if item != null else null
	_card = TradeItemCard.new()
	add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.configure(item, instance, data.remaining, quote)
	tooltip_text = _card.description()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(_update_card_state)
	mouse_exited.connect(_update_card_state)
	focus_entered.connect(_update_card_state)
	focus_exited.connect(_update_card_state)
	pressed.connect(_on_pressed)
	set_cell_size(TradeItemCard.MIN_SIDE)


func set_cell_size(side: float) -> void:
	custom_minimum_size = TradeItemCard.card_size(side)


func set_selected(value: bool) -> void:
	_selected = value
	_update_card_state()


func _update_card_state() -> void:
	_card.set_state(_selected, 0, is_hovered() or has_focus())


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
	preview.texture = _texture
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
