class_name DeveloperInventoryDialog
extends AcceptDialog

signal loadout_changed

var _session: GameSession
var _previous_member: HeroState
var _hero_selector: HFlowContainer
var _catalog: ItemList
var _catalog_model := WorkshopItemCatalog.new()
var _catalog_search: LineEdit
var _catalog_categories: HFlowContainer
var _catalog_weapon_filter: OptionButton
var _catalog_sort: OptionButton
var _catalog_count: Label
var _catalog_category: String = WorkshopItemCatalog.ALL
var _catalog_sort_field: String = WorkshopItemCatalog.NAME
var _catalog_weapon_kind: int = WorkshopItemCatalog.WEAPON_ALL
var _catalog_filter_pending: bool = false
var _mannequin: EquipmentMannequin
var _bag_grid: GridContainer
var _bag_slots: Array[InventoryGridSlot] = []
var _workspace: BoxContainer
var _right: BoxContainer
var _constructor: VBoxContainer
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
var _selection: Dictionary = {}
var _item_id: String = ""
var _bag_cell_size: float = 42.0
var _updating: bool = false
var _layout_pending: bool = false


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
	_mannequin = EquipmentMannequin.new()
	_mannequin.custom_minimum_size = Vector2(240, 265)
	left.add_child(_mannequin)
	_mannequin.slot_selected.connect(_select_equipment)
	_mannequin.item_transferred.connect(_transfer_item)
	left.add_child(_caption("Общий рюкзак"))
	_bag_grid = GridContainer.new()
	_bag_grid.columns = 6
	_bag_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(_bag_grid)
	var actions := HFlowContainer.new()
	left.add_child(actions)
	_equip_button = _action("Надеть", _equip_selected)
	_unequip_button = _action("Снять", _unequip_selected)
	_remove_button = _action("Удалить", _remove_selected)
	for button in [_equip_button, _unequip_button, _remove_button]:
		actions.add_child(button)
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
	catalog_panel.add_child(_catalog)
	_constructor = _column(_right)
	_constructor.add_child(_caption("Предмет"))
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
	_quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	number_row.add_child(_quantity)
	_constructor.add_child(_caption("Качество"))
	_quality_selector = OptionButton.new()
	_constructor.add_child(_quality_selector)
	_constructor.add_child(_caption("Редкость"))
	_rarity_selector = OptionButton.new()
	_rarity_selector.item_selected.connect(_on_rarity_selected)
	_constructor.add_child(_rarity_selector)
	_constructor.add_child(_caption("Магические свойства"))
	_affix_list = VBoxContainer.new()
	_constructor.add_child(_affix_list)
	_add_button = _action("Добавить в рюкзак", _add_item)
	_apply_button = _action("Изменить выбранное", _apply_properties)
	_constructor.add_child(_add_button)
	_constructor.add_child(_apply_button)
	_feedback = _caption("")
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_constructor.add_child(_feedback)
	_fill_quality_choices()
	_fill_rarity_choices()
	_fill_item_choices()
	_update_affixes()
	_update_selection_visuals()
	size_changed.connect(_queue_layout)
	visibility_changed.connect(_on_visibility_changed)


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
	_bag_grid.columns = clampi(floori((hero_width + 4.0) / 46.0), 4, 10)
	_bag_cell_size = clampf(floorf((hero_width - 4.0 * (_bag_grid.columns - 1)) / _bag_grid.columns), 24.0, 40.0)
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
	_rebuild_heroes()
	_feedback.text = ""
	_refresh_locations()
	var bounds := get_parent().get_viewport().get_visible_rect().size
	popup_centered_clamped(Vector2i(bounds * 0.94), 0.96)
	_queue_layout()


