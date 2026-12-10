class_name DungeonPopulationSettingsForm
extends VBoxContainer

signal settings_changed

const TOUCH_HEIGHT := 44
const CAPACITY := DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE

var _fields: Dictionary = {}
var _species: Dictionary = {}
var _loading := false
var _encounter_limit: CheckBox


static func distribution_option() -> OptionButton:
	var option := OptionButton.new()
	option.name = "PopulationDistribution"
	option.custom_minimum_size.y = TOUCH_HEIGHT
	option.fit_to_longest_item = false
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for id in DungeonDistributionCatalog.list_ids():
		option.add_item(DungeonDistributionCatalog.definition(id).display_name)
		option.set_item_metadata(option.item_count - 1, id)
	return option


static func select_distribution(option: OptionButton, id: String) -> void:
	for index in range(option.item_count):
		if option.get_item_metadata(index) == id:
			option.select(index)
			return
	option.select(-1)


static func distribution_id(option: OptionButton) -> String:
	return str(option.get_item_metadata(option.selected)) if option.selected >= 0 else ""


func _ready() -> void:
	_add_setting("density", "Плотность монстров", 0, 1, 0.001)
	_encounter_limit = CheckBox.new()
	_encounter_limit.text = "Ограничивать количество встреч"
	_encounter_limit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_encounter_limit.custom_minimum_size.y = TOUCH_HEIGHT
	add_child(_encounter_limit)
	_add_setting("encounter_density", "Плотность встреч", 0, 1, 0.001)
	_encounter_limit.toggled.connect(_on_encounter_limit_toggled)
	_add_setting("room_area_weight", "Вес площади комнат", 0, 1, 0.001)
	_add_setting("entrance_protection_distance", "Защита входа", 0, CAPACITY, 1)
	_add_setting("encounter_min_distance", "Дистанция встреч", 0, CAPACITY, 1)
	_add_setting("group_probability", "Вероятность группы", 0, 1, 0.01)
	_add_setting("max_group_size", "Размер группы", 1, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS, 1)
	_add_setting("max_monsters", "Лимит монстров", -1, CAPACITY, 1)
	_add_label(self, "Бестиарий")
	for id in MonsterCatalog.list_placeable_ids():
		_add_species(id)


func _add_label(parent: Container, caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	return label


func _add_field(parent: Container, caption: String, control: Control) -> void:
	_add_label(parent, caption)
	parent.add_child(control)


func _spin(minimum: float, maximum: float, step: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.custom_minimum_size.y = TOUCH_HEIGHT
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value_changed.connect(_emit_changed.unbind(1))
	spin.get_line_edit().text_changed.connect(_emit_changed.unbind(1))
	return spin


func _add_setting(key: String, caption: String, minimum: float, maximum: float, step: float) -> void:
	var field := _spin(minimum, maximum, step)
	if key == "max_monsters":
		field.custom_arrow_step = 1
	_fields[key] = field
	_add_field(self, caption, field)


func _add_species(id: String) -> void:
	var monster := MonsterCatalog.definition(id)
	var panel := VBoxContainer.new()
	add_child(panel)
	var enabled := CheckBox.new()
	enabled.text = monster.display_name
	enabled.custom_minimum_size.y = TOUCH_HEIGHT
	enabled.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	enabled.icon = MonsterTierIcon.compose(monster)
	enabled.add_theme_constant_override("icon_max_width", 24)
	panel.add_child(enabled)
	enabled.toggled.connect(_emit_changed.unbind(1))
	var row := HBoxContainer.new()
	panel.add_child(row)
	var weight := _spin(0, 1000000, 0.0)
	weight.allow_greater = true
	var limit := _spin(-1, CAPACITY, 1)
	for entry in [["Вес", weight], ["Лимит", limit]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		_add_field(column, entry[0], entry[1])
	_species[id] = {"enabled": enabled, "weight": weight, "limit": limit}


func load_settings(settings: Dictionary) -> void:
	_loading = true
	for key in _fields:
		_set_spin_value(_fields[key], maxf(0.0, settings[key]) if key == "encounter_density" else settings[key])
	var limit_enabled: bool = settings["encounter_density"] >= 0.0
	_encounter_limit.set_pressed_no_signal(limit_enabled)
	_fields["encounter_density"].editable = limit_enabled
	for monster_id in _species:
		var row: Dictionary = _species[monster_id]
		var weight: float = settings["monster_weights"].get(monster_id, 0.0)
		row["enabled"].set_pressed_no_signal(weight > 0.0)
		_set_spin_value(row["weight"], weight if weight > 0.0 else 1.0)
		_set_spin_value(row["limit"], settings["monster_limits"].get(monster_id, -1))
	_loading = false


func _set_spin_value(spin: SpinBox, value: float) -> void:
	spin.value = value
	spin.get_line_edit().text = str(spin.value)


func collect_settings() -> Dictionary:
	var settings := {}
	for key in _fields:
		var spin: SpinBox = _fields[key]
		if key == "encounter_density" and not _encounter_limit.button_pressed:
			settings[key] = -1.0
			continue
		spin.apply()
		settings[key] = spin.value
	var weights := {}
	var limits := {}
	for id in _species:
		var row: Dictionary = _species[id]
		var weight: SpinBox = row["weight"]
		var limit: SpinBox = row["limit"]
		weight.apply()
		limit.apply()
		if row["enabled"].button_pressed:
			weights[id] = weight.value
		if limit.value >= 0:
			limits[id] = int(limit.value)
	settings["monster_weights"] = weights
	settings["monster_limits"] = limits
	return settings


func _on_encounter_limit_toggled(enabled: bool) -> void:
	_fields["encounter_density"].editable = enabled
	_emit_changed()


func _emit_changed() -> void:
	if not _loading:
		settings_changed.emit()
