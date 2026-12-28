class_name DeveloperInventoryDialog
extends AcceptDialog

signal loadout_changed(session: GameSession)

var _session: GameSession
var _previous_member: HeroState
var _hero_selector: HFlowContainer
var _catalog: ItemList
var _catalog_model := WorkshopItemCatalog.new()
var _catalog_search: LineEdit
var _catalog_categories: HFlowContainer
var _catalog_sort: OptionButton
var _catalog_count: Label
var _catalog_category: String = WorkshopItemCatalog.ALL
var _catalog_sort_field: String = WorkshopItemCatalog.NAME
var _catalog_filter_pending: bool = false
var _mannequin: EquipmentMannequin
var _bag_grid: GridContainer
var _bag_slots: Array[InventoryGridSlot] = []
var _workspace: BoxContainer
var _right: BoxContainer
var _constructor: VBoxContainer
var _mode_label: Label
var _new_template_button: Button
var _create_equip_button: Button
var _roll_button: Button
var _affix_count: Label
var _editing_instance_id: String = ""
var _draft_rng := RandomNumberGenerator.new()
var _item_icon: TextureRect
var _item_title: Label
var _item_description: Label
var _quality_selector: OptionButton
var _rarity_selector: OptionButton
var _affix_list: VBoxContainer
var _affix_controls: Dictionary = {}
var _quantity: SpinBox
var _feedback: Label
var _add_button: Button
var _apply_button: Button
var _equip_button: Button
var _unequip_button: Button
var _remove_button: Button
var _trash: PanelContainer
var _unequip_all_button: Button
var _clear_bag_button: Button
var _reset_equipment_button: Button
var _confirmation: GameConfirmationDialog
var _pending_operation: Callable
var _pending_session: GameSession
var _pending_member: HeroState
var _selection: Dictionary = {}
var _item_id: String = ""
var _bag_cell_size: float = 42.0
var _updating: bool = false
var _layout_pending: bool = false
var _drag_highlight_data: Dictionary = {}
var _touch_source: Dictionary = {}
var _touch_index: int = -1
var _touch_origin: Vector2
var _touch_started_at: int = 0
var _last_tap: Dictionary = {}
var _last_tap_at: int = 0
var _touch_dragging: bool = false
var _touch_consumes_mouse: bool = false
var _touch_preview: TextureRect


