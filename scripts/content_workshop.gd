class_name ContentWorkshop
extends Control

signal back_requested

const BACKGROUND := Color("0c1625")
const PANEL_COLOR := Color("142337")
const BORDER_COLOR := Color("8b6940")
const TEXT_COLOR := Color("e8dcc5")
const SECONDARY_COLOR := Color("a5b0bc")
const ACCENT_COLOR := Color("e1b779")
const LIST_WIDTH := 276.0
const DETAIL_MIN_WIDTH := 420.0

const CATEGORY_NAMES := {
	ContentCatalog.HERO: "Герои",
	ContentCatalog.MONSTER: "Противники",
	ContentCatalog.ITEM: "Предметы",
	ContentCatalog.ABILITY: "Способности",
	ContentCatalog.EFFECT: "Эффекты"
}

var _category: String = ContentCatalog.HERO
var _entries: Array[Dictionary] = []
var _selected_id: String = ""
var _filter_keys: Array[String] = []
var _category_picker: OptionButton
var _filter_picker: OptionButton
var _sort_picker: OptionButton
var _search: LineEdit
var _count: Label
var _list: ItemList
var _detail_items: VBoxContainer
var _detail_scroll: ScrollContainer
var _split: BoxContainer
var _filters: BoxContainer
var _list_panel: PanelContainer
var _detail_panel: PanelContainer
var _editing_resource: Resource
var _pending_edits: Dictionary = {}
var _prepared_edit: Dictionary = {}
var _edit_preview: Label
var _save_button: Button
var _edit_actions: BoxContainer
var _property_rows: Array[BoxContainer] = []
var _discard_dialog: GameConfirmationDialog
var _pending_navigation: Callable
var _current_detail_category: String
var _current_detail_id: String
var _current_subresource_title: String
var _ability_preview: AbilityDefinition
var _preview_description: Label
var _preview_mechanics: Label
var _preview_outcome: Label
var _preview_owner: OptionButton
var _preview_target: OptionButton
var _preview_health: SpinBox
var _preview_owners: Array[Dictionary] = []
var _preview_targets: Array[Dictionary] = []
var _tools_bar: BoxContainer
var _tools_status: Label
var _audit_issues: Array[Dictionary] = []


