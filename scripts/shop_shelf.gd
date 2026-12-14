class_name ShopShelf
extends VBoxContainer

signal offer_inspected(section: String, id: String)
signal purchase_requested(section: String, id: String, quote: Dictionary)
signal sale_requested(kind: String, slot: Variant)
signal filter_changed
var owned_sale_validator: Callable

var session: GameSession
var section := "stock"
var _category := -1
var _tabs: HBoxContainer
var _filter: OptionButton
var _scroll: ScrollContainer
var _grid: GridContainer
var _tiles: Dictionary = {}
var _selected_offer_id := ""


func _ready() -> void:
	name = "ShopShelf"
	add_theme_constant_override("separation", 6)
	_tabs = HBoxContainer.new()
	add_child(_tabs)
	var group := ButtonGroup.new()
	for entry in [["Товары", "stock"], ["Выкуп", "buyback"]]:
		var tab := Button.new()
		tab.text = entry[0]
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = entry[1] == section
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.pressed.connect(_select_section.bind(str(entry[1])))
		_tabs.add_child(tab)
	_filter = OptionButton.new()
	_filter.fit_to_longest_item = false
	for category in [["Все", -1], ["Доспехи", ItemDefinition.TradeCategory.ARMOR], ["Аксессуары", ItemDefinition.TradeCategory.ACCESSORY], ["Зелья", ItemDefinition.TradeCategory.POTION]]:
		_filter.add_item(category[0])
		_filter.set_item_metadata(_filter.item_count - 1, category[1])
	_filter.item_selected.connect(_select_category)
	add_child(_filter)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = 12
	add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 1
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_scroll.add_child(_grid)
	_scroll.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	_grid.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	_scroll.resized.connect(_resize_grid)
	_resize_grid()


func configure(next_session: GameSession) -> void:
	session = next_session
	section = "stock"
	_selected_offer_id = ""
	_category = -1
	_filter.select(0)
	_tabs.get_child(0).set_pressed_no_signal(true)
	_tabs.get_child(1).set_pressed_no_signal(false)
	refresh()


func clear() -> void:
	session = null
	_selected_offer_id = ""
	refresh()


func _select_section(next: String) -> void:
	if section != next:
		_selected_offer_id = ""
	section = next
	filter_changed.emit()
	refresh()


func _select_category(index: int) -> void:
	_category = int(_filter.get_item_metadata(index))
	filter_changed.emit()
	refresh()


func _resize_grid() -> void:
	var width := maxf(1.0, _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x)
	_grid.columns = TradeItemCard.columns_for(width)
	var side := TradeItemCard.side_for(width, _grid.columns)
	for tile: ShopOfferTile in _tiles.values():
		tile.set_cell_size(side)


func refresh() -> void:
	_tiles.clear()
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var shop := ShopTradeService._shop(session)
	if shop.is_empty():
		return
	for data: Dictionary in shop[section]:
		var item := ItemCatalog.get_item(data.item_id)
		if item == null or (_category >= 0 and item.trade_category != _category):
			continue
		var tile := ShopOfferTile.new()
		tile.size_flags_horizontal = SIZE_SHRINK_BEGIN
		tile.configure(data, section, ShopTradeService.buy_quote(session, section, data.id))
		tile.sale_validator = _can_drop_data
		tile.sale_handler = _drop_data
		tile.inspected.connect(func(id: String) -> void: offer_inspected.emit(section, id))
		tile.purchase_requested.connect(func(id: String) -> void: purchase_requested.emit(tile.section, id, tile.quote.duplicate(true)))
		_grid.add_child(tile)
		_tiles[data.id] = tile
	if not _tiles.has(_selected_offer_id):
		_selected_offer_id = ""
	select_offer(_selected_offer_id)
	_resize_grid()


func select_offer(id: String) -> void:
	_selected_offer_id = id if _tiles.has(id) else ""
	for tile: ShopOfferTile in _tiles.values():
		tile.set_selected(tile.offer_id == _selected_offer_id)


func offer_at(point: Vector2) -> Dictionary:
	if not _scroll.get_global_rect().has_point(point):
		return {}
	for tile: ShopOfferTile in _tiles.values():
		if tile.get_global_rect().has_point(point):
			return {"kind": section, "slot": tile.offer_id}
	return {}


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.get("kind") == "owned_equipment":
		return owned_sale_validator.is_valid() and owned_sale_validator.call(str(data.slot))
	return data.get("kind") in ["bag", "equipment"] and ShopTradeService.sell_quote(session, data.kind, data.slot).get("available", false)


func _drop_data(_position: Vector2, data: Variant) -> void:
	if _can_drop_data(_position, data):
		sale_requested.emit(data.kind, data.slot)