func _ready() -> void:
	title = "Мастерская экипировки разработчика"
	ok_button_text = "Закрыть"
	var workshop_theme := Theme.new()
	workshop_theme.set_stylebox("panel", "AcceptDialog", preload("res://themes/inventory_card.tres"))
	theme = workshop_theme
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	margin.add_child(scroll)
	_workspace = BoxContainer.new()
	_workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workspace.add_theme_constant_override("separation", 12)
	scroll.add_child(_workspace)
	var left := _column(_workspace)
	left.add_child(_caption("Герои"))
	_hero_selector = HFlowContainer.new()
	left.add_child(_hero_selector)
	_mannequin = preload("res://scenes/ui/inventory/components/equipment_mannequin.tscn").instantiate() as EquipmentMannequin
	_mannequin.armament_interactive = false
	_mannequin.custom_minimum_size = Vector2(240, 265)
	left.add_child(_mannequin)
	_mannequin.slot_selected.connect(_select_equipment)
	_mannequin.item_transferred.connect(_transfer_item)
	for slot in _mannequin.slots.values():
		slot.drop_validator = _can_transfer_item
	left.add_child(_caption("Общий рюкзак"))
	_bag_grid = GridContainer.new()
	_bag_grid.columns = InventoryFootprint.COLUMNS
	_bag_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(_bag_grid)
	var actions := HFlowContainer.new()
	left.add_child(actions)
	_equip_button = _action("Надеть", _equip_selected)
	_unequip_button = _action("Снять", _unequip_selected)
	_remove_button = _action("Удалить", _remove_selected)
	for button in [_equip_button, _unequip_button, _remove_button]:
		actions.add_child(button)
	_trash = PanelContainer.new()
	_trash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var trash_style := StyleBoxFlat.new()
	trash_style.bg_color = Color(0.26, 0.12, 0.14, 0.85)
	trash_style.border_color = Color(0.68, 0.35, 0.35)
	trash_style.set_border_width_all(1)
	trash_style.set_corner_radius_all(5)
	trash_style.content_margin_left = 12
	trash_style.content_margin_right = 12
	trash_style.content_margin_top = 5
	trash_style.content_margin_bottom = 5
	_trash.add_theme_stylebox_override("panel", trash_style)
	_trash.set_drag_forwarding(Callable(), _can_drop_trash, _drop_trash)
	var trash_label := _caption("Корзина")
	trash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trash_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trash.add_child(trash_label)
	actions.add_child(_trash)
	var quick_actions := HFlowContainer.new()
	left.add_child(quick_actions)
	_unequip_all_button = _action("Снять всё", _unequip_all)
	_clear_bag_button = _action("Очистить рюкзак", _confirm_clear_bag)
	_reset_equipment_button = _action("Сбросить экипировку", _confirm_reset_equipment)
	for button in [_unequip_all_button, _clear_bag_button, _reset_equipment_button]:
		quick_actions.add_child(button)
	_confirmation = GameConfirmationDialog.new()
	_confirmation.ok_button_text = "Подтвердить"
	_confirmation.cancel_button_text = "Отмена"
	_confirmation.confirmed.connect(_confirm_operation)
	_confirmation.canceled.connect(_cancel_operation)
	add_child(_confirmation)
	_right = BoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_theme_constant_override("separation", 12)
	_workspace.add_child(_right)
	var catalog_panel := _column(_right)
	catalog_panel.add_child(_caption("Каталог предметов"))
	_build_catalog_filters(catalog_panel)
	_catalog = ItemList.new()
	_catalog.icon_mode = ItemList.ICON_MODE_TOP
	_catalog.fixed_icon_size = Vector2i(56, 56)
	_catalog.fixed_column_width = 116
	_catalog.max_columns = 0
	_catalog.same_column_width = true
	for style_name in ["selected", "selected_focus"]:
		_catalog.add_theme_stylebox_override(style_name, _catalog_selected_style())
	_catalog.max_text_lines = 3
	_catalog.custom_minimum_size = Vector2(210, 280)
	_catalog.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalog.item_selected.connect(_on_item_selected)
	_catalog.item_clicked.connect(_on_catalog_clicked)
	_catalog.item_activated.connect(_double_click_catalog)
	_catalog.set_drag_forwarding(_catalog_drag_data, Callable(), Callable())
	catalog_panel.add_child(_catalog)
	_constructor = _column(_right)
	_mode_label = _caption("Новый предмет")
	_constructor.add_child(_mode_label)
	_new_template_button = _action("Создать новый экземпляр", _new_template)
	_constructor.add_child(_new_template_button)
	var heading := HBoxContainer.new()
	_constructor.add_child(heading)
	_item_icon = TextureRect.new()
	_item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item_icon.custom_minimum_size = Vector2(64, 64)
	heading.add_child(_item_icon)
	_item_title = _caption("")
	_item_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_item_title)
	_item_description = _caption("")
	_item_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_constructor.add_child(_item_description)
	var number_row := HBoxContainer.new()
	_constructor.add_child(number_row)
	number_row.add_child(_caption("Количество"))
	_quantity = SpinBox.new()
	_quantity.min_value = 1
	_quantity.max_value = 999
	_quantity.value = 1
	_quantity.value_changed.connect(func(_value: float): _refresh_draft_preview())
	_quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	number_row.add_child(_quantity)
	_constructor.add_child(_caption("Качество"))
	_quality_selector = OptionButton.new()
	_quality_selector.item_selected.connect(func(_index: int): _refresh_draft_preview())
	_constructor.add_child(_quality_selector)
	_constructor.add_child(_caption("Редкость"))
	_rarity_selector = OptionButton.new()
	_rarity_selector.item_selected.connect(_on_rarity_selected)
	_constructor.add_child(_rarity_selector)
	_constructor.add_child(_caption("Магические свойства"))
	_affix_count = _caption("")
	_constructor.add_child(_affix_count)
	_roll_button = _action("Случайные свойства", _roll_properties)
	_roll_button.icon = preload("res://assets/icons/commands/random_action.png")
	_constructor.add_child(_roll_button)
	_affix_list = VBoxContainer.new()
	_constructor.add_child(_affix_list)
	_add_button = _action("Добавить в рюкзак", _add_item)
	_apply_button = _action("Применить изменения", _apply_properties)
	_create_equip_button = _action("Создать и экипировать", _create_and_equip)
	_constructor.add_child(_add_button)
	_constructor.add_child(_create_equip_button)
	_constructor.add_child(_apply_button)
	_feedback = _caption("")
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_constructor.add_child(_feedback)
	_draft_rng.randomize()
	_fill_quality_choices()
	_fill_rarity_choices()
	_fill_item_choices()
	_update_affixes()
	_update_selection_visuals()
	size_changed.connect(_queue_layout)
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)
	set_process_input(false)


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	parent.add_child(column)
	return column


func _queue_layout() -> void:
	if not _layout_pending:
		_layout_pending = true
		_layout_workshop.call_deferred()


func _layout_workshop() -> void:
	_layout_pending = false
	var available := maxf(1.0, size.x - 44.0)
	var column_width := maxf(280.0, _constructor.get_combined_minimum_size().x)
	_workspace.vertical = available < column_width * 2.0 + 12.0
	_right.vertical = _workspace.vertical or available < column_width * 3.0 + 24.0
	_right.size_flags_stretch_ratio = 2.0 if not _right.vertical else 1.0
	var hero_width := available if _workspace.vertical else (available - 12.0) / (2.0 if _right.vertical else 3.0)
	_bag_grid.columns = InventoryFootprint.COLUMNS
	_bag_grid.add_theme_constant_override("h_separation", 0)
	_bag_grid.add_theme_constant_override("v_separation", 0)
	_bag_cell_size = clampf(floorf(hero_width / _bag_grid.columns), 1.0, 40.0)
	for slot in _bag_slots:
		slot.set_cell_size(_bag_cell_size)


func open_for(session: GameSession) -> void:
	if not DeveloperMode.is_enabled() or session == null or not session.is_editor_test or session.party.is_empty():
		return
	if visible:
		hide()
	_session = session
	_previous_member = session.inventory_member
	_session.inventory_member = session.party[0]
	_selection.clear()
	_editing_instance_id = ""
	_rebuild_heroes()
	_feedback.text = ""
	_new_template()
	_refresh_locations()
	var bounds := get_parent().get_viewport().get_visible_rect().size
	popup_centered_clamped(Vector2i(bounds * 0.94), 0.96)
	_queue_layout()
	set_process(true)
	set_process_input(true)


func _on_visibility_changed() -> void:
	if not visible and _session != null:
		_cancel_workshop_drag()
		_cancel_operation()
		_confirmation.hide()
		set_process(false)
		set_process_input(false)
		_session.inventory_member = _previous_member
		_mannequin.clear_session()
		for slot in _bag_slots:
			slot.session = null
		_session = null
		_previous_member = null