func _ready() -> void:
	if not DeveloperMode.is_enabled():
		back_requested.emit()
		return
	_build_ui()
	_discard_dialog = GameConfirmationDialog.new()
	_discard_dialog.title = "Несохранённые изменения"
	_discard_dialog.dialog_text = "Отменить несохранённые изменения?"
	_discard_dialog.confirmed.connect(_confirm_navigation)
	add_child(_discard_dialog)
	_set_category(ContentCatalog.HERO)
	resized.connect(_update_layout)
	_update_layout()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_left", 16)
	margins.add_theme_constant_override("margin_right", 16)
	margins.add_theme_constant_override("margin_top", 12)
	margins.add_theme_constant_override("margin_bottom", 12)
	add_child(margins)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margins.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)
	var back := Button.new()
	back.name = "BackButton"
	back.text = "Назад"
	back.custom_minimum_size = Vector2(92, 40)
	back.pressed.connect(_leave_workshop)
	header.add_child(back)
	var title := _label("Мастерская контента", 24, ACCENT_COLOR)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_count = _label("", 15, SECONDARY_COLOR)
	header.add_child(_count)

	_tools_bar = BoxContainer.new()
	_tools_bar.name = "ContentTools"
	_tools_bar.add_theme_constant_override("separation", 10)
	root.add_child(_tools_bar)
	var audit_button := Button.new()
	audit_button.name = "AuditButton"
	audit_button.text = "Проверить данные"
	audit_button.pressed.connect(_show_audit)
	_tools_bar.add_child(audit_button)
	var export_button := Button.new()
	export_button.name = "ExportButton"
	export_button.text = "Экспорт CSV"
	export_button.pressed.connect(_export_csv)
	_tools_bar.add_child(export_button)
	_tools_status = _label("", 14, SECONDARY_COLOR)
	_tools_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tools_bar.add_child(_tools_status)

	_filters = BoxContainer.new()
	_filters.add_theme_constant_override("separation", 8)
	root.add_child(_filters)
	_category_picker = OptionButton.new()
	_category_picker.name = "CategoryFilter"
	_category_picker.custom_minimum_size.x = 160
	for category in ContentCatalog.categories():
		_category_picker.add_item(CATEGORY_NAMES[category])
	_category_picker.item_selected.connect(func(index: int) -> void: _set_category(ContentCatalog.categories()[index]))
	_filters.add_child(_category_picker)
	_filter_picker = OptionButton.new()
	_filter_picker.name = "TypeFilter"
	_filter_picker.custom_minimum_size.x = 155
	_filter_picker.item_selected.connect(func(_index: int) -> void: _refresh_entries())
	_filters.add_child(_filter_picker)
	_sort_picker = OptionButton.new()
	_sort_picker.name = "SortFilter"
	_sort_picker.add_item("По названию")
	_sort_picker.add_item("По ID")
	_sort_picker.item_selected.connect(func(_index: int) -> void: _refresh_entries())
	_filters.add_child(_sort_picker)
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = "Поиск"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_value: String) -> void: _refresh_entries())
	_filters.add_child(_search)

	_split = BoxContainer.new()
	_split.name = "ContentSplit"
	_split.add_theme_constant_override("separation", 12)
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_split)

	_list_panel = _panel()
	_list_panel.name = "ListPanel"
	_list_panel.custom_minimum_size.x = LIST_WIDTH
	_split.add_child(_list_panel)
	var list_margins := _inner_margins()
	_list_panel.add_child(list_margins)
	_list = ItemList.new()
	_list.name = "Records"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.fixed_icon_size = Vector2i(44, 44)
	_list.icon_mode = ItemList.ICON_MODE_LEFT
	_list.select_mode = ItemList.SELECT_SINGLE
	_list.item_selected.connect(_on_entry_selected)
	list_margins.add_child(_list)

	_detail_panel = _panel()
	_detail_panel.name = "DetailPanel"
	_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_detail_panel)
	var detail_margins := _inner_margins()
	_detail_panel.add_child(detail_margins)
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.name = "DetailsScroll"
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_margins.add_child(_detail_scroll)
	_detail_items = VBoxContainer.new()
	_detail_items.name = "Details"
	_detail_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_items.add_theme_constant_override("separation", 12)
	_detail_scroll.add_child(_detail_items)


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _inner_margins() -> MarginContainer:
	var margins := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 12)
	return margins


func _label(value: String, font_size: int = 16, color: Color = TEXT_COLOR) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _update_layout() -> void:
	if _split == null:
		return
	var narrow := size.x - 32.0 < LIST_WIDTH + DETAIL_MIN_WIDTH + 12.0
	_split.vertical = narrow
	_filters.vertical = narrow
	_tools_bar.vertical = narrow
	_list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_SHRINK_BEGIN
	_list_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if narrow else Control.SIZE_EXPAND_FILL
	_list_panel.custom_minimum_size = Vector2(0, 170) if narrow else Vector2(LIST_WIDTH, 0)
	for row in _property_rows:
		if is_instance_valid(row):
			row.vertical = narrow
	if _edit_actions != null and is_instance_valid(_edit_actions):
		_edit_actions.vertical = narrow


func _show_audit() -> void:
	if not _request_navigation(_show_audit):
		return
	_audit_issues = ContentWorkshopAudit.scan()
	_clear_detail()
	var errors := 0
	var warnings := 0
	for issue in _audit_issues:
		if issue["severity"] == ContentWorkshopAudit.ERROR:
			errors += 1
		else:
			warnings += 1
	_tools_status.text = "Ошибок: %d · Предупреждений: %d" % [errors, warnings]
	_add_section("Проверка игровых ресурсов")
	_detail_items.add_child(_label(_tools_status.text, 16, ACCENT_COLOR if errors == 0 else Color("dc8677")))
	if _audit_issues.is_empty():
		_detail_items.add_child(_label("Ошибок и предупреждений нет", 15))
	for issue in _audit_issues:
		var label_text := "%s · %s/%s · %s: %s" % [
			"Ошибка" if issue["severity"] == ContentWorkshopAudit.ERROR else "Предупреждение",
			issue["category"], issue["id"], issue["field"], issue["message"]
		]
		var button := Button.new()
		button.text = label_text
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(_show_detail.bind(str(issue["category"]), str(issue["id"])))
		_detail_items.add_child(button)


