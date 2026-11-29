class_name EnergySourcePropertiesPopup
extends MobileKeyboardPopup

signal configuration_changed(entity_id: String, settings: Dictionary)

var _entity_id: String
var _profile: OptionButton
var _amount: SpinBox
var _uses: SpinBox
var _recipient: OptionButton
var _depleted: CheckBox
var _scroll: ScrollContainer


func _ready() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 8)
	_scroll.add_child(fields)
	var title := Label.new()
	title.text = "Фонтан Энергии"
	title.add_theme_font_size_override("font_size", 22)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(title)
	_profile = OptionButton.new()
	_profile.name = "Profile"
	_profile.fit_to_longest_item = false
	for id in EnergySourceCatalog.list_ids():
		var profile := EnergySourceCatalog.definition(id)
		if profile == null:
			continue
		_profile.add_item(profile.display_name)
		_profile.set_item_metadata(_profile.item_count - 1, id)
	_add_field(fields, "Профиль", _profile)
	_amount = _count_field(fields, "EnergyAmount", "Восстановление Энергии")
	_uses = _count_field(fields, "Uses", "Количество использований")
	_recipient = OptionButton.new()
	_recipient.name = "Recipient"
	_recipient.fit_to_longest_item = false
	for id in EnergySourceCatalog.RECIPIENTS:
		_recipient.add_item(EnergySourceCatalog.RECIPIENTS[id])
		_recipient.set_item_metadata(_recipient.item_count - 1, id)
	_add_field(fields, "Получатель", _recipient)
	_depleted = CheckBox.new()
	_depleted.name = "InitiallyDepleted"
	_depleted.text = "Изначально исчерпан"
	_depleted.custom_minimum_size.y = 44
	fields.add_child(_depleted)
	_profile.item_selected.connect(_on_profile_selected)
	var actions := HBoxContainer.new()
	content.add_child(actions)
	for caption in ["Отмена", "Сохранить"]:
		var button := Button.new()
		button.text = caption
		button.custom_minimum_size.y = 46
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(hide if caption == "Отмена" else _save)
		actions.add_child(button)


func _add_field(fields: VBoxContainer, caption: String, control: Control) -> void:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(label)
	control.custom_minimum_size.y = 44
	fields.add_child(control)


func _count_field(fields: VBoxContainer, field_name: String, caption: String) -> SpinBox:
	var field := SpinBox.new()
	field.name = field_name
	field.min_value = 1
	field.max_value = EnergySourceCatalog.MAX_VALUE
	field.step = 1
	_add_field(fields, caption, field)
	return field


func configure(entity: Dictionary) -> void:
	_entity_id = str(entity["id"])
	var values := EnergySourceCatalog.settings(entity["properties"])
	_select_metadata(_profile, values["profile_id"])
	_show_values(values)
	_scroll.scroll_vertical = 0


func _select_metadata(option: OptionButton, value: String) -> void:
	for index in option.item_count:
		if option.get_item_metadata(index) == value:
			option.select(index)
			return


func _show_values(values: Dictionary) -> void:
	_amount.value = values["energy_amount"]
	_uses.value = values["uses"]
	_select_metadata(_recipient, values["recipient"])
	_depleted.button_pressed = values["initially_depleted"]


func _on_profile_selected(index: int) -> void:
	_show_values(EnergySourceCatalog.settings({"profile_id": _profile.get_item_metadata(index)}))


func _save() -> void:
	_amount.apply()
	_uses.apply()
	configuration_changed.emit(_entity_id, {
		"profile_id": _profile.get_selected_metadata(),
		"energy_amount": int(_amount.value),
		"uses": int(_uses.value),
		"recipient": _recipient.get_selected_metadata(),
		"initially_depleted": _depleted.button_pressed
	})
	if OS.has_feature("mobile"):
		close_soft_keyboard(_amount.get_line_edit())
		close_soft_keyboard(_uses.get_line_edit())
	hide()
