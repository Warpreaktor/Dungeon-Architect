class_name DoorPropertiesPopup
extends PopupPanel

signal configuration_changed(door_id: String, lock_id: String, trap_message: String, remove_trap: bool, settings: Dictionary)

var _door_id: String = ""
var _trap_id: String = ""
var _remove_trap: bool = false
var _selector: OptionButton
var _secret: CheckBox
var _difficulty: SpinBox
var _trap_title: Label
var _trap_message: TextEdit
var _remove_button: Button
var _trap_fields: TrapConfigurationFields


func _ready() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 12)
	scroll.add_child(fields)

	var title := Label.new()
	title.text = "Свойства двери"
	title.add_theme_font_size_override("font_size", 22)
	fields.add_child(title)

	var lock_label := Label.new()
	lock_label.text = "Замок"
	fields.add_child(lock_label)

	_selector = OptionButton.new()
	_selector.custom_minimum_size = Vector2(0, 48)
	for lock_id in LockCatalog.LOCK_IDS:
		var item: ItemDefinition = ItemCatalog.get_item(lock_id)
		_selector.add_icon_item(item.icon, LockCatalog.label(lock_id))
		_selector.set_item_metadata(_selector.item_count - 1, lock_id)
	_selector.add_item(LockCatalog.label(LockCatalog.UNLOCKED))
	_selector.set_item_metadata(_selector.item_count - 1, LockCatalog.UNLOCKED)
	fields.add_child(_selector)
	_secret = CheckBox.new()
	_secret.text = "Потайной проход"
	_secret.custom_minimum_size.y = 44
	fields.add_child(_secret)
	var difficulty_label := Label.new()
	difficulty_label.text = "Порог Чутья"
	fields.add_child(difficulty_label)
	_difficulty = SpinBox.new()
	_difficulty.min_value = 0
	_difficulty.max_value = 100
	_difficulty.allow_greater = true
	_difficulty.step = 1
	_difficulty.custom_minimum_size.y = 44
	fields.add_child(_difficulty)
	_secret.toggled.connect(func(enabled: bool) -> void:
		_selector.disabled = enabled
		if enabled:
			_selector.select(_selector.item_count - 1)
		_difficulty.editable = enabled
		difficulty_label.visible = enabled
		_difficulty.visible = enabled)

	fields.add_child(HSeparator.new())
	_trap_title = Label.new()
	fields.add_child(_trap_title)

	_trap_message = TextEdit.new()
	_trap_message.custom_minimum_size = Vector2(0, 100)
	_trap_message.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	fields.add_child(_trap_message)

	_trap_fields = TrapConfigurationFields.new()
	fields.add_child(_trap_fields)

	_remove_button = Button.new()
	_remove_button.text = "Снять ловушку"
	_remove_button.custom_minimum_size.y = 44
	_remove_button.pressed.connect(_mark_trap_for_removal)
	fields.add_child(_remove_button)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(actions)
	var cancel := Button.new()
	cancel.text = "Отмена"
	cancel.custom_minimum_size = Vector2(110, 46)
	cancel.pressed.connect(hide)
	actions.add_child(cancel)
	var save := Button.new()
	save.text = "Сохранить"
	save.custom_minimum_size = Vector2(125, 46)
	save.pressed.connect(_save)
	actions.add_child(save)


func configure(door_id: String, lock_id: String, trap_id: String = "", trap_message: String = "", settings: Dictionary = {}, secret: bool = false, difficulty: int = DungeonMap.DEFAULT_SECRET_DIFFICULTY, secret_allowed: bool = true) -> void:
	_door_id = door_id
	_trap_id = trap_id
	_remove_trap = false
	for index in range(_selector.item_count):
		if str(_selector.get_item_metadata(index)) == LockCatalog.normalize(lock_id):
			_selector.select(index)
			break
	_secret.disabled = not secret_allowed and not secret
	_secret.button_pressed = secret
	_secret.toggled.emit(secret)
	_difficulty.value = difficulty
	_trap_message.text = trap_message
	_trap_message.placeholder_text = TrapCatalog.get_trap(trap_id).trigger_message if not trap_id.is_empty() else ""
	_trap_fields.configure(TrapCatalog.get_trap(trap_id) if not trap_id.is_empty() else null, settings)
	_refresh_trap_fields()


func _mark_trap_for_removal() -> void:
	_remove_trap = true
	_refresh_trap_fields()


func _refresh_trap_fields() -> void:
	if _trap_id.is_empty():
		_trap_title.text = "Ловушка: нет"
	elif _remove_trap:
		_trap_title.text = "Ловушка будет снята после сохранения"
	else:
		_trap_title.text = "%s · сообщение" % TrapCatalog.get_trap(_trap_id).display_name
	_trap_message.visible = not _trap_id.is_empty() and not _remove_trap
	_remove_button.visible = not _trap_id.is_empty() and not _remove_trap
	_trap_fields.visible = _remove_button.visible


func _save() -> void:
	var settings := _trap_fields.values()
	settings["secret"] = _secret.button_pressed
	settings["secret_difficulty"] = int(_difficulty.value)
	configuration_changed.emit(_door_id, str(_selector.get_selected_metadata()), _trap_message.text, _remove_trap, settings)
	hide()