func _export_csv() -> void:
	if not _pending_edits.is_empty():
		_tools_status.text = "Есть несохранённые изменения"
		return
	var result := ContentWorkshopExport.export_csv()
	_tools_status.text = "CSV: %s · строк: %d" % [result["path"], result["rows"]] if result.get("ok", false) else str(result.get("error", "Ошибка экспорта"))


func _leave_workshop() -> void:
	if _request_navigation(func() -> void: back_requested.emit()):
		back_requested.emit()


func _request_navigation(action: Callable) -> bool:
	if _pending_edits.is_empty():
		return true
	_pending_navigation = action
	_discard_dialog.present()
	return false


func _confirm_navigation() -> void:
	_pending_edits.clear()
	_prepared_edit.clear()
	if _pending_navigation.is_valid():
		_pending_navigation.call()
	_pending_navigation = Callable()


func _set_category(category: String) -> void:
	if not ContentCatalog.categories().has(category):
		return
	if _category != category and not _request_navigation(func() -> void: _set_category(category)):
		_category_picker.select(ContentCatalog.categories().find(_category))
		return
	_category = category
	_category_picker.select(ContentCatalog.categories().find(category))
	_selected_id = ""
	_filter_picker.clear()
	_filter_keys.clear()
	for option in ContentWorkshopIndex.filters(category):
		_filter_picker.add_item(str(option["name"]))
		_filter_keys.append(str(option["key"]))
	_filter_picker.select(0)
	_search.clear()
	_refresh_entries()


func _refresh_entries() -> void:
	var filter_key := _filter_keys[_filter_picker.selected] if _filter_picker.selected >= 0 and _filter_picker.selected < _filter_keys.size() else ""
	_entries = ContentWorkshopIndex.entries(_category, _search.text, filter_key, _sort_picker.selected == 1)
	_list.clear()
	var selected_index := -1
	for index in _entries.size():
		var entry: Dictionary = _entries[index]
		var title := str(entry["name"])
		_list.add_item(title, entry["icon"])
		if entry["id"] == _selected_id:
			selected_index = index
	_count.text = str(_entries.size())
	if _entries.is_empty():
		_selected_id = ""
		_clear_detail()
		return
	if selected_index < 0:
		selected_index = 0
	_list.select(selected_index)
	_on_entry_selected(selected_index)


func _on_entry_selected(index: int) -> void:
	if index < 0 or index >= _entries.size():
		return
	var entry: Dictionary = _entries[index]
	if str(entry["id"]) != _selected_id and not _request_navigation(func() -> void: _on_entry_selected(index)):
		for previous in _entries.size():
			if str(_entries[previous]["id"]) == _selected_id:
				_list.select(previous)
				break
		return
	_selected_id = str(entry["id"])
	_show_detail(_category, _selected_id, entry["resource"])


func _clear_detail() -> void:
	_editing_resource = null
	_pending_edits.clear()
	_prepared_edit.clear()
	_edit_preview = null
	_save_button = null
	_edit_actions = null
	_ability_preview = null
	_preview_description = null
	_preview_mechanics = null
	_preview_outcome = null
	_preview_owner = null
	_preview_target = null
	_preview_health = null
	_preview_owners.clear()
	_preview_targets.clear()
	_property_rows.clear()
	for child in _detail_items.get_children():
		_detail_items.remove_child(child)
		child.queue_free()
	_detail_scroll.scroll_vertical = 0


