class_name DungeonTreasureSettingsForm
extends VBoxContainer

signal settings_changed

const TOUCH_HEIGHT := 44
const CATEGORY_LABELS := {"currency": "Золото", "consumable": "Расходники", "equipment": "Экипировка"}

var _fields: Dictionary = {}
var _categories: Dictionary = {}
var _slots: Dictionary = {}
var _sources: Dictionary = {}
var _item_limits: Dictionary = {}
var _category_defaults: Dictionary = {}
var _slot_defaults: Dictionary = {}
var _loading := false


func _ready() -> void:
	_add_setting("source_density", "Плотность наград", 0, 1, 0.001)
	_add_setting("max_sources", "Лимит источников (-1: без лимита)", -1, DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE, 1)
	_add_setting("budget_multiplier", "Множитель бюджета", 0, 10, 0.01, true)
	_add_setting("quality_ceiling", "Потолок качества", 0, 1, 0.01)
	_add_setting("guarded_probability", "Доля охраняемых наград", 0, 1, 0.01)
	_add_label("Веса категорий")
	for id in DungeonTreasureCatalog.category_ids():
		_categories[id] = _add_spin(str(CATEGORY_LABELS.get(id, id)), 0, 10, 0.01, true)
	_add_label("Веса экипировки")
	for slot in ItemDefinition.EquipmentSlot.values():
		var id := DungeonTreasureCatalog.equipment_slot_id(slot)
		if not id.is_empty():
			_slots[id] = _add_spin(str({"weapon": "Оружие", "shield": "Щиты", "ring": "Кольца"}.get(id, EquipmentSlotRules.LABELS.get(id, id))), 0, 10, 0.01, true)
	_add_label("Источники наград")
	for definition in DungeonRewardPlacement._placement_sources():
		var check := CheckBox.new()
		check.text = definition.display_name
		check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		check.custom_minimum_size.y = TOUCH_HEIGHT
		check.button_pressed = true
		check.toggled.connect(_emit_changed.unbind(1))
		add_child(check)
		_sources[definition.source_id] = check


func _add_label(caption: String) -> void:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)


func _add_spin(caption: String, minimum: float, maximum: float, step: float, greater: bool = false) -> SpinBox:
	_add_label(caption)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.allow_greater = greater
	spin.custom_minimum_size.y = TOUCH_HEIGHT
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value_changed.connect(_emit_changed.unbind(1))
	spin.get_line_edit().text_changed.connect(_emit_changed.unbind(1))
	add_child(spin)
	return spin


func _add_setting(key: String, caption: String, minimum: float, maximum: float, step: float, greater: bool = false) -> void:
	_fields[key] = _add_spin(caption, minimum, maximum, step, greater)


func load_settings(settings: Dictionary) -> void:
	_loading = true
	for key in _fields:
		_set_spin_value(_fields[key], settings[key])
	for id in _categories:
		_set_spin_value(_categories[id], settings.category_weights.get(id, 0.0))
	for id in _slots:
		_set_spin_value(_slots[id], settings.equipment_slot_weights.get(id, 1.0))
	_category_defaults = settings.category_weights.duplicate()
	_slot_defaults = settings.equipment_slot_weights.duplicate()
	_item_limits = settings.item_limits.duplicate(true)
	for check: CheckBox in _sources.values():
		check.set_pressed_no_signal(true)
	_loading = false


func _set_spin_value(spin: SpinBox, value: float) -> void:
	spin.value = value
	spin.get_line_edit().text = str(spin.value)


func collect_settings() -> Dictionary:
	var settings := {"item_limits": _item_limits.duplicate(true)}
	for key in _fields:
		var spin: SpinBox = _fields[key]
		spin.apply()
		settings[key] = spin.value
	settings.category_weights = _collect_weights(_categories, _category_defaults, 0.0)
	settings.equipment_slot_weights = _collect_weights(_slots, _slot_defaults, 1.0)
	return settings


func _collect_weights(fields: Dictionary, original: Dictionary, fallback: float) -> Dictionary:
	var weights := {}
	for id in fields:
		var spin: SpinBox = fields[id]
		spin.apply()
		if original.has(id) or spin.value != fallback:
			weights[id] = spin.value
	return weights


func source_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in _sources:
		if _sources[id].button_pressed:
			ids.append(id)
	ids.sort()
	return ids


func _emit_changed() -> void:
	if not _loading:
		settings_changed.emit()


func select_sources(ids: Array[String]) -> void:
	_loading = true
	for id in _sources:
		_sources[id].set_pressed_no_signal(ids.is_empty() or id in ids)
	_loading = false
