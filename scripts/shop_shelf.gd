class_name ShopShelf
extends VBoxContainer

signal offer_inspected(section: String, id: String)
signal sale_requested(kind: String, slot: Variant)
signal filter_changed
signal section_changed
signal upgrade_inspected(tile: ShopUpgradeTile)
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
var upgrade_member: HeroState
var _upgrade_list: VBoxContainer
var _tab_hint: Label
var _tab_hint_timer: Timer
const TAB_DEFINITIONS := [
	["Товары", "stock", "res://assets/ui/shop/tab_goods.png", "res://assets/icons/map_objects/chest.png"],
	["Выкуп", "buyback", "res://assets/ui/shop/tab_buyback.png", "res://assets/icons/stats/24x24/gold.png"],
	["Улучшения", "upgrades", "res://assets/ui/shop/tab_upgrades.png", "res://assets/icons/stats/24x24/attack.png"]
]


func _ready() -> void:
	name = "ShopShelf"
	add_theme_constant_override("separation", 6)
	_tabs = HBoxContainer.new()
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override("separation", 6)
	add_child(_tabs)
	var group := ButtonGroup.new()
	for entry in TAB_DEFINITIONS:
		var tab := Button.new()
		tab.tooltip_text = entry[0]
		tab.name = str(entry[1]).capitalize() + "Tab"
		var path: String = entry[2] if ResourceLoader.exists(entry[2], "Texture2D") else entry[3]
		tab.icon = load(path) as Texture2D
		tab.expand_icon = true
		tab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.custom_minimum_size = Vector2(48, 44)
		tab.add_theme_constant_override("icon_max_width", 38)
		var active := StyleBoxFlat.new()
		active.bg_color = Color("503e29")
		active.border_color = Color("d9b36d")
		active.set_border_width_all(2)
		active.border_width_bottom = 4
		active.set_corner_radius_all(5)
		tab.add_theme_stylebox_override("pressed", active)
		tab.add_theme_stylebox_override("hover_pressed", active)
		tab.focus_entered.connect(_show_tab_hint.bind(tab))
		tab.pressed.connect(_show_tab_hint.bind(tab))
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = entry[1] == section
		tab.size_flags_horizontal = SIZE_SHRINK_CENTER
		tab.pressed.connect(_select_section.bind(str(entry[1])))
		_tabs.add_child(tab)
	_tab_hint = Label.new()
	_tab_hint.top_level = true
	_tab_hint.mouse_filter = MOUSE_FILTER_IGNORE
	_tab_hint.z_index = 30
	var hint_style := StyleBoxFlat.new()
	hint_style.bg_color = Color("20252b")
	hint_style.border_color = Color("9c8151")
	hint_style.set_border_width_all(1)
	hint_style.set_corner_radius_all(4)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		hint_style.set_content_margin(side, 5)
	_tab_hint.add_theme_stylebox_override("normal", hint_style)
	add_child(_tab_hint)
	_tab_hint.hide()
	_tab_hint_timer = Timer.new()
	_tab_hint_timer.one_shot = true
	_tab_hint_timer.timeout.connect(_tab_hint.hide)
	add_child(_tab_hint_timer)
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
	_upgrade_list = VBoxContainer.new()
	_upgrade_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_upgrade_list.hide()
	_scroll.add_child(_upgrade_list)
	_scroll.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	_grid.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	_scroll.resized.connect(_resize_grid)
	_resize_grid()


func configure(next_session: GameSession) -> void:
	session = next_session
	section = "stock"
	upgrade_member = null
	_selected_offer_id = ""
	_category = -1
	_filter.select(0)
	_sync_tabs()
	_tab_hint.hide()
	refresh()


func clear() -> void:
	session = null
	upgrade_member = null
	_tab_hint.hide()
	_selected_offer_id = ""
	section = "stock"
	_sync_tabs()
	refresh()


func _show_tab_hint(tab: Button) -> void:
	if not is_visible_in_tree() or _tab_hint == null:
		return
	_tab_hint.text = tab.tooltip_text
	_tab_hint.reset_size()
	var bounds := get_viewport_rect().grow(-4)
	var anchor := tab.get_global_rect()
	_tab_hint.global_position = Vector2(anchor.get_center().x - _tab_hint.size.x * 0.5, anchor.end.y + 2).clamp(bounds.position, (bounds.end - _tab_hint.size).max(bounds.position))
	_tab_hint.show()
	_tab_hint_timer.start(1.2)


func _sync_tabs() -> void:
	for index in range(TAB_DEFINITIONS.size()):
		_tabs.get_child(index).set_pressed_no_signal(TAB_DEFINITIONS[index][1] == section)


func _select_section(next: String) -> void:
	if next not in ["stock", "buyback", "upgrades"]:
		return
	if section != next:
		_selected_offer_id = ""
	section = next
	_sync_tabs()
	filter_changed.emit()
	section_changed.emit()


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
	var upgrades := section == "upgrades"
	_filter.visible = not upgrades
	_grid.visible = not upgrades
	_upgrade_list.visible = upgrades
	for child in _upgrade_list.get_children():
		_upgrade_list.remove_child(child)
		child.queue_free()
	_tiles.clear()
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var shop := ShopTradeService._shop(session)
	if shop.is_empty():
		return
	if upgrades:
		_refresh_upgrades()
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
		_grid.add_child(tile)
		_tiles[data.id] = tile
	if not _tiles.has(_selected_offer_id):
		_selected_offer_id = ""
	select_offer(_selected_offer_id)
	_resize_grid()


func _refresh_upgrades() -> void:
	for member in session.party:
		if member.health <= 0 or member.personal_armament == null or (upgrade_member != null and member != upgrade_member):
			continue
		for upgrade in member.personal_armament.definition.allowed_upgrades:
			if upgrade == null:
				continue
			var quote := PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id)
			if quote.is_empty() or upgrade.level_definition(int(quote.next_level)) == null:
				continue
			var tile := ShopUpgradeTile.new()
			tile.configure(member, upgrade, quote, false, member == upgrade_member)
			_upgrade_list.add_child(tile)
			tile.pressed.connect(func() -> void: upgrade_inspected.emit(tile))


func select_offer(id: String) -> void:
	_selected_offer_id = id if _tiles.has(id) else ""
	for tile: ShopOfferTile in _tiles.values():
		tile.set_selected(tile.offer_id == _selected_offer_id)


func offer_at(point: Vector2) -> Dictionary:
	if not is_visible_in_tree() or not _scroll.is_visible_in_tree() or not _scroll.get_global_rect().has_point(point):
		return {}
	for tile: ShopOfferTile in _tiles.values():
		if tile.get_global_rect().has_point(point):
			return {"kind": section, "slot": tile.offer_id}
	return {}


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	if section == "upgrades" or not data is Dictionary:
		return false
	if data.get("kind") == "owned_equipment":
		return owned_sale_validator.is_valid() and owned_sale_validator.call(str(data.slot))
	return data.get("kind") in ["bag", "equipment"] and ShopTradeService.sell_quote(session, data.kind, data.slot).get("available", false)


func _drop_data(_position: Vector2, data: Variant) -> void:
	if _can_drop_data(_position, data):
		sale_requested.emit(data.kind, data.slot)