func _show_detail(category: String, resource_id: String, resource: Resource = null) -> void:
	if not _request_navigation(func() -> void: _show_detail(category, resource_id, resource)):
		return
	_clear_detail()
	if resource == null:
		resource = ContentCatalog.get_resource(category, resource_id)
	if resource == null:
		return
	if category != _category or resource_id != _selected_id:
		var return_button := Button.new()
		return_button.text = "К выбранной записи"
		return_button.pressed.connect(_on_entry_selected.bind(_list.get_selected_items()[0]))
		_detail_items.add_child(return_button)
	_current_detail_category = category
	_current_detail_id = resource_id
	_current_subresource_title = ""
	_add_resource_header(category, resource_id, resource)
	if category == ContentCatalog.HERO or category == ContentCatalog.MONSTER:
		_add_abilities(category, resource_id, resource)
	elif category == ContentCatalog.ABILITY:
		_add_ability_effects(resource as AbilityDefinition)
	if category == ContentCatalog.ABILITY:
		_add_ability_preview(resource as AbilityDefinition)
	elif category == ContentCatalog.EFFECT:
		var separator := resource_id.rfind(ContentCatalog.EFFECT_SEPARATOR)
		if separator >= 0:
			_add_ability_preview(ContentCatalog.get_resource(ContentCatalog.ABILITY, resource_id.substr(0, separator)) as AbilityDefinition)
	_add_section("Параметры")
	_editing_resource = resource
	_add_properties(_detail_items, resource)
	_add_edit_actions()


func _add_resource_header(category: String, resource_id: String, resource: Resource) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_detail_items.add_child(row)
	var icon := ContentWorkshopIndex.icon_for(category, resource_id, resource)
	if icon != null:
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(104, 104)
		portrait.texture = icon
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(portrait)
	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_column)
	text_column.add_child(_label(ContentWorkshopIndex.display_name(category, resource_id, resource), 23, ACCENT_COLOR))
	text_column.add_child(_label(resource_id, 13, SECONDARY_COLOR))
	if category == ContentCatalog.ITEM:
		var description := (resource as ItemDefinition).get_description()
		if not description.is_empty():
			_detail_items.add_child(_label(description))


func _add_section(title: String) -> void:
	var header := _label(title, 19, ACCENT_COLOR)
	_detail_items.add_child(header)
	var divider := HSeparator.new()
	_detail_items.add_child(divider)


func _add_properties(container: VBoxContainer, resource: Resource) -> void:
	var editable: Dictionary = {}
	if resource == _editing_resource and ContentWorkshopStore.can_edit(resource):
		for field in ContentWorkshopStore.fields(resource):
			editable[field["key"]] = field
	for entry in ContentWorkshopIndex.exported_properties(resource):
		var name := str(entry["name"])
		var value: Variant = entry["value"]
		var property_row := BoxContainer.new()
		property_row.vertical = _split.vertical
		property_row.add_theme_constant_override("separation", 10)
		_property_rows.append(property_row)
		container.add_child(property_row)
		var key := _label(name, 14, SECONDARY_COLOR)
		key.custom_minimum_size.x = 0 if property_row.vertical else 150
		property_row.add_child(key)
		if editable.has(name):
			_add_property_editor(property_row, editable[name])
		else:
			var displayed := _label(ContentWorkshopIndex.value_text(entry), 14)
			displayed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			property_row.add_child(displayed)
		if value is Resource:
			_add_subresource_button(property_row, name, value)
		elif value is Array:
			for index in value.size():
				if value[index] is Resource:
					_add_subresource_button(container, "%s[%d]" % [name, index], value[index])
		if value is Dictionary:
			for field_key in editable:
				if not str(field_key).begins_with(name + "."):
					continue
				var field: Dictionary = editable[field_key]
				var dict_row := BoxContainer.new()
				dict_row.vertical = _split.vertical
				_property_rows.append(dict_row)
				container.add_child(dict_row)
				var dict_label := _label(str(field["name"]), 14, SECONDARY_COLOR)
				dict_label.custom_minimum_size.x = 0 if dict_row.vertical else 150
				dict_row.add_child(dict_label)
				_add_property_editor(dict_row, field)


func _add_subresource_button(container: Control, title: String, resource: Resource) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(_show_subresource.bind(title, resource))
	container.add_child(button)


func _show_subresource(title: String, resource: Resource) -> void:
	if not _request_navigation(func() -> void: _show_subresource(title, resource)):
		return
	_clear_detail()
	_current_detail_category = ""
	_current_detail_id = ""
	_current_subresource_title = title
	var back := Button.new()
	back.text = "К выбранной записи"
	back.pressed.connect(_on_entry_selected.bind(_list.get_selected_items()[0]))
	_detail_items.add_child(back)
	_detail_items.add_child(_label(title, 23, ACCENT_COLOR))
	var source_path := ContentWorkshopStore.source_path(resource)
	if source_path.begins_with("res://abilities/"):
		_add_ability_preview(ResourceLoader.load(source_path) as AbilityDefinition)
	_add_section("Параметры")
	_editing_resource = resource
	_add_properties(_detail_items, resource)
	_add_edit_actions()