func _on_visibility_changed() -> void:
	if not visible and _session != null:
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
	_catalog_weapon_filter = OptionButton.new()
	for caption in ["Всё оружие", "Одноручное", "Двуручное", "Дистанционное"]:
		_catalog_weapon_filter.add_item(caption)
	_catalog_weapon_filter.item_selected.connect(_on_catalog_weapon_filter)
	_catalog_weapon_filter.hide()
	parent.add_child(_catalog_weapon_filter)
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
	_catalog_weapon_filter.visible = category == WorkshopItemCatalog.slot_category(ItemDefinition.EquipmentSlot.WEAPON)
	_refresh_sort_choices()
	_refresh_catalog()
	_queue_layout()


func _on_catalog_weapon_filter(index: int) -> void:
	_catalog_weapon_kind = index
	_refresh_sort_choices()
	_refresh_catalog()


func _refresh_sort_choices() -> void:
	var choices := _catalog_model.sort_choices(_catalog_category, _catalog_weapon_kind)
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
	_catalog_filter_pending = false
	var items := _catalog_model.matching(_catalog_category, _catalog_weapon_kind, _catalog_search.text)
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


func _refresh_locations(preferred_id: String = "") -> void:
	if _session == null:
		return
	_selection.clear()
	var bag := _session.inventory_slot_ids()
	while _bag_slots.size() > bag.size():
		var removed: InventoryGridSlot = _bag_slots.pop_back()
		_bag_grid.remove_child(removed)
		removed.queue_free()
	while _bag_slots.size() < bag.size():
		var slot := InventoryGridSlot.new()
		_bag_grid.add_child(slot)
		slot.activated.connect(_select_bag)
		slot.double_activated.connect(_double_click_bag)
		slot.transferred.connect(_transfer_item)
		_bag_slots.append(slot)
	for index in bag.size():
		var item := ItemCatalog.get_item(bag[index])
		var instance_id := _session.inventory_instance_id(index)
		_bag_slots[index].configure(index, item, _session.inventory_slot_quantity(index), false, _bag_cell_size, _session)
		_bag_slots[index].tooltip_text = item.display_name + "\n" + item.get_description(_session.item_instance(instance_id)) if item != null else ""
		if not preferred_id.is_empty() and instance_id == preferred_id:
			_selection = {"kind": "bag", "slot": index}
	_mannequin.show_hero(_session)
	for id in EquipmentSlotRules.SLOT_IDS:
		var item := ItemCatalog.get_item(_session.equipment_item_id(id))
		var instance_id := _session.equipment_instance_id(id)
		var slot: EquipmentSlotControl = _mannequin.slots[id]
		slot.tooltip_text = item.display_name + "\n" + item.get_description(_session.item_instance(instance_id)) if item != null else str(EquipmentSlotRules.LABELS[id])
		if not preferred_id.is_empty() and instance_id == preferred_id:
			_selection = {"kind": "equipment", "slot": id}
	_show_selected_item()
	_queue_layout()


func _on_hero_selected(index: int) -> void:
	if _session == null or index < 0 or index >= _session.party.size():
		return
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


