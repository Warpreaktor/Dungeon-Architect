class_name PlaythroughSlots
extends MarginContainer

signal slot_chosen(slot_id: int, token: String)
signal slot_deleted(slot_id: int, token: String)
signal back_requested

var _title: Label
var _list: VBoxContainer
var _primary: Button
var _delete: Button
var _back: Button
var _error: Label
var _confirm: ConfirmationDialog
var _entries: Array[Dictionary] = []
var _buttons: Array[Button] = []
var _selected: int = -1
var _creating: bool
var _pending: Dictionary = {}


func _ready() -> void:
	for edge in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + edge, 12)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#17212dea")
	style.border_color = Color("#a17c49")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", 22)
	column.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	_error = Label.new()
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.add_theme_color_override("font_color", Color("#f1a08a"))
	_error.hide()
	column.add_child(_error)
	var actions := HFlowContainer.new()
	column.add_child(actions)
	_primary = _action(actions, "", _choose)
	_delete = _action(actions, "Удалить", _request_delete)
	_back = _action(actions, "Назад", func() -> void: back_requested.emit())
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Подтверждение"
	_confirm.ok_button_text = "Подтвердить"
	_confirm.cancel_button_text = "Отмена"
	_confirm.confirmed.connect(_confirmed)
	_confirm.canceled.connect(func() -> void: _pending.clear())
	add_child(_confirm)


func _action(parent: Container, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(110, 48)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func configure(category: String, creating: bool, entries: Array[Dictionary]) -> void:
	_creating = creating
	_entries = entries
	_pending.clear()
	_selected = -1
	_error.hide()
	_title.text = ("Кампания" if category == PlaythroughCategory.CAMPAIGN else "Случайное приключение") + (" / Новое" if creating else " / Загрузить")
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


func _update_actions() -> void:
	var selected := _selected >= 0 and _selected < _entries.size()
	var occupied := selected and not str(_entries[_selected].token).is_empty()
	_primary.text = ("Перезаписать" if occupied else "Создать") if _creating else "Загрузить"
	_primary.disabled = not selected or (not _creating and not bool(_entries[_selected].available))
	_delete.disabled = not occupied


func _choose() -> void:
	if _primary.disabled or not _pending.is_empty():
		return
	var entry := _entries[_selected]
	if _creating and not str(entry.token).is_empty():
		_ask(entry, false)
	else:
		slot_chosen.emit(int(entry.slot_id), str(entry.token))


func _request_delete() -> void:
	if not _delete.disabled and _pending.is_empty():
		_ask(_entries[_selected], true)


func _ask(entry: Dictionary, deleting: bool) -> void:
	_pending = {"slot_id": entry.slot_id, "token": entry.token, "delete": deleting}
	_confirm.dialog_text = ("Удалить сохранение в слоте %d?" if deleting else "Перезаписать сохранение в слоте %d?") % int(entry.slot_id)
	_confirm.popup_centered_clamped(Vector2i(340, 140), 0.9)


func _confirmed() -> void:
	var request := _pending.duplicate()
	_pending.clear()
	if request.is_empty():
		return
	if bool(request.delete):
		slot_deleted.emit(int(request.slot_id), str(request.token))
	else:
		slot_chosen.emit(int(request.slot_id), str(request.token))


func show_error(message: String) -> void:
	_error.text = message
	_error.visible = not message.is_empty()