func _add_abilities(owner_category: String, owner_id: String, owner: Resource) -> void:
	_add_section("Способности")
	for ability_id in ContentCatalog.ability_ids_for(owner_category, owner_id):
		var ability := ContentCatalog.get_resource(ContentCatalog.ABILITY, ability_id) as AbilityDefinition
		if ability == null:
			_detail_items.add_child(_label(ability_id, 15, SECONDARY_COLOR))
			continue
		var card := _panel()
		card.name = "AbilityCard_" + ability_id
		_detail_items.add_child(card)
		var margins := _inner_margins()
		card.add_child(margins)
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 7)
		margins.add_child(body)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		body.add_child(top)
		if ability.icon != null:
			var icon := TextureRect.new()
			icon.texture = ability.icon
			icon.custom_minimum_size = Vector2(40, 40)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			top.add_child(icon)
		var title := _label(ability.display_name, 17, ACCENT_COLOR)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		var is_locked := owner is HeroDefinition and (owner as HeroDefinition).is_personal_ability_locked(ability_id)
		var details_button := Button.new()
		details_button.text = "Параметры"
		details_button.pressed.connect(_show_detail.bind(ContentCatalog.ABILITY, ability_id, ability))
		top.add_child(details_button)
		if is_locked:
			body.add_child(_label("Закрыта", 13, SECONDARY_COLOR))
		var description := ability.get_description()
		if not description.is_empty():
			body.add_child(_label(description, 14))


func _add_ability_effects(ability: AbilityDefinition) -> void:
	_add_section("Эффекты")
	for index in ability.effects.size():
		var effect := ability.effects[index]
		if effect == null:
			continue
		var effect_id := ContentCatalog.effect_id(ability.ability_id, index)
		var open_effect := Button.new()
		open_effect.text = "%d · %s" % [index + 1, AbilityEffectDefinition.Kind.keys()[effect.kind]]
		open_effect.pressed.connect(_show_detail.bind(ContentCatalog.EFFECT, effect_id, effect))
		_detail_items.add_child(open_effect)


func _add_property_editor(row: BoxContainer, field: Dictionary) -> void:
	var kind := int(field["type"])
	var key := str(field["key"])
	if int(field["hint"]) == PROPERTY_HINT_ENUM and kind == TYPE_INT:
		var control := OptionButton.new()
		var values := ContentWorkshopStore.enum_values(field)
		var names := str(field["hint_string"]).split(",")
		var selected := -1
		for index in values.size():
			control.add_item(names[index].get_slice(":", 0), values[index])
			if values[index] == int(field["value"]):
				selected = index
		if selected >= 0:
			control.select(selected)
		control.item_selected.connect(func(index: int) -> void: _on_edit_changed(key, control.get_item_id(index), field["value"]))
		row.add_child(control)
	elif kind == TYPE_BOOL:
		var control := CheckBox.new()
		control.button_pressed = bool(field["value"])
		control.toggled.connect(func(value: bool) -> void: _on_edit_changed(key, value, field["value"]))
		row.add_child(control)
	elif kind == TYPE_INT or kind == TYPE_FLOAT:
		var control := SpinBox.new()
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control.custom_minimum_size.x = 110
		control.step = 1.0 if kind == TYPE_INT else 0.01
		control.allow_greater = true
		control.allow_lesser = true
		if int(field["hint"]) == PROPERTY_HINT_RANGE:
			var tokens := str(field["hint_string"]).split(",")
			if tokens.size() >= 2:
				control.min_value = tokens[0].to_float()
				control.max_value = tokens[1].to_float()
				control.allow_lesser = tokens.has("or_less")
				control.allow_greater = tokens.has("or_greater")
		control.value = float(field["value"])
		control.value_changed.connect(func(value: float) -> void:
			_on_edit_changed(key, int(value) if kind == TYPE_INT else value, field["value"])
		)
		row.add_child(control)
	elif kind == TYPE_STRING:
		var value := str(field["value"])
		if int(field["hint"]) == PROPERTY_HINT_MULTILINE_TEXT:
			var control := TextEdit.new()
			control.custom_minimum_size = Vector2(220, 92)
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			control.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			control.text = value
			control.text_changed.connect(func() -> void: _on_edit_changed(key, control.text, field["value"]))
			row.add_child(control)
		else:
			var control := LineEdit.new()
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			control.text = value
			control.text_changed.connect(func(text: String) -> void: _on_edit_changed(key, text, field["value"]))
			row.add_child(control)


