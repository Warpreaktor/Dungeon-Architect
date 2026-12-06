class_name EditorPopulationPanel
extends VBoxContainer

signal configuration_applied(enabled: bool, parameters: DungeonPopulationParameters)

var _enabled: CheckBox
var _profile: OptionButton
var _distribution: OptionButton
var _advanced: Button
var _form: DungeonPopulationSettingsForm
var _apply_button: Button
var _error: Label
var _parameters: DungeonPopulationParameters
var _settings_changed := false


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_enabled = CheckBox.new()
	_enabled.name = "RandomPopulationEnabled"
	_enabled.text = "Случайно заселять при начале уровня"
	_enabled.icon = preload("res://assets/icons/commands/random_action.png")
	_enabled.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enabled.custom_minimum_size.y = 44
	add_child(_enabled)
	_profile = OptionButton.new()
	_profile.name = "PopulationProfile"
	_profile.custom_minimum_size.y = 44
	_profile.fit_to_longest_item = false
	_profile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for id in DungeonPopulationCatalog.list_ids():
		_profile.add_item(DungeonPopulationCatalog.definition(id).display_name)
		_profile.set_item_metadata(_profile.item_count - 1, id)
	_profile.item_selected.connect(_on_profile_selected)
	add_child(_profile)
	var distribution_label := Label.new()
	distribution_label.text = "Распределение"
	add_child(distribution_label)
	_distribution = DungeonPopulationSettingsForm.distribution_option()
	_distribution.item_selected.connect(_on_settings_changed.unbind(1))
	add_child(_distribution)
	_advanced = Button.new()
	_advanced.text = "Параметры заселения"
	_advanced.toggle_mode = true
	_advanced.custom_minimum_size.y = 44
	_advanced.toggled.connect(_on_advanced_toggled)
	add_child(_advanced)
	_form = DungeonPopulationSettingsForm.new()
	add_child(_form)
	_form.settings_changed.connect(_on_settings_changed)
	_form.hide()
	_apply_button = Button.new()
	_apply_button.text = "Применить настройки заселения"
	_apply_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_apply_button.custom_minimum_size.y = 44
	_apply_button.pressed.connect(_apply)
	add_child(_apply_button)
	_error = Label.new()
	_error.text = "Недопустимые параметры заселения"
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.hide()
	add_child(_error)


func show_configuration(configuration: DungeonPopulationConfiguration) -> void:
	_enabled.set_pressed_no_signal(configuration.enabled)
	_advanced.set_pressed_no_signal(false)
	_form.hide()
	_error.hide()
	_parameters = configuration.parameters
	_settings_changed = false
	_apply_button.disabled = _parameters == null
	if _parameters == null:
		_profile.select(-1)
		return
	var value := _parameters.to_dict()
	for index in range(_profile.item_count):
		if _profile.get_item_metadata(index) == value["profile_id"]:
			_profile.select(index)
			break
	_form.load_settings(value["settings"])
	DungeonPopulationSettingsForm.select_distribution(_distribution, value["settings"]["distribution_id"])


func _on_profile_selected(index: int) -> void:
	var prepared := DungeonPopulationParameters.prepare(_profile.get_item_metadata(index), {"distribution_id": DungeonPopulationSettingsForm.distribution_id(_distribution)})
	if not prepared["ok"]:
		_parameters = null
		_apply_button.disabled = true
		_error.show()
		return
	_parameters = prepared["parameters"]
	_form.load_settings(_parameters.to_dict()["settings"])
	_settings_changed = false
	_apply_button.disabled = false
	_error.hide()


func _on_advanced_toggled(expanded: bool) -> void:
	_form.visible = expanded


func _on_settings_changed() -> void:
	_settings_changed = true
	_error.hide()


func _apply() -> void:
	if _parameters == null or _profile.selected < 0:
		return
	if _settings_changed:
		var settings := _form.collect_settings()
		settings["distribution_id"] = DungeonPopulationSettingsForm.distribution_id(_distribution)
		var prepared := DungeonPopulationParameters.prepare(_profile.get_item_metadata(_profile.selected), settings)
		if not prepared["ok"]:
			_error.show()
			return
		_parameters = prepared["parameters"]
		_settings_changed = false
	_error.hide()
	configuration_applied.emit(_enabled.button_pressed, _parameters)