func _rebuild_heroes() -> void:
	for child in _hero_selector.get_children():
		_hero_selector.remove_child(child)
		child.queue_free()
	for index in _session.party.size():
		var member: HeroState = _session.party[index]
		var tile := VBoxContainer.new()
		tile.add_theme_constant_override("separation", 2)
		_hero_selector.add_child(tile)
		var button := Button.new()
		button.custom_minimum_size = Vector2(58, 58)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.tooltip_text = member.definition.display_name
		button.toggle_mode = true
		button.set_pressed_no_signal(member == _session.inventory_member)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.09, 0.13, 0.18)
		style.border_color = Color(0.27, 0.42, 0.56)
		style.set_border_width_all(2)
		style.set_corner_radius_all(6)
		var pressed := style.duplicate() as StyleBoxFlat
		pressed.border_color = Color(0.86, 0.7, 0.4)
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_stylebox_override("hover_pressed", pressed)
		button.pressed.connect(_on_hero_selected.bind(index))
		tile.add_child(button)
		var portrait := TextureRect.new()
		portrait.texture = member.definition.portrait
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(portrait)
		portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		var label := _caption(member.definition.display_name)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(label)


func _caption(value: String) -> Label:
	var label := Label.new()
	label.text = value
	return label


func _action(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(callback)
	return button


func _catalog_selected_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.24, 0.33)
	style.border_color = Color(0.86, 0.7, 0.4)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


func _build_catalog_filters(parent: VBoxContainer) -> void:
	_catalog_search = LineEdit.new()
	_catalog_search.placeholder_text = "Поиск по названию"
	_catalog_search.clear_button_enabled = true
	_catalog_search.text_changed.connect(_on_catalog_query_changed)
	parent.add_child(_catalog_search)
	_catalog_categories = HFlowContainer.new()
	parent.add_child(_catalog_categories)
	var group := ButtonGroup.new()
	var categories := WorkshopItemCatalog.categories()
	var selected_style := _catalog_selected_style()
	for category in categories:
		var button := Button.new()
		button.text = categories[category]
		button.toggle_mode = true
		button.button_group = group
		button.add_theme_stylebox_override("pressed", selected_style)
		button.add_theme_stylebox_override("hover_pressed", selected_style)
		button.set_pressed_no_signal(category == _catalog_category)
		button.pressed.connect(_on_catalog_category.bind(category))
		_catalog_categories.add_child(button)
	_catalog_sort = OptionButton.new()
	_catalog_sort.fit_to_longest_item = false
	_catalog_sort.item_selected.connect(_on_catalog_sort)
	parent.add_child(_catalog_sort)
	_catalog_count = _caption("")
	parent.add_child(_catalog_count)


func _fill_item_choices() -> void:
	_catalog_model.load_items()
	_refresh_sort_choices()
	_refresh_catalog()
	if _item_id.is_empty() and _catalog.item_count > 0:
		_on_item_selected(0)


func _on_catalog_category(category: String) -> void:
	_catalog_category = category
	_refresh_sort_choices()
	_refresh_catalog()
	_queue_layout()


func _refresh_sort_choices() -> void:
	var choices := _catalog_model.sort_choices(_catalog_category)
	if not choices.has(_catalog_sort_field):
		_catalog_sort_field = WorkshopItemCatalog.NAME
	_catalog_sort.clear()
	for field in choices:
		_catalog_sort.add_item(str(choices[field]))
		_catalog_sort.set_item_metadata(_catalog_sort.item_count - 1, field)
	_select_metadata(_catalog_sort, _catalog_sort_field)


func _on_catalog_sort(index: int) -> void:
	_catalog_sort_field = str(_catalog_sort.get_item_metadata(index))
	_refresh_catalog()


func _on_catalog_query_changed(_query: String) -> void:
	if not _catalog_filter_pending:
		_catalog_filter_pending = true
		_refresh_catalog.call_deferred()


func _refresh_catalog() -> void:
	_cancel_touch_drag()
	_last_tap.clear()
	_catalog_filter_pending = false
	var items := _catalog_model.matching(_catalog_category, _catalog_search.text)
	WorkshopItemCatalog.sort_items(items, _catalog_sort_field)
	_catalog.clear()
	var selected := -1
	for item in items:
		var index := _catalog.add_item(item.display_name, item.icon)
		_catalog.set_item_metadata(index, item.item_id)
		_catalog.set_item_tooltip(index, _catalog_model.tooltip(item))
		if _selection.is_empty() and item.item_id == _item_id:
			selected = index
	_catalog_count.text = "Предметов: %d" % items.size()
	if selected >= 0:
		_catalog.select(selected)
		_catalog.ensure_current_is_visible.call_deferred()
	else:
		_catalog.get_v_scroll_bar().value = 0.0


func _on_catalog_clicked(index: int, _position: Vector2, mouse_button: int) -> void:
	if mouse_button == MOUSE_BUTTON_LEFT and not _selection.is_empty():
		_on_item_selected(index)


func _fill_quality_choices() -> void:
	_quality_selector.clear()
	for entry in ItemMagicCatalog.RULES.qualities:
		if entry == null:
			continue
		_quality_selector.add_item(entry.display_name)
		_quality_selector.set_item_metadata(_quality_selector.item_count - 1, entry.quality_id)


func _fill_rarity_choices() -> void:
	_rarity_selector.clear()
	for entry in ItemMagicCatalog.RULES.rarities:
		if entry == null:
			continue
		_rarity_selector.add_item(entry.display_name)
		_rarity_selector.set_item_metadata(_rarity_selector.item_count - 1, entry.tier)


func _selected_item() -> ItemDefinition:
	return ItemCatalog.get_item(_item_id)


