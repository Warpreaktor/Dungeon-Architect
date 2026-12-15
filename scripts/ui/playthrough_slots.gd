class_name PlaythroughSlots
extends MarginContainer

signal slot_chosen(slot_id: int, token: String)
signal slot_deleted(slot_id: int, token: String)
signal back_requested

var _title: Label
var _scroll: ScrollContainer
var _list: GridContainer
var _back: Button
var _records: Button
var _error: Label
var _confirm: GameConfirmationDialog
var _entries: Array[Dictionary] = []
var _cards: Array[Button] = []
var _continue_buttons: Dictionary = {}
var _menus: Dictionary = {}
var _new_card: Button
var _selected_slot := 0
var _selection_by_category: Dictionary = {}
var _category := ""
var _pending: Dictionary = {}


func _ready() -> void:
	for edge in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + edge, 16)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	_title = _label("", 26, Color("f1d5a1"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", DISPLAY_FONT)
	_title.add_theme_color_override("font_outline_color", Color("15191f"))
	_title.add_theme_constant_override("outline_size", 4)
	column.add_child(_title)
	var ornament_texture := _artwork_texture(HEADER_ORNAMENT_PATH)
	if ornament_texture != null:
		var ornament := TextureRect.new()
		ornament.name = "HeaderOrnament"
		ornament.texture = ornament_texture
		ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ornament.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ornament.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ornament.custom_minimum_size.y = 24.0
		column.add_child(ornament)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_list = GridContainer.new()
	_list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_list.add_theme_constant_override("h_separation", CARD_GAP)
	_list.add_theme_constant_override("v_separation", CARD_GAP)
	_scroll.add_child(_list)
	_scroll.resized.connect(_layout_gallery)
	_error = _label("", 16, Color("f1a08a"))
	_error.hide()
	column.add_child(_error)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(actions)
	_back = StoneMenuButton.adventure_action("Назад")
	_back.pressed.connect(func() -> void:
		if _pending.is_empty():
			back_requested.emit())
	actions.add_child(_back)
	_records = StoneMenuButton.adventure_action("Рекорды")
	_records.pressed.connect(func() -> void:
		if _pending.is_empty():
			records_requested.emit())
	actions.add_child(_records)
	_confirm = GameConfirmationDialog.new()
	_confirm.ok_button_text = "Удалить"
	_confirm.cancel_button_text = "Отмена"
	_confirm.confirmed.connect(_confirmed)
	_confirm.canceled.connect(func() -> void: _pending.clear())
	add_child(_confirm)


func configure(category: String, entries: Array[Dictionary], can_create: bool) -> void:
	var previous_slot := int(_selection_by_category.get(category, 0))
	var previous_index := 0
	if _category == category:
		for index in range(_entries.size()):
			if int(_entries[index].slot_id) == previous_slot:
				previous_index = index
				break
	_clear_management()
	_category = category
	_error.hide()
	_title.text = "Кампании" if category == PlaythroughCategory.CAMPAIGN else "Случайные приключения"
	_records.visible = category == PlaythroughCategory.ADVENTURE
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_buttons.clear()
	var group := ButtonGroup.new()
	for index in range(entries.size()):
		var entry := entries[index]
		var row := HBoxContainer.new()
		_list.add_child(row)
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 84
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.text = _entry_text(entry)
		button.tooltip_text = button.text
		button.pressed.connect(_select.bind(index))
		row.add_child(button)
		_buttons.append(button)
		for hero_id in entry.get("hero_ids", []):
			var definition := HeroCatalog.get_hero(str(hero_id))
			if definition == null or definition.portrait == null:
				continue
			var portrait := TextureRect.new()
			portrait.texture = definition.portrait
			portrait.custom_minimum_size = Vector2(36, 44)
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(portrait)
	_update_actions()
	for index in range(entries.size()):
		if (creating and str(entries[index].token).is_empty()) or (not creating and bool(entries[index].available)):
			_select(index)
			_buttons[index].grab_focus()
			return
	if not entries.is_empty():
		_select(0)
		_buttons[0].grab_focus()
	else:
		_back.grab_focus()


static func stage_name(stage: String) -> String:
	match stage:
		ExpeditionState.HIRE: return "Наём героев"
		ExpeditionState.OFFERS: return "Формирование предложений"
		ExpeditionState.SELECTION: return "Выбор лабиринта"
		ExpeditionState.PREPARATION: return "Магазин и подготовка"
		ExpeditionState.EXPLORATION: return "Исследование"
		ExpeditionState.CREDIT: return "Зачёт прохождения"
		_: return "В процессе"


func _entry_text(entry: Dictionary) -> String:
	var prefix := "Слот %d" % int(entry.slot_id)
	if str(entry.token).is_empty():
		return prefix + " · Свободен"
	if not bool(entry.available):
		return prefix + " · Недоступен"
	var stamp := Time.get_datetime_string_from_unix_time(int(float(entry.order) / 1000.0), true) + " UTC"
	var names: PackedStringArray = entry.heroes
	var party := ", ".join(names) if not names.is_empty() else "Отряд не нанят"
	if not str(entry.get("expedition_name", "")).is_empty():
		party = str(entry.expedition_name) + " · " + party
	var location := "В процессе · " + str(entry.map_name)
	if int(entry.raid) > 0:
		location = "Поход %d · %s" % [int(entry.raid), stage_name(str(entry.stage))] + (" · " + str(entry.map_name) if not str(entry.map_name).is_empty() else "")
	return "%s · %s\n%s\n%s" % [prefix, stamp, party, location]


func _select(index: int) -> void:
	_selected = index
	_buttons[index].set_pressed_no_signal(true)
	_update_actions()


func _select_entry(entry: Dictionary) -> void:
	if is_visible_in_tree() and _pending.is_empty() and _entries.has(entry):
		_select_slot(int(entry.slot_id))


func _select_slot(slot_id: int) -> void:
	_selected_slot = slot_id
	_selection_by_category[_category] = slot_id
	for index in range(_entries.size()):
		_cards[index].set_pressed_no_signal(int(_entries[index].slot_id) == slot_id)


func _choose(entry: Dictionary) -> void:
	if not is_visible_in_tree() or not _entries.has(entry) or not bool(entry.get("available", false)) or not _pending.is_empty():
		return
	_select_slot(int(entry.slot_id))
	slot_chosen.emit(int(entry.slot_id), str(entry.token))


func _create(card: Button) -> void:
	if is_visible_in_tree() and card == _new_card and _pending.is_empty():
		create_requested.emit(_category)


func _on_manage_action(action: int, entry: Dictionary, menu: MenuButton) -> void:
	if action == 0:
		_request_delete(entry, menu)


func _request_delete(entry: Dictionary, menu: MenuButton) -> void:
	if not is_visible_in_tree() or not _pending.is_empty() or not _entries.has(entry):
		return
	var slot_id := int(entry.slot_id)
	if not is_instance_valid(menu) or _menus.get(slot_id) != menu or str(entry.get("token", "")).is_empty():
		return
	_select_slot(slot_id)
	_pending = {"category": _category, "slot_id": slot_id, "token": entry.token}
	_confirm.dialog_text = "Удалить сохранение «%s»?" % _entry_name(entry)
	_confirm.present(Vector2i(340, 140), 0.9)


func _confirmed() -> void:
	var request := _pending.duplicate()
	_pending.clear()
	if is_visible_in_tree() and request.get("category") == _category:
		slot_deleted.emit(_category, int(request.slot_id), str(request.token))


func show_error(message: String) -> void:
	_error.text = message
	_error.visible = not message.is_empty()