func _transfer_item(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return
	var instance_id := _session.inventory_instance_id(int(from_slot)) if from_kind == "bag" else _session.equipment_instance_id(str(from_slot))
	if not _session.transfer_inventory_item(from_kind, from_slot, to_kind, to_slot):
		return
	loadout_changed.emit()
	_refresh_locations(instance_id)


func _update_selection_visuals() -> void:
	var location := _selected_location()
	var kind := str(location.get("kind", ""))
	for slot in _bag_slots:
		slot.set_selected(kind == "bag" and slot.slot_index == int(location.get("slot", -1)))
	_mannequin.set_selected_slot(str(location["slot"]) if kind == "equipment" else "")
	_equip_button.disabled = kind != "bag" or _session.preferred_equipment_slot(int(location["slot"])).is_empty()
	_unequip_button.disabled = kind != "equipment"
	_remove_button.disabled = kind != "bag"
	_apply_button.disabled = str(location.get("instance_id", "")).is_empty()
	_add_button.disabled = not location.is_empty() or _selected_item() == null


func _show_selected_item() -> void:
	var location := _selected_location()
	if location.is_empty():
		_selection.clear()
		for i in _catalog.item_count:
			if str(_catalog.get_item_metadata(i)) == _item_id:
				_on_item_selected(i)
				return
		_update_selection_visuals()
		_update_affixes()
		return
	_updating = true
	_item_id = str(location["item_id"])
	_catalog.deselect_all()
	var instance: ItemInstance = _session.item_instance(str(location["instance_id"]))
	if instance != null:
		_select_metadata(_quality_selector, instance.quality_id)
		_select_metadata(_rarity_selector, instance.rarity)
	else:
		_select_metadata(_quality_selector, ItemMagicCatalog.RULES.default_quality_id)
		_select_metadata(_rarity_selector, ItemInstance.Rarity.COMMON)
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
	_selection.clear()
	_catalog.select(index)
	_catalog.ensure_current_is_visible.call_deferred()
	_item_id = str(_catalog.get_item_metadata(index))
	_quantity.value = 1
	_update_selection_visuals()
	_select_metadata(_quality_selector, ItemMagicCatalog.RULES.default_quality_id)
	_select_metadata(_rarity_selector, ItemInstance.Rarity.COMMON)
	_update_affixes()


func _on_rarity_selected(_index: int) -> void:
	if not _updating:
		_update_affixes()


func _update_affixes(instance: ItemInstance = null) -> void:
	for child in _affix_list.get_children():
		_affix_list.remove_child(child)
		child.queue_free()
	_affix_controls.clear()
	_queue_layout()
	var item: ItemDefinition = _selected_item()
	_item_icon.texture = item.icon if item != null else null
	_item_title.text = ItemMagicCatalog.display_name(item, instance)
	_item_title.modulate = ItemMagicCatalog.display_color(instance) if instance != null else Color.WHITE
	_item_description.text = item.get_description(instance) if item != null else ""
	var equipment: bool = item != null and item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable
	_quality_selector.disabled = not equipment
	_rarity_selector.disabled = not equipment
	_quantity.editable = item != null and item.stackable and _selection.is_empty()
	if not equipment:
		return
	var rarity: ItemRarityDefinition = ItemMagicCatalog.rarity(int(_rarity_selector.get_selected_metadata()))
	if rarity == null or rarity.maximum_affixes == 0:
		return
	for entry in ItemMagicCatalog.RULES.affixes:
		if entry == null or not entry.accepts(item) or not ItemMagicCatalog.modifier_is_valid(item, entry.stat_id):
			continue
		var line := HBoxContainer.new()
		_affix_list.add_child(line)
		var toggle := CheckBox.new()
		toggle.text = entry.display_name
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(toggle)
		var value := SpinBox.new()
		value.min_value = mini(entry.minimum_value, entry.maximum_value)
		value.max_value = maxi(entry.minimum_value, entry.maximum_value)
		value.value = value.min_value
		value.custom_minimum_size.x = 95
		line.add_child(value)
		_affix_controls[entry.affix_id] = {"check": toggle, "value": value, "definition": entry}
		if instance != null and instance.affix_ids.has(entry.affix_id):
			toggle.button_pressed = true
			value.value = int(instance.modifiers.get(entry.stat_id, value.value))


func _magic_options(item: ItemDefinition) -> Dictionary:
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable:
		return {}
	var quality_id: String = str(_quality_selector.get_selected_metadata())
	var quality: ItemQualityDefinition = ItemMagicCatalog.quality(quality_id)
	var rarity: ItemRarityDefinition = ItemMagicCatalog.rarity(int(_rarity_selector.get_selected_metadata()))
	if quality == null or not quality.accepts(item) or rarity == null or not rarity.accepts(item):
		return {}
	var affixes: Array[String] = []
	var modifiers: Dictionary = {}
	for affix_id in _affix_controls:
		var control: Dictionary = _affix_controls[affix_id]
		if not (control["check"] as CheckBox).button_pressed:
			continue
		var definition: ItemAffixDefinition = control["definition"]
		var number: int = roundi((control["value"] as SpinBox).value)
		affixes.append(str(affix_id))
		modifiers[definition.stat_id] = int(modifiers.get(definition.stat_id, 0)) + number
	if affixes.size() < rarity.minimum_affixes or affixes.size() > rarity.maximum_affixes:
		_feedback.text = "Для этой редкости нужно свойств: %d–%d" % [rarity.minimum_affixes, rarity.maximum_affixes]
		return {}
	return {"quality_id": quality_id, "rarity": rarity.tier, "affix_ids": affixes, "modifiers": modifiers}


func _apply_magic(instance: ItemInstance, item: ItemDefinition, options: Dictionary) -> bool:
	if instance == null or options.is_empty():
		return false
	var saved: Dictionary = instance.to_dict()
	saved["quality_id"] = options["quality_id"]
	saved["rarity"] = options["rarity"]
	saved["affix_ids"] = options["affix_ids"]
	saved["modifiers"] = options["modifiers"]
	if ItemInstance.from_dict(saved) == null:
		_feedback.text = "Недопустимые свойства для выбранного предмета"
		return false
	instance.quality_id = str(options["quality_id"])
	instance.rarity = int(options["rarity"])
	instance.affix_ids.assign(options["affix_ids"])
	instance.modifiers = options["modifiers"].duplicate(true)
	if item.equipment_slot == ItemDefinition.EquipmentSlot.SHIELD:
		instance.durability = maxi(instance.stat("max_durability"), instance.stat("defense_bonus"))
		_session.developer_refresh_shield(instance.instance_id)
	return true


func _add_item() -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return
	var item: ItemDefinition = _selected_item()
	if item == null or not _selected_location().is_empty():
		return
	var options: Dictionary = _magic_options(item) if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable else {}
	if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable and options.is_empty():
		return
	var count: int = 1 if not item.stackable else int(_quantity.value)
	var result: Dictionary = _session.developer_add_item(item.item_id, count)
	if int(result.get("received", 0)) <= 0:
		_feedback.text = "Нет свободного места в рюкзаке"
		return
	var instance_id: String = ""
	if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
		var ids: Array = result.get("instances", [])
		if ids.is_empty():
			return
		instance_id = str(ids[0])
		if not _apply_magic(_session.item_instance(instance_id), item, options):
			return
		for member in _session.party:
			member._recalculate_equipment_stats()
	_feedback.text = "Добавлено: %s ×%d" % [item.display_name, int(result["received"])]
	loadout_changed.emit()
	_refresh_locations(instance_id)


func _apply_properties() -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return
	var location: Dictionary = _selected_location()
	var instance: ItemInstance = _session.item_instance(str(location.get("instance_id", "")))
	if instance == null or instance.item_id != _item_id:
		_feedback.text = "Выберите снаряжение"
		return
	var item: ItemDefinition = ItemCatalog.get_item(instance.item_id)
	var options: Dictionary = _magic_options(item)
	if options.is_empty() or not _apply_magic(instance, item, options):
		return
	for member in _session.party:
		member._recalculate_equipment_stats()
	_feedback.text = "Свойства изменены"
	loadout_changed.emit()
	_refresh_locations(instance.instance_id)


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
	var index: int = _session.inventory_slot_ids().find("")
	if index < 0 or not _session.transfer_inventory_item("equipment", str(location["slot"]), "bag", index):
		_feedback.text = "В рюкзаке нет свободного места"
		return
	loadout_changed.emit()
	_refresh_locations(str(location["instance_id"]))


func _remove_selected() -> void:
	if not DeveloperMode.is_enabled() or _session == null or not _session.is_editor_test:
		return
	var location: Dictionary = _selected_location()
	if str(location.get("kind", "")) != "bag":
		_feedback.text = "Сначала снимите предмет"
		return
	if not _session.developer_remove_bag_slot(int(location["slot"])):
		_feedback.text = "Не удалось удалить предмет"
		return
	loadout_changed.emit()
	_refresh_locations()
