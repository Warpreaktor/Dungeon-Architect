class_name EditorTreasurePanel
extends VBoxContainer

signal configuration_applied(enabled: bool, parameters: DungeonTreasureParameters, distribution_id: String, source_ids: Array[String])

var _enabled: CheckBox
var _profile: OptionButton
var _distribution: OptionButton
var _form: DungeonTreasureSettingsForm
var _advanced: Button
var _error: Label


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_enabled = CheckBox.new()
	_enabled.name = "RandomTreasureEnabled"
	_enabled.text = "Случайно наполнять при начале уровня"
	_enabled.icon = preload("res://assets/icons/commands/random_action.png")
	_enabled.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enabled.custom_minimum_size.y = 44
	add_child(_enabled)
	_profile = OptionButton.new()
	_profile.name = "TreasureProfile"
	_profile.custom_minimum_size.y = 44
	_profile.fit_to_longest_item = false
	_profile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for id in DungeonTreasureCatalog.list_ids():
		_profile.add_item(DungeonTreasureCatalog.definition(id).display_name)
		_profile.set_item_metadata(_profile.item_count - 1, id)
	_profile.item_selected.connect(_on_profile_selected)
	add_child(_profile)
	var label := Label.new()
	label.text = "Распределение наград"
	add_child(label)
	_distribution = DungeonPopulationSettingsForm.distribution_option()
	add_child(_distribution)
	_advanced = Button.new()
	_advanced.text = "Параметры наполнения"
	_advanced.toggle_mode = true
	_advanced.custom_minimum_size.y = 44
	add_child(_advanced)
	_form = DungeonTreasureSettingsForm.new()
	add_child(_form)
	_form.hide()
	_advanced.toggled.connect(func(expanded: bool) -> void: _form.visible = expanded)
	var apply := Button.new()
	apply.text = "Применить настройки наполнения"
	apply.custom_minimum_size.y = 44
	apply.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	apply.pressed.connect(_apply)
	add_child(apply)
	_error = Label.new()
	_error.text = "Недопустимые параметры наполнения"
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.hide()
	add_child(_error)


func show_configuration(configuration: DungeonTreasureConfiguration) -> void:
	_enabled.set_pressed_no_signal(configuration.enabled)
	_advanced.set_pressed_no_signal(false)
	_form.hide()
	_error.hide()
	if configuration.parameters == null:
		_profile.select(-1)
		return
	var data := configuration.parameters.to_dict()
	for index in range(_profile.item_count):
		if _profile.get_item_metadata(index) == data.profile_id:
			_profile.select(index)
			break
	_form.load_settings(data.settings)
	_form.select_sources(configuration.source_ids)
	DungeonPopulationSettingsForm.select_distribution(_distribution, configuration.distribution_id)


func _on_profile_selected(index: int) -> void:
	var prepared := DungeonTreasureParameters.prepare(_profile.get_item_metadata(index))
	if prepared.ok:
		_form.load_settings(prepared.parameters.to_dict().settings)
	_error.visible = not prepared.ok


func _apply() -> void:
	if _profile.selected < 0:
		return
	var prepared := DungeonTreasureParameters.prepare(_profile.get_item_metadata(_profile.selected), _form.collect_settings())
	var sources := _form.source_ids()
	_error.visible = not prepared.ok or sources.is_empty()
	if not _error.visible:
		configuration_applied.emit(_enabled.button_pressed, prepared.parameters, DungeonPopulationSettingsForm.distribution_id(_distribution), sources)