func _on_edit_changed(key: String, value: Variant, original: Variant) -> void:
	if value == original:
		_pending_edits.erase(key)
	else:
		_pending_edits[key] = value
	_prepared_edit.clear()
	if _save_button != null:
		_save_button.disabled = true
	if _edit_preview != null:
		_edit_preview.text = "Изменений нет" if _pending_edits.is_empty() else "%d изменений" % _pending_edits.size()
	_refresh_ability_preview()



func _add_ability_preview(ability: AbilityDefinition) -> void:
	if ability == null:
		return
	_ability_preview = ability
	_add_section("Описание и расчёт")
	_detail_items.add_child(_label("Механика", 16, ACCENT_COLOR))
	_preview_mechanics = _label("", 14)
	_detail_items.add_child(_preview_mechanics)
	_detail_items.add_child(_label("Описание", 16, ACCENT_COLOR))
	_preview_description = _label("", 14, SECONDARY_COLOR)
	_detail_items.add_child(_preview_description)
	var selectors := BoxContainer.new()
	selectors.vertical = _split.vertical
	selectors.add_theme_constant_override("separation", 8)
	_property_rows.append(selectors)
	_detail_items.add_child(selectors)
	_preview_owners = ContentAbilityPreview.owners_for(ability.ability_id)
	_preview_owner = OptionButton.new()
	_preview_owner.name = "PreviewOwner"
	_preview_owner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for owner in _preview_owners:
		_preview_owner.add_item(str(owner["name"]))
	_preview_owner.item_selected.connect(func(_index: int) -> void: _refresh_preview_targets())
	selectors.add_child(_preview_owner)
	_preview_target = OptionButton.new()
	_preview_target.name = "PreviewTarget"
	_preview_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_target.item_selected.connect(func(_index: int) -> void: _refresh_preview_target_health())
	selectors.add_child(_preview_target)
	var health_row := HBoxContainer.new()
	health_row.add_theme_constant_override("separation", 8)
	_detail_items.add_child(health_row)
	health_row.add_child(_label("HP цели", 14, SECONDARY_COLOR))
	_preview_health = SpinBox.new()
	_preview_health.name = "PreviewTargetHP"
	_preview_health.min_value = 1
	_preview_health.max_value = 1
	_preview_health.step = 1
	_preview_health.rounded = true
	_preview_health.value_changed.connect(func(_value: float) -> void: _refresh_ability_preview())
	health_row.add_child(_preview_health)
	_preview_outcome = _label("", 14, ACCENT_COLOR)
	_detail_items.add_child(_preview_outcome)
	_refresh_preview_targets()


func _refresh_preview_targets() -> void:
	if _preview_target == null:
		return
	_preview_targets.clear()
	_preview_target.clear()
	if _preview_owner.selected >= 0 and _preview_owner.selected < _preview_owners.size():
		var owner: Dictionary = _preview_owners[_preview_owner.selected]
		var friendly := _ability_preview.target != AbilityDefinition.Target.ENEMY
		var target_category := str(owner["category"]) if friendly else (ContentCatalog.MONSTER if str(owner["category"]) == ContentCatalog.HERO else ContentCatalog.HERO)
		for resource_id in ContentCatalog.list_ids(target_category):
			var resource := ContentCatalog.get_resource(target_category, resource_id)
			_preview_targets.append({"category": target_category, "id": resource_id})
			_preview_target.add_item(ContentWorkshopIndex.display_name(target_category, resource_id, resource))
	_refresh_preview_target_health()


