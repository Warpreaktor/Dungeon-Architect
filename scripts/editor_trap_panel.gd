class_name EditorTrapPanel
extends VBoxContainer

signal configuration_applied(enabled: bool, parameters: DungeonTrapParameters)

var _enabled: CheckBox
var _profile: OptionButton
var _advanced: Button
var _form: DungeonTrapSettingsForm
var _error: Label


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_enabled = CheckBox.new()
	_enabled.name = "RandomTrapsEnabled"
	_enabled.text = "Случайно расставлять ловушки при начале уровня"
	_enabled.icon = preload("res://assets/icons/commands/random_action.png")
	_enabled.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enabled.custom_minimum_size.y = DungeonTrapSettingsForm.TOUCH_HEIGHT
	add_child(_enabled)
	_profile = OptionButton.new()
	_profile.name = "TrapProfile"
	_profile.fit_to_longest_item = false
	_profile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile.custom_minimum_size.y = DungeonTrapSettingsForm.TOUCH_HEIGHT
	for id in DungeonTrapCatalog.list_ids():
		_profile.add_item(DungeonTrapCatalog.definition(id).display_name)
		_profile.set_item_metadata(_profile.item_count - 1, id)
	_profile.item_selected.connect(_on_profile_selected)
	add_child(_profile)
	_advanced = Button.new()
	_advanced.text = "Параметры ловушек"
	_advanced.toggle_mode = true
	_advanced.custom_minimum_size.y = DungeonTrapSettingsForm.TOUCH_HEIGHT
	add_child(_advanced)
	_form = DungeonTrapSettingsForm.new()
	add_child(_form)
	_form.hide()
	_advanced.toggled.connect(func(expanded: bool) -> void: _form.visible = expanded)
	var apply := Button.new()
	apply.text = "Применить настройки ловушек"
	apply.custom_minimum_size.y = DungeonTrapSettingsForm.TOUCH_HEIGHT
	apply.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	apply.pressed.connect(_apply)
	add_child(apply)
	_error = Label.new()
	_error.text = "Недопустимые параметры ловушек"
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.hide()
	add_child(_error)


func show_configuration(configuration: DungeonTrapConfiguration) -> void:
	_enabled.set_pressed_no_signal(configuration.enabled)
	_advanced.set_pressed_no_signal(false)
	_form.hide()
	_error.hide()
	_profile.select(-1)
	if configuration.parameters == null:
		return
	var data := configuration.parameters.to_dict()
	for index in range(_profile.item_count):
		if _profile.get_item_metadata(index) == data.profile_id:
			_profile.select(index)
			break
	_form.load_settings(data.settings)


func _on_profile_selected(index: int) -> void:
	var prepared := DungeonTrapParameters.prepare(_profile.get_item_metadata(index))
	_error.visible = not prepared.ok
	if prepared.ok:
		_form.load_settings(prepared.parameters.to_dict().settings)


func _apply() -> void:
	if _profile.selected < 0:
		return
	var prepared := DungeonTrapParameters.prepare(_profile.get_item_metadata(_profile.selected), _form.collect_settings())
	_error.visible = not prepared.ok
	if prepared.ok:
		configuration_applied.emit(_enabled.button_pressed, prepared.parameters)
