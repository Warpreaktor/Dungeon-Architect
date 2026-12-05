class_name DungeonTrapSettingsForm
extends VBoxContainer

signal settings_changed

const TOUCH_HEIGHT := 44

var _fields: Dictionary = {}
var _trap_weights: Dictionary = {}
var _pattern_weights: Dictionary = {}
var _distribution: OptionButton
var _loading := false
var _enabled := true


func _ready() -> void:
	_distribution = DungeonPopulationSettingsForm.distribution_option()
	_add_label("Распределение")
	add_child(_distribution)
	_distribution.item_selected.connect(_emit_changed.unbind(1))
	_add_setting("density", "Плотность ловушек", 0, 1, 0.001)
	_add_setting("max_traps", "Лимит ловушек (-1: без лимита)", -1, DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE, 1)
	_add_setting("danger_budget_multiplier", "Множитель бюджета опасности", 0, 10, 0.01, true)
	var distance_labels := ["Защита входов", "Расстояние между ловушками", "Безопасный участок после боя"]
	for index in DungeonTrapParameters.DISTANCE_KEYS.size():
		_add_setting(DungeonTrapParameters.DISTANCE_KEYS[index], distance_labels[index], 0, DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE, 1)
	_add_setting("monster_combination_probability", "Доля сочетаний с боем", 0, 1, 0.01)
	_add_setting("reward_guard_probability", "Доля защищённых наград", 0, 1, 0.01)
	_add_setting("door_guard_probability", "Доля защищённых дверей", 0, 1, 0.01)
	_add_setting("max_consecutive_pattern_repeats", "Лимит повторов паттерна", 1, DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE, 1)
	_add_setting("max_consecutive_type_repeats", "Лимит повторов типа", 1, DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE, 1)
	_add_label("Типы ловушек (вес)")
	for id in DungeonTrapCatalog.eligible_trap_ids():
		var definition := TrapCatalog.definition(id)
		_trap_weights[id] = _add_weight(definition.display_name, definition.icon)
	_add_label("Паттерны (вес)")
	for id in DungeonTrapPatternCatalog.list_ids():
		_pattern_weights[id] = _add_weight(DungeonTrapPatternCatalog.definition(id).display_name)


func _add_label(caption: String) -> void:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)


func _spin(parent: Container, minimum: float, maximum: float, step: float, greater: bool = false) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.allow_greater = greater
	spin.custom_minimum_size.y = TOUCH_HEIGHT
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value_changed.connect(_emit_changed.unbind(1))
	spin.get_line_edit().text_changed.connect(_emit_changed.unbind(1))
	parent.add_child(spin)
	return spin


func _add_setting(key: String, caption: String, minimum: float, maximum: float, step: float, greater: bool = false) -> void:
	_add_label(caption)
	_fields[key] = _spin(self, minimum, maximum, step, greater)


func _add_weight(caption: String, icon: Texture2D = null) -> Dictionary:
	var check := CheckBox.new()
	check.text = caption
	check.icon = icon
	check.add_theme_constant_override("icon_max_width", 28)
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.custom_minimum_size.y = TOUCH_HEIGHT
	add_child(check)
	var spin := _spin(self, 0, 100, 0.01, true)
	check.toggled.connect(func(pressed: bool) -> void:
		spin.editable = pressed
		_emit_changed()
	)
	return {"check": check, "spin": spin}


func load_settings(settings: Dictionary) -> void:
	_loading = true
	_enabled = settings.enabled
	DungeonPopulationSettingsForm.select_distribution(_distribution, settings.distribution_id)
	for key in _fields:
		_set_spin(_fields[key], settings[key])
	_load_weights(_trap_weights, settings.trap_weights, DungeonTrapCatalog.default_trap_weights())
	_load_weights(_pattern_weights, settings.pattern_weights, DungeonTrapPatternCatalog.default_weights())
	_loading = false


func _load_weights(fields: Dictionary, weights: Dictionary, defaults: Dictionary) -> void:
	for id in fields:
		var field: Dictionary = fields[id]
		var weight := float(weights.get(id, 0.0))
		field.check.set_pressed_no_signal(weight > 0.0)
		field.spin.editable = weight > 0.0
		_set_spin(field.spin, weight if weight > 0.0 else float(defaults.get(id, 0.0)))


func _set_spin(spin: SpinBox, value: float) -> void:
	spin.value = value
	spin.get_line_edit().text = str(spin.value)


func collect_settings() -> Dictionary:
	var settings := {"enabled": _enabled, "distribution_id": DungeonPopulationSettingsForm.distribution_id(_distribution)}
	for key in _fields:
		var spin: SpinBox = _fields[key]
		spin.apply()
		settings[key] = spin.value
	settings.trap_weights = _collect_weights(_trap_weights)
	settings.pattern_weights = _collect_weights(_pattern_weights)
	return settings


func _collect_weights(fields: Dictionary) -> Dictionary:
	var weights := {}
	for id in fields:
		var field: Dictionary = fields[id]
		field.spin.apply()
		weights[id] = field.spin.value if field.check.button_pressed else 0.0
	return weights


func _emit_changed() -> void:
	if not _loading:
		settings_changed.emit()