func _refresh_preview_target_health() -> void:
	if _preview_health == null:
		return
	var target := _preview_participant(_preview_target, _preview_targets)
	if _ability_preview.target == AbilityDefinition.Target.SELF:
		target = _preview_participant(_preview_owner, _preview_owners)
	_preview_health.set_block_signals(true)
	_preview_health.max_value = maxi(target.max_health, 1) if target != null else 1
	_preview_health.value = _preview_health.max_value
	_preview_health.set_block_signals(false)
	_refresh_ability_preview()


func _preview_participant(picker: OptionButton, options: Array[Dictionary]) -> BattleParticipant:
	if picker == null or picker.selected < 0 or picker.selected >= options.size():
		return null
	var option: Dictionary = options[picker.selected]
	return ContentAbilityPreview.participant(str(option["category"]), str(option["id"]))


func _refresh_ability_preview() -> void:
	if _ability_preview == null or _preview_mechanics == null:
		return
	var ability := ContentAbilityPreview.draft(_ability_preview, _editing_resource, _pending_edits)
	if ability == null:
		return
	var actor := _preview_participant(_preview_owner, _preview_owners)
	var target := actor if _ability_preview.target == AbilityDefinition.Target.SELF else _preview_participant(_preview_target, _preview_targets)
	if target != null and _preview_health != null:
		target.health = clampi(roundi(_preview_health.value), 1, target.max_health)
	_preview_description.text = ContentAbilityPreview.description(ability, actor)
	_preview_description.visible = not _preview_description.text.is_empty()
	_preview_mechanics.text = ability.get_mechanics_description()
	_preview_outcome.text = "\n".join(ContentAbilityPreview.outcome(ability, actor, target))
	_preview_outcome.visible = not _preview_outcome.text.is_empty()

func _add_edit_actions() -> void:
	if not ContentWorkshopStore.can_edit(_editing_resource):
		return
	_edit_actions = BoxContainer.new()
	_edit_actions.vertical = _split.vertical
	var actions := _edit_actions
	_detail_items.add_child(actions)
	var check := Button.new()
	check.text = "Проверить изменения"
	check.pressed.connect(_prepare_changes)
	actions.add_child(check)
	_save_button = Button.new()
	_save_button.text = "Сохранить в .tres"
	_save_button.disabled = true
	_save_button.pressed.connect(_save_changes)
	actions.add_child(_save_button)
	_edit_preview = _label("Изменений нет", 14, SECONDARY_COLOR)
	_detail_items.add_child(_edit_preview)


func _prepare_changes() -> void:
	_prepared_edit = ContentWorkshopStore.preview(_editing_resource, _pending_edits)
	_save_button.disabled = not _prepared_edit.get("ok", false)
	if not _prepared_edit.get("ok", false):
		_edit_preview.text = str(_prepared_edit.get("error", "Ошибка проверки"))
		return
	var lines: Array[String] = []
	for change in _prepared_edit["changes"]:
		lines.append("%s: %s → %s" % [change["key"], change["before"], change["after"]])
	_edit_preview.text = "\n".join(lines) + "\n" + str(_prepared_edit["path"])


func _save_changes() -> void:
	var result := ContentWorkshopStore.save(_editing_resource, _prepared_edit)
	if not result.get("ok", false):
		_save_button.disabled = true
		_edit_preview.text = str(result.get("error", "Ошибка сохранения"))
		return
	var path := str(result["path"])
	var edited := _editing_resource
	var category := _current_detail_category
	var resource_id := _current_detail_id
	var subresource_title := _current_subresource_title
	var previous_scroll := _detail_scroll.scroll_vertical
	_pending_edits.clear()
	_prepared_edit.clear()
	if not subresource_title.is_empty():
		_show_subresource(subresource_title, edited)
	else:
		_show_detail(category, resource_id, edited)
	if _edit_preview != null:
		_edit_preview.text = "Сохранено: " + path
	_detail_scroll.set_deferred("scroll_vertical", previous_scroll)
	for index in _entries.size():
		var entry: Dictionary = _entries[index]
		if entry["resource"] == edited:
			_list.set_item_text(index, ContentWorkshopIndex.display_name(_category, str(entry["id"]), edited))