func _selected_location() -> Dictionary:
	if _session == null or _selection.is_empty():
		return {}
	var kind: String = _selection["kind"]
	var slot: Variant = _selection["slot"]
	var item_id: String
	var instance_id: String
	if kind == "bag":
		var bag := _session.inventory_slot_ids()
		if int(slot) < 0 or int(slot) >= bag.size():
			return {}
		item_id = bag[int(slot)]
		instance_id = _session.inventory_instance_id(int(slot))
	else:
		item_id = _session.equipment_item_id(str(slot))
		instance_id = _session.equipment_instance_id(str(slot))
	if item_id.is_empty():
		return {}
	return {"kind": kind, "slot": slot, "item_id": item_id, "instance_id": instance_id}


func _refresh_locations(preferred_id: String = "", preferred_bag_index: int = -1) -> void:
	if _session == null:
		return
	var was_editing := not _selection.is_empty() or not _editing_instance_id.is_empty()
	_selection.clear()
	var bag := _session.inventory_slot_ids()
	while _bag_slots.size() > bag.size():
		var removed: InventoryGridSlot = _bag_slots.pop_back()
		_bag_grid.remove_child(removed)
		removed.queue_free()
	while _bag_slots.size() < bag.size():
		var slot := preload("res://scenes/ui/inventory/components/inventory_grid_slot.tscn").instantiate() as InventoryGridSlot
		_bag_grid.add_child(slot)
		slot.activated.connect(_select_bag)
		slot.double_activated.connect(_double_click_bag)
		slot.transferred.connect(_transfer_item)
		slot.drop_validator = _can_transfer_item
		_bag_slots.append(slot)
	var owners := InventoryFootprint.occupancy(bag)
	for index in bag.size():
		var owner: int = owners[index] if index < owners.size() else -1
		var item := ItemCatalog.get_item(bag[owner]) if owner >= 0 else null
		var instance_id := _session.inventory_instance_id(owner)
		_bag_slots[index].configure_bag_cell(index, owner, item, _session.inventory_slot_quantity(owner), false, _bag_cell_size, _session)
		_bag_slots[index].tooltip_text = item.display_name + "\n" + item.get_description(_session.item_instance(instance_id)) if item != null else ""
		if (not preferred_id.is_empty() and instance_id == preferred_id and owner == index) or (preferred_bag_index == index and not bag[index].is_empty()):
			_selection = {"kind": "bag", "slot": index}
	_mannequin.show_hero(_session)
	for id in EquipmentSlotRules.SLOT_IDS:
		var item := ItemCatalog.get_item(_session.equipment_item_id(id))
		var instance_id := _session.equipment_instance_id(id)
		var slot: EquipmentSlotControl = _mannequin.slots[id]
		slot.tooltip_text = item.display_name + "\n" + item.get_description(_session.item_instance(instance_id)) if item != null else str(EquipmentSlotRules.LABELS[id])
		if not preferred_id.is_empty() and instance_id == preferred_id:
			_selection = {"kind": "equipment", "slot": id}
	if was_editing and _selection.is_empty():
		_new_template()
	else:
		_show_selected_item()
	_queue_layout()


func _on_hero_selected(index: int) -> void:
	if _session == null or index < 0 or index >= _session.party.size():
		return
	_cancel_workshop_drag()
	_session.inventory_member = _session.party[index]
	_rebuild_heroes()
	_refresh_locations()


func _select_bag(index: int) -> void:
	_selection = {"kind": "bag", "slot": index}
	_show_selected_item()


func _select_equipment(slot_id: String) -> void:
	_selection = {"kind": "equipment", "slot": slot_id}
	_show_selected_item()


func _double_click_bag(index: int) -> void:
	_select_bag(index)
	_equip_selected()


func _catalog_payload(index: int) -> Dictionary:
	if _session == null or index < 0 or index >= _catalog.item_count:
		return {}
	_on_item_selected(index)
	var item := _selected_item()
	if item == null:
		return {}
	var options := _magic_options(item)
	if _is_equipment(item) and options.is_empty():
		return {}
	return {"item_id": item.item_id, "quantity": int(_quantity.value) if item.stackable else 1, "options": options}


func _catalog_drag_data(at: Vector2) -> Variant:
	var payload := _catalog_payload(_catalog.get_item_at_position(at, true))
	if payload.is_empty():
		return null
	var preview := _make_drag_preview(str(payload["item_id"]))
	_catalog.set_drag_preview(preview)
	return {"kind": "catalog", "slot": payload}


func _make_drag_preview(item_id: String) -> TextureRect:
	var preview := TextureRect.new()
	var item := ItemCatalog.get_item(item_id)
	preview.texture = item.icon if item != null else null
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(56, 56)
	preview.size = preview.custom_minimum_size
	return preview


func _double_click_catalog(index: int) -> void:
	var payload := _catalog_payload(index)
	if payload.is_empty():
		return
	var item := ItemCatalog.get_item(str(payload["item_id"]))
	if _is_equipment(item):
		var destination := _session.developer_equipment_destination(item)
		if not destination.is_empty():
			_transfer_item("catalog", payload, "equipment", destination)
	elif not _add_button.disabled:
		var result := _session.developer_add_item(item.item_id, int(payload["quantity"]))
		if int(result.get("received", 0)) > 0:
			loadout_changed.emit(_session)
			_refresh_locations()


func _can_transfer_item(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> bool:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return false
	if to_kind == "trash":
		return _session.developer_can_remove_item(from_kind, from_slot)
	if from_kind == "catalog":
		if not from_slot is Dictionary:
			return false
		return _session.developer_can_create_at(str(from_slot.get("item_id", "")), from_slot.get("options", {}), int(from_slot.get("quantity", 0)), to_kind, to_slot)
	return _session.can_transfer_inventory_item(from_kind, from_slot, to_kind, to_slot)


func _transfer_item(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> void:
	if not _can_transfer_item(from_kind, from_slot, to_kind, to_slot):
		return
	if to_kind == "trash":
		if _session.developer_remove_item(from_kind, from_slot):
			_loadout_updated()
		return
	if from_kind == "catalog":
		var result := _session.developer_create_at(str(from_slot["item_id"]), from_slot["options"], int(from_slot["quantity"]), to_kind, to_slot)
		if result.is_empty():
			return
		loadout_changed.emit(_session)
		_refresh_locations()
		return
	var instance_id := _session.inventory_instance_id(int(from_slot)) if from_kind == "bag" else _session.equipment_instance_id(str(from_slot))
	if not _session.transfer_inventory_item(from_kind, from_slot, to_kind, to_slot):
		return
	loadout_changed.emit(_session)
	_refresh_locations(instance_id, int(to_slot) if to_kind == "bag" else -1)


func _process(_delta: float) -> void:
	var data: Variant = get_viewport().gui_get_drag_data() if get_viewport().gui_is_dragging() else null
	if _touch_dragging:
		data = _touch_source
	var next: Dictionary = data if data is Dictionary and data.has("kind") and data.has("slot") else {}
	if next != _drag_highlight_data:
		_drag_highlight_data = next.duplicate(true)
		_update_drag_highlights(next)


func _update_drag_highlights(data: Dictionary) -> void:
	var valid := not data.is_empty() and _can_transfer_item(str(data["kind"]), data["slot"], "trash", "")
	_trash.self_modulate = Color(1.0, 0.48, 0.48) if valid else Color.WHITE
	for slot in _bag_slots:
		slot.set_drag_drop_state(1 if not data.is_empty() and _can_transfer_item(str(data["kind"]), data["slot"], "bag", slot.drop_anchor(data)) else 0, "workshop")
	for id in EquipmentSlotRules.SLOT_IDS:
		var slot: EquipmentSlotControl = _mannequin.slots[id]
		slot.set_drag_drop_state(1 if not data.is_empty() and _can_transfer_item(str(data["kind"]), data["slot"], "equipment", id) else 0, "workshop")


func _visible_at(control: Control, point: Vector2) -> bool:
	if not control.is_visible_in_tree() or not control.get_global_rect().has_point(point):
		return false
	var ancestor := control.get_parent()
	while ancestor is Control:
		if ancestor.clip_contents and not ancestor.get_global_rect().has_point(point):
			return false
		ancestor = ancestor.get_parent()
	return true


func _slot_at(point: Vector2) -> Dictionary:
	if _visible_at(_trash, point):
		return {"kind": "trash", "slot": ""}
	for slot in _bag_slots:
		if _visible_at(slot, point):
			return {"kind": "bag", "slot": slot.drop_anchor(_touch_source)}
	for id in EquipmentSlotRules.SLOT_IDS:
		if _visible_at(_mannequin.slots[id], point):
			return {"kind": "equipment", "slot": id}
	return {}


func _touch_source_at(point: Vector2) -> Dictionary:
	for slot in _bag_slots:
		if _visible_at(slot, point) and not slot.item_id.is_empty():
			return {"kind": "bag", "slot": slot.slot_index, "grab_offset": InventoryFootprint.coordinate(slot.cell_index) - InventoryFootprint.coordinate(slot.slot_index)}
	var location := _slot_at(point)
	if location.get("kind", "") in ["trash", "bag"]:
		return {}
	if not location.is_empty():
		var id := _session.inventory_slot_ids()[int(location["slot"])] if location["kind"] == "bag" else _session.equipment_item_id(str(location["slot"]))
		return location if not id.is_empty() else {}
	if _visible_at(_catalog, point):
		var index := _catalog.get_item_at_position(point - _catalog.global_position, true)
		if index >= 0:
			return {"kind": "catalog", "slot": index}
	return {}


func _input(event: InputEvent) -> void:
	if not visible or _session == null:
		return
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			_touch_consumes_mouse = not _touch_source_at(event.position).is_empty()
		if _touch_consumes_mouse:
			if not event.pressed:
				_touch_consumes_mouse = false
			set_input_as_handled()
			return
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index < 0:
			_touch_source = _touch_source_at(event.position)
			if not _touch_source.is_empty():
				_touch_index = event.index
				_touch_origin = event.position
				_touch_started_at = Time.get_ticks_msec()
		elif not event.pressed and event.index == _touch_index:
			if _touch_dragging and not event.canceled:
				var dest := _slot_at(event.position)
				if not dest.is_empty():
					_transfer_item(str(_touch_source["kind"]), _touch_source["slot"], str(dest["kind"]), dest["slot"])
				set_input_as_handled()
			elif not event.canceled and event.position.distance_to(_touch_origin) < 16.0:
				var tap := _touch_source_at(event.position)
				if tap == _touch_source:
					var now := Time.get_ticks_msec()
					if tap == _last_tap and now - _last_tap_at <= 350:
						if tap["kind"] == "catalog":
							_double_click_catalog(int(tap["slot"]))
						elif tap["kind"] == "bag":
							_double_click_bag(int(tap["slot"]))
						_last_tap.clear()
					else:
						match tap["kind"]:
							"catalog": _on_item_selected(int(tap["slot"]))
							"bag": _select_bag(int(tap["slot"]))
							"equipment": _select_equipment(str(tap["slot"]))
						_last_tap = tap
						_last_tap_at = now
			_cancel_touch_drag()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		if not _touch_dragging and event.position.distance_to(_touch_origin) > 16.0:
			if Time.get_ticks_msec() - _touch_started_at < 180:
				_cancel_touch_drag()
				return
			var item_id := ""
			match _touch_source["kind"]:
				"catalog":
					var payload := _catalog_payload(int(_touch_source["slot"]))
					if payload.is_empty():
						_cancel_touch_drag()
						return
					_touch_source["slot"] = payload
					item_id = str(payload["item_id"])
				"bag":
					item_id = _session.inventory_slot_ids()[int(_touch_source["slot"])]
				"equipment":
					item_id = _session.equipment_item_id(str(_touch_source["slot"]))
			if gui_is_dragging():
				gui_cancel_drag()
			for slot in _bag_slots:
				slot.cancel_gesture()
			_touch_dragging = true
			_last_tap.clear()
			_touch_preview = _make_drag_preview(item_id)
			var offsets := InventoryFootprint.offsets(ItemCatalog.get_item(item_id))
			if offsets.size() > 1 and _touch_preview.texture != null:
				_touch_preview.custom_minimum_size = Vector2.ZERO
				_touch_preview.stretch_mode = TextureRect.STRETCH_SCALE
				InventoryGridSlot.configure_piece_texture(_touch_preview, offsets, _bag_cell_size)
			add_child(_touch_preview)
		if _touch_dragging:
			_touch_preview.position = event.position + Vector2(20, -70)
			set_input_as_handled()


func _cancel_touch_drag() -> void:
	_touch_index = -1
	_touch_source.clear()
	_touch_dragging = false
	if not _drag_highlight_data.is_empty():
		_drag_highlight_data.clear()
		_update_drag_highlights({})
	if _touch_preview != null:
		_touch_preview.queue_free()
		_touch_preview = null


func _cancel_workshop_drag() -> void:
	_cancel_touch_drag()
	_last_tap.clear()
	_touch_consumes_mouse = false
	if gui_is_dragging():
		gui_cancel_drag()
	_drag_highlight_data.clear()
	_update_drag_highlights({})
	for slot in _bag_slots:
		slot.cancel_gesture()


func _update_selection_visuals() -> void:
	var location := _selected_location()
	var kind := str(location.get("kind", ""))
	for slot in _bag_slots:
		slot.set_selected(kind == "bag" and slot.slot_index == int(location.get("slot", -1)))
	_mannequin.set_selected_slot(str(location["slot"]) if kind == "equipment" else "")
	_equip_button.disabled = kind != "bag" or _session.preferred_equipment_slot(int(location["slot"])).is_empty()
	_unequip_button.disabled = kind != "equipment" or _session.inventory_first_fit(ItemCatalog.get_item(str(location.get("item_id", "")))) < 0
	_remove_button.disabled = _session == null or not _session.developer_can_remove_item(kind, location.get("slot"))
	_unequip_all_button.disabled = _session == null or not _session.developer_can_unequip_all()
	_clear_bag_button.disabled = _session == null or not _session.developer_can_clear_bag()
	_reset_equipment_button.disabled = _session == null or not _session.developer_can_reset_equipment()
	_refresh_draft_preview()


func _show_selected_item() -> void:
	var location := _selected_location()
	if location.is_empty():
		var was_editing := not _selection.is_empty() or not _editing_instance_id.is_empty()
		_selection.clear()
		if was_editing:
			_new_template()
		else:
			_update_selection_visuals()
		return
	_updating = true
	_item_id = str(location["item_id"])
	_editing_instance_id = str(location["instance_id"])
	_quantity.value = _session.inventory_slot_quantity(int(location["slot"])) if location["kind"] == "bag" else 1
	_catalog.deselect_all()
	var instance := _session.item_instance(_editing_instance_id)
	_select_metadata(_quality_selector, instance.quality_id if instance != null else ItemMagicCatalog.RULES.default_quality_id)
	_select_metadata(_rarity_selector, instance.rarity if instance != null else ItemInstance.Rarity.COMMON)
	_updating = false
	_update_affixes(instance)
	_update_selection_visuals()


func _select_metadata(control: OptionButton, value: Variant) -> void:
	for index in range(control.item_count):
		if control.get_item_metadata(index) == value:
			control.select(index)
			return


func _on_item_selected(index: int) -> void:
	if _updating or index < 0 or index >= _catalog.item_count:
		return
	var id := str(_catalog.get_item_metadata(index))
	if id == _item_id and _selection.is_empty() and _editing_instance_id.is_empty():
		return
	_item_id = id
	_new_template()


func _new_template() -> void:
	_updating = true
	_selection.clear()
	_editing_instance_id = ""
	_catalog.deselect_all()
	for index in _catalog.item_count:
		if str(_catalog.get_item_metadata(index)) == _item_id:
			_catalog.select(index)
			_catalog.ensure_current_is_visible.call_deferred()
			break
	_quantity.value = 1
	_select_metadata(_quality_selector, ItemMagicCatalog.RULES.default_quality_id)
	_select_metadata(_rarity_selector, ItemInstance.Rarity.COMMON)
	_updating = false
	_update_affixes()
	_update_selection_visuals()


func _on_rarity_selected(_index: int) -> void:
	if not _updating:
		var draft := _draft_instance()
		_update_affixes(draft)


func _is_equipment(item: ItemDefinition) -> bool:
	return item != null and item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable


func _update_affixes(instance: ItemInstance = null) -> void:
	_updating = true
	for child in _affix_list.get_children():
		_affix_list.remove_child(child)
		child.queue_free()
	_affix_controls.clear()
	var item := _selected_item()
	var equipment := _is_equipment(item)
	_quality_selector.disabled = not equipment
	_rarity_selector.disabled = not equipment
	_quantity.editable = item != null and item.stackable and _selection.is_empty()
	for index in _quality_selector.item_count:
		var quality := ItemMagicCatalog.quality(str(_quality_selector.get_item_metadata(index)))
		_quality_selector.set_item_disabled(index, not equipment or quality == null or not quality.accepts(item))
	for index in _rarity_selector.item_count:
		var rarity_choice := ItemMagicCatalog.rarity(int(_rarity_selector.get_item_metadata(index)))
		_rarity_selector.set_item_disabled(index, not equipment or rarity_choice == null or not rarity_choice.accepts(item) or ItemMagicCatalog.compatible_affixes(item).size() < rarity_choice.minimum_affixes)
	for control in [_quality_selector, _rarity_selector]:
		if equipment and control.is_item_disabled(control.selected):
			for index in control.item_count:
				if not control.is_item_disabled(index):
					control.select(index)
					break
	var rarity := ItemMagicCatalog.rarity(int(_rarity_selector.get_selected_metadata()))
	if equipment and rarity != null and rarity.maximum_affixes > 0:
		var values := _affix_values(instance)
		for entry: ItemAffixDefinition in ItemMagicCatalog.compatible_affixes(item):
			var line := HBoxContainer.new()
			_affix_list.add_child(line)
			var toggle := CheckBox.new()
			toggle.text = entry.display_name
			toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(toggle)
			var value := SpinBox.new()
			value.min_value = mini(entry.minimum_value, entry.maximum_value)
			value.max_value = maxi(entry.minimum_value, entry.maximum_value)
			value.value = int(values.get(entry.affix_id, value.min_value))
			value.custom_minimum_size.x = 95
			line.add_child(value)
			var enabled := values.has(entry.affix_id)
			toggle.set_pressed_no_signal(enabled)
			value.editable = enabled
			_affix_controls[entry.affix_id] = {"check": toggle, "value": value, "definition": entry}
			toggle.toggled.connect(func(pressed: bool):
				value.editable = pressed
				_refresh_draft_preview())
			value.value_changed.connect(func(_number: float): _refresh_draft_preview())
	_updating = false
	_refresh_draft_preview()
	_queue_layout()


func _affix_values(instance: ItemInstance) -> Dictionary:
	var values: Dictionary = {}
	if instance == null:
		return values
	var remaining := instance.modifiers.duplicate()
	for id in instance.affix_ids:
		var entry := ItemMagicCatalog.affix(id)
		if entry == null:
			continue
		var minimum := mini(entry.minimum_value, entry.maximum_value)
		values[id] = minimum
		remaining[entry.stat_id] = int(remaining.get(entry.stat_id, 0)) - minimum
	for id in instance.affix_ids:
		var entry := ItemMagicCatalog.affix(id)
		if entry == null:
			continue
		var extra := clampi(int(remaining.get(entry.stat_id, 0)), 0, absi(entry.maximum_value - entry.minimum_value))
		values[id] += extra
		remaining[entry.stat_id] -= extra
	return values


func _draft_instance() -> ItemInstance:
	var item := _selected_item()
	if not _is_equipment(item):
		return null
	var existing := _session.item_instance(_editing_instance_id) if _session != null else null
	var draft := ItemInstance.create("draft", item) if existing == null else ItemInstance.from_dict(existing.to_dict())
	if draft == null:
		return null
	draft.quality_id = str(_quality_selector.get_selected_metadata())
	draft.rarity = int(_rarity_selector.get_selected_metadata())
	draft.affix_ids.clear()
	draft.modifiers.clear()
	var ordered_ids: Array[String] = []
	if existing != null:
		for affix_id in existing.affix_ids:
			if _affix_controls.has(affix_id):
				ordered_ids.append(affix_id)
	for affix_id in _affix_controls:
		if not ordered_ids.has(str(affix_id)):
			ordered_ids.append(str(affix_id))
	for affix_id in ordered_ids:
		var control: Dictionary = _affix_controls[affix_id]
		if not (control["check"] as CheckBox).button_pressed:
			continue
		var definition: ItemAffixDefinition = control["definition"]
		draft.affix_ids.append(str(affix_id))
		draft.modifiers[definition.stat_id] = int(draft.modifiers.get(definition.stat_id, 0)) + roundi((control["value"] as SpinBox).value)
	ItemDurabilityService.reconfigure(draft, item, draft.durability, existing == null)
	return draft


func _magic_options(item: ItemDefinition) -> Dictionary:
	var draft := _draft_instance()
	if draft == null or item == null or draft.item_id != item.item_id:
		return {}
	var options := _draft_options(draft)
	return options if draft.configured_copy(options) != null else {}


func _draft_options(draft: ItemInstance) -> Dictionary:
	return {"quality_id": draft.quality_id, "rarity": draft.rarity, "affix_ids": draft.affix_ids, "modifiers": draft.modifiers}


func _refresh_draft_preview() -> void:
	if _updating or _affix_count == null or _feedback == null:
		return
	var item := _selected_item()
	var draft := _draft_instance()
	var location := _selected_location()
	var editing := not location.is_empty()
	var candidate := draft.configured_copy(_draft_options(draft), not editing) if draft != null else null
	var valid := not _is_equipment(item) or candidate != null
	if candidate != null:
		draft = candidate
	var rarity := ItemMagicCatalog.rarity(draft.rarity) if draft != null else null
	_mode_label.text = "Новый предмет"
	if editing:
		_mode_label.text = "Редактирование экземпляра" if not _editing_instance_id.is_empty() else "Выбранный предмет"
	_new_template_button.visible = editing
	_item_icon.texture = item.icon if item != null else null
	_item_title.text = ItemMagicCatalog.display_name(item, draft)
	_item_title.modulate = ItemMagicCatalog.display_color(draft) if draft != null else Color.WHITE
	_item_description.text = item.get_description(draft) if item != null else ""
	_affix_count.visible = rarity != null
	_affix_count.text = "%d / %d–%d" % [draft.affix_ids.size(), rarity.minimum_affixes, rarity.maximum_affixes] if rarity != null else ""
	_affix_count.modulate = Color.WHITE if valid else Color(1, 0.55, 0.45)
	_roll_button.visible = rarity != null and rarity.maximum_affixes > 0
	_roll_button.disabled = rarity == null or ItemMagicCatalog.rollable_affixes(item).size() < rarity.minimum_affixes
	_add_button.visible = not editing
	_create_equip_button.visible = not editing and _is_equipment(item)
	_apply_button.visible = editing and not _editing_instance_id.is_empty()
	_apply_button.disabled = not valid or not editing or _editing_instance_id.is_empty() or location.get("instance_id", "") != _editing_instance_id
	_add_button.disabled = editing or item == null or _session == null or not valid
	_create_equip_button.disabled = editing or _session == null or not valid or not _is_equipment(item)
	if not _create_equip_button.disabled:
		_create_equip_button.disabled = _session.developer_equipment_destination(item).is_empty()
	if not _add_button.disabled and item.category != ItemDefinition.Category.CURRENCY:
		var bag := _session.inventory_slot_ids()
		var quantities: Array[int] = []
		for index in bag.size():
			quantities.append(_session.inventory_slot_quantity(index))
		_add_button.disabled = GameSession._stack_capacity(bag, quantities, item) < (int(_quantity.value) if item.stackable else 1)


func _roll_properties() -> void:
	var draft := _draft_instance()
	if draft != null and ItemMagicCatalog.roll_affixes(draft, _selected_item(), _draft_rng):
		_update_affixes(draft)


func _create_and_equip() -> void:
	_create_item(true)


func _add_item() -> void:
	_create_item(false)


func _create_item(equip: bool) -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test or not _selection.is_empty():
		return
	var item := _selected_item()
	if item == null:
		return
	var instance_id := ""
	var count := 1
	if _is_equipment(item):
		instance_id = _session.developer_create_equipment(item.item_id, _magic_options(item), equip)
		if instance_id.is_empty():
			_feedback.text = "Не удалось создать предмет"
			return
	else:
		if equip or _add_button.disabled:
			return
		count = int(_quantity.value) if item.stackable else 1
		var result := _session.developer_add_item(item.item_id, count)
		if int(result.get("received", 0)) <= 0:
			return
		count = int(result["received"])
	_feedback.text = "Добавлено: %s ×%d" % [item.display_name, count]
	loadout_changed.emit(_session)
	_refresh_locations(instance_id)


func _apply_properties() -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return
	var location := _selected_location()
	if _editing_instance_id.is_empty() or location.get("instance_id", "") != _editing_instance_id:
		return
	if not _session.developer_update_equipment(_editing_instance_id, _magic_options(_selected_item())):
		_feedback.text = "Недопустимые свойства для выбранного предмета"
		return
	_feedback.text = "Свойства изменены"
	loadout_changed.emit(_session)
	_refresh_locations(_editing_instance_id)


func _equip_selected() -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return
	var location: Dictionary = _selected_location()
	if str(location.get("kind", "")) != "bag":
		return
	var slot_id := _session.preferred_equipment_slot(int(location["slot"]))
	if not slot_id.is_empty():
		_transfer_item("bag", int(location["slot"]), "equipment", slot_id)
	else:
		_feedback.text = "Экипировка несовместима"

func _unequip_selected() -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return
	var location: Dictionary = _selected_location()
	if str(location.get("kind", "")) != "equipment":
		return
	var index: int = _session.inventory_first_fit(ItemCatalog.get_item(str(location["item_id"])))
	if index < 0 or not _session.transfer_inventory_item("equipment", str(location["slot"]), "bag", index):
		_feedback.text = "В рюкзаке нет свободного места"
		return
	loadout_changed.emit(_session)
	_refresh_locations(str(location["instance_id"]))


func _remove_selected() -> void:
	var location := _selected_location()
	if not location.is_empty():
		_transfer_item(str(location["kind"]), location["slot"], "trash", "")


func _can_drop_trash(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("kind") and data.has("slot") and _can_transfer_item(str(data["kind"]), data["slot"], "trash", "")


func _drop_trash(at: Vector2, data: Variant) -> void:
	if _can_drop_trash(at, data):
		_transfer_item(str(data["kind"]), data["slot"], "trash", "")


func _loadout_updated() -> void:
	loadout_changed.emit(_session)
	_refresh_locations()


func _unequip_all() -> void:
	if _session != null and _session.developer_unequip_all():
		_loadout_updated()


func _confirm_clear_bag() -> void:
	if _session != null and _session.developer_can_clear_bag():
		_request_confirmation("Очистить рюкзак", "Удалить все предметы из общего рюкзака, кроме защищённых?", _session.developer_clear_bag)


func _confirm_reset_equipment() -> void:
	if _session != null and _session.developer_can_reset_equipment():
		var member := _session._inventory_equipment_member()
		_request_confirmation("Сбросить экипировку", "Удалить обычные надетые предметы героя «%s» и восстановить его стартовое снаряжение? Защищённые предметы сохранятся." % member.definition.display_name, _session.developer_reset_equipment)


func _request_confirmation(caption: String, message: String, operation: Callable) -> void:
	_cancel_workshop_drag()
	_pending_operation = operation
	_pending_session = _session
	_pending_member = _session._inventory_equipment_member()
	_confirmation.title = caption
	_confirmation.dialog_text = message
	_confirmation.present()


func _cancel_operation() -> void:
	_pending_operation = Callable()
	_pending_session = null
	_pending_member = null


func _confirm_operation() -> void:
	var operation := _pending_operation
	var valid := visible and _session != null and _session == _pending_session and _session._inventory_equipment_member() == _pending_member
	_cancel_operation()
	if valid and operation.is_valid() and bool(operation.call()):
		_loadout_updated()
