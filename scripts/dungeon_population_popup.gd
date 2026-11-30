class_name DungeonPopulationPopup
extends MobileKeyboardPopup

signal draft_confirmed(source_state: Dictionary, parameters: DungeonPopulationParameters, draft: Dictionary, replace_editor: bool)

const TOUCH_HEIGHT := 44
const CAPACITY := DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE

var _source: DungeonMap
var _source_state: Dictionary = {}
var _source_is_current: Callable
var _profile_id := ""
var _profiles: Dictionary = {}
var _fields: Dictionary = {}
var _species: Dictionary = {}
var _profile_grid: GridContainer
var _mode: OptionButton
var _advanced_toggle: Button
var _advanced: VBoxContainer
var _scroll: ScrollContainer
var _main: BoxContainer
var _preview: DungeonPopulationPreview
var _preview_area: VBoxContainer
var _actions: GridContainer
var _status: Label
var _count: Label
var _seed: LineEdit
var _actual_seed: LineEdit
var _repeat: Button
var _confirm: Button
var _another: Button
var _draft: Dictionary = {}
var _parameters: DungeonPopulationParameters
var _replace_editor := false
var _request_id := 0
var _running_id := -1
var _pending: Dictionary = {}
var _thread: Thread
var _cancellation: GenerationCancellation
var _updating := false
var _confirming := false
var _last_seed := ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "DungeonPopulationPopup"
	_rng.randomize()
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#19232d")
	style.border_color = Color("#506473")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	panel.add_child(margin)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	var body := VBoxContainer.new()
	margin.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := Label.new()
	title.text = "Заселить монстрами"
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_advanced_toggle = _button(header, "Настройки", _toggle_advanced)
	_advanced_toggle.toggle_mode = true
	_advanced_toggle.icon = preload("res://assets/icons/commands/settings.png")
	_advanced_toggle.add_theme_constant_override("icon_max_width", 22)
	_main = BoxContainer.new()
	_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_main)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.scroll_deadzone = 12
	_main.add_child(_scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(fields)
	_profile_grid = GridContainer.new()
	_profile_grid.columns = 1
	fields.add_child(_profile_grid)
	for id in DungeonPopulationCatalog.list_ids():
		var profile := DungeonPopulationCatalog.definition(id)
		var button := _button(_profile_grid, profile.display_name, _select_profile.bind(id))
		button.toggle_mode = true
		_profiles[id] = button
	_mode = OptionButton.new()
	_mode.custom_minimum_size.y = TOUCH_HEIGHT
	_mode.add_item("Дополнить", 0)
	_mode.add_item("Заменить автоматических", 1)
	_mode.fit_to_longest_item = false
	_mode.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fields.add_child(_mode)
	_mode.item_selected.connect(_on_mode_selected)
	_advanced = VBoxContainer.new()
	fields.add_child(_advanced)
	_add_setting("density", "Плотность", 0, 1, 0.001)
	_add_setting("entrance_protection_distance", "Защита входа", 0, CAPACITY, 1)
	_add_setting("encounter_min_distance", "Дистанция встреч", 0, CAPACITY, 1)
	_add_setting("group_probability", "Вероятность группы", 0, 1, 0.01)
	_add_setting("max_group_size", "Размер группы", 1, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS, 1)
	_add_setting("max_monsters", "Лимит монстров", -1, CAPACITY, 1)
	_add_label(_advanced, "Бестиарий")
	for id in MonsterCatalog.list_placeable_ids():
		_add_species(id)
	_seed = LineEdit.new()
	_seed.name = "Seed"
	_seed.placeholder_text = "Случайный"
	_seed.custom_minimum_size.y = TOUCH_HEIGHT
	_add_field(_advanced, "Seed", _seed)
	_seed.text_changed.connect(_invalidate.unbind(1))
	_seed.text_submitted.connect(_request_generation.unbind(1))
	_actual_seed = LineEdit.new()
	_actual_seed.editable = false
	_actual_seed.custom_minimum_size.y = TOUCH_HEIGHT
	_add_field(_advanced, "Seed расстановки", _actual_seed)
	_repeat = _button(_advanced, "Повторить seed", _repeat_seed)
	_button(_advanced, "Применить настройки", _request_generation)
	_advanced.hide()
	_preview_area = VBoxContainer.new()
	_preview_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main.add_child(_preview_area)
	_preview = DungeonPopulationPreview.new()
	_preview.name = "Preview"
	_preview.custom_minimum_size.y = 80
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_area.add_child(_preview)
	_preview.set_preview_map(null)
	var legend := FlowContainer.new()
	_preview_area.add_child(legend)
	for entry in [["Сохранены", DungeonPopulationPreview.RETAINED_COLOR], ["Новые", DungeonPopulationPreview.NEW_COLOR], ["Заменяются", DungeonPopulationPreview.REPLACED_COLOR]]:
		var label := _add_label(legend, entry[0])
		label.add_theme_color_override("font_color", entry[1])
	_count = _add_label(_preview_area, "")
	_count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status = _add_label(_preview_area, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.hide()
	_actions = GridContainer.new()
	_actions.columns = 4
	body.add_child(_actions)
	_button(_actions, "Вписать", _preview.fit_to_view)
	_button(_actions, "Отмена", hide)
	_another = _button(_actions, "Другой вариант", _another_variant)
	_confirm = _button(_actions, "Подтвердить", _confirm_draft)
	_confirm.disabled = true
	popup_hide.connect(_on_hidden)
	get_tree().root.size_changed.connect(_resize_popup)
	size_changed.connect(_on_resized)


func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = TOUCH_HEIGHT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(action)
	parent.add_child(button)
	return button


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
	spin.value_changed.connect(_invalidate.unbind(1))
	spin.get_line_edit().text_changed.connect(_invalidate.unbind(1))
	return spin


func _add_setting(key: String, caption: String, minimum: float, maximum: float, step: float) -> void:
	var field := _spin(minimum, maximum, step)
	if key == "max_monsters":
		field.custom_arrow_step = 1
	_fields[key] = field
	_add_field(_advanced, caption, field)


func _add_species(id: String) -> void:
	var monster := MonsterCatalog.definition(id)
	var panel := VBoxContainer.new()
	_advanced.add_child(panel)
	var enabled := CheckBox.new()
	enabled.text = monster.display_name
	enabled.custom_minimum_size.y = TOUCH_HEIGHT
	enabled.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	enabled.icon = monster.icon
	enabled.add_theme_constant_override("icon_max_width", 24)
	panel.add_child(enabled)
	enabled.toggled.connect(_invalidate.unbind(1))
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


func open(source: DungeonMap, source_is_current: Callable) -> void:
	if visible or source == null:
		return
	_source = source.copy_for_population()
	_source_state = source.to_dict().duplicate(true)
	_source_is_current = source_is_current
	_last_seed = ""
	_updating = true
	_seed.clear()
	_actual_seed.clear()
	_mode.select(0)
	_advanced_toggle.set_pressed_no_signal(false)
	_advanced.hide()
	_scroll.scroll_vertical = 0
	_load_profile(DungeonPopulationCatalog.DEFAULT_PROFILE_ID)
	_updating = false
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.94)
	_layout(target)
	popup(Rect2i(Vector2i((available - Vector2(target)) * 0.5), target))
	size = target
	_request_generation()


func _load_profile(id: String) -> void:
	var profile := DungeonPopulationCatalog.definition(id)
	if profile == null:
		return
	_profile_id = id
	var previous := _updating
	_updating = true
	for profile_id in _profiles:
		_profiles[profile_id].set_pressed_no_signal(profile_id == id)
	var settings := profile.settings()
	for key in _fields:
		_set_spin_value(_fields[key], settings[key])
	for monster_id in _species:
		var row: Dictionary = _species[monster_id]
		var weight: float = settings["monster_weights"].get(monster_id, 0.0)
		row["enabled"].set_pressed_no_signal(weight > 0.0)
		_set_spin_value(row["weight"], weight if weight > 0.0 else 1.0)
		_set_spin_value(row["limit"], settings["monster_limits"].get(monster_id, -1))
	_updating = previous


func _set_spin_value(spin: SpinBox, value: float) -> void:
	spin.value = value
	spin.get_line_edit().text = str(spin.value)


func _select_profile(id: String) -> void:
	if not visible:
		return
	if id == _profile_id:
		_profiles[id].set_pressed_no_signal(true)
		return
	_load_profile(id)
	_request_generation()


func _on_mode_selected(_index: int) -> void:
	_request_generation()


func _toggle_advanced() -> void:
	_advanced.visible = _advanced_toggle.button_pressed


func _layout(target: Vector2i) -> void:
	var portrait := target.x < 440 or target.y > target.x
	_main.vertical = portrait
	_scroll.custom_minimum_size = Vector2(0, int(target.y * 0.31)) if portrait else Vector2(clampf(target.x * 0.39, 200, 320), 0)
	_scroll.size_flags_vertical = Control.SIZE_FILL if portrait else Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	_profile_grid.columns = 2 if portrait and target.x >= 300 else 1
	var compact_landscape := not portrait and target.y < 400
	_actions.columns = 4 if target.x >= 650 or compact_landscape else 2
	_another.text = "Вариант" if compact_landscape else "Другой вариант"
	_preview.custom_minimum_size.y = 60 if compact_landscape else 80
	if _keyboard_open:
		_scroll.custom_minimum_size = Vector2.ZERO
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _resize_popup() -> void:
	if not visible:
		return
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.94)
	_saved_size = target
	_saved_position = Vector2i((available - Vector2(target)) * 0.5)
	if not _keyboard_open:
		_layout(target)
		size = target
		position = _saved_position
		_preview.fit_to_view.call_deferred()


func _on_resized() -> void:
	if _keyboard_open:
		_layout(size)
		_ensure_focus_visible.call_deferred()


func _ensure_focus_visible() -> void:
	var focused := gui_get_focus_owner()
	if focused != null and _scroll.is_ancestor_of(focused):
		_scroll.ensure_control_visible(focused)


func _keyboard_layout_changed(opened: bool) -> void:
	_preview_area.visible = not opened
	_actions.visible = not opened
	_profile_grid.visible = not opened
	_mode.visible = not opened
	_layout(size if opened else _saved_size)
	_ensure_focus_visible.call_deferred()


func _collect_settings() -> Dictionary:
	var settings := {}
	for key in _fields:
		var spin: SpinBox = _fields[key]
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


func _invalidate() -> void:
	if _updating or not visible:
		return
	var had_preview := not _draft.is_empty()
	_clear_request()
	if had_preview:
		_preview.show_population(_source)


func _clear_request() -> void:
	_request_id += 1
	if _cancellation != null:
		_cancellation.cancel()
	_pending.clear()
	_draft.clear()
	_parameters = null
	_confirm.disabled = true
	_count.text = ""
	_actual_seed.clear()
	_set_status("")
	_repeat.disabled = _last_seed.is_empty()


func _set_status(message: String) -> void:
	_status.text = message
	_status.visible = not message.is_empty()


func _request_generation() -> void:
	if not visible or _source == null or _confirming:
		return
	_updating = true
	var settings := _collect_settings()
	_updating = false
	_clear_request()
	_preview.show_population(_source)
	var seed_text := _seed.text.strip_edges()
	if not seed_text.is_empty() and (not seed_text.is_valid_int() or str(int(seed_text)) != seed_text):
		_set_status("Недопустимый seed")
		return
	var prepared := DungeonPopulationParameters.prepare(_profile_id, settings)
	if not prepared["ok"]:
		_set_status("Недопустимые параметры")
		return
	if OS.has_feature("mobile"):
		var focused := gui_get_focus_owner()
		if focused != null:
			close_soft_keyboard(focused)
	var seed_value := int(seed_text) if not seed_text.is_empty() else (_rng.randi() | (_rng.randi() << 32))
	_pending = {"parameters": prepared["parameters"], "seed": seed_value, "replace": _mode.get_selected_id() == 1}
	_set_status("Генерация…")
	_start_pending()


func _another_variant() -> void:
	_seed.clear()
	_request_generation()


func _repeat_seed() -> void:
	if _last_seed.is_empty():
		return
	_seed.text = _last_seed
	_request_generation()


func _start_pending() -> void:
	if _thread != null or _pending.is_empty() or not visible:
		return
	var request := _pending
	_pending = {}
	_running_id = _request_id
	_parameters = request["parameters"]
	_replace_editor = request["replace"]
	_cancellation = GenerationCancellation.new()
	_thread = Thread.new()
	var entrances: Array[Vector2i] = []
	var reserved: Array[Vector2i] = []
	var error := _thread.start(DungeonPopulationService.generate.bind(_source, _parameters, request["seed"], _replace_editor, entrances, reserved, {}, _cancellation))
	if error != OK:
		_thread = null
		_cancellation = null
		_parameters = null
		_set_status("Не удалось запустить генерацию")


func _process(delta: float) -> void:
	super._process(delta)
	if _thread == null or _thread.is_alive():
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	_cancellation = null
	if visible and _running_id == _request_id:
		if result["ok"] and _preview.show_population(_source, result["draft"]):
			_draft = result["draft"]
			_last_seed = str(result["seed"])
			_actual_seed.text = _last_seed
			_repeat.disabled = false
			_count.text = "Новых: %d   Сохранено: %d   Замена: %d" % [_draft["placed_count"], _draft["retained_count"], result["validation"]["replaced_count"]]
			_set_status("")
			_confirm.disabled = false
		else:
			_set_status("Не удалось создать расстановку")
	_start_pending()


func _confirm_draft() -> void:
	if not visible or _confirming or _confirm.disabled or _draft.is_empty() or _parameters == null or _running_id != _request_id:
		return
	if not _source_is_current.is_valid() or not _source_is_current.call(_source_state):
		_invalidate()
		_set_status("Карта изменилась")
		return
	_confirming = true
	_confirm.disabled = true
	var draft := _draft.duplicate(true)
	var parameters := _parameters
	var source_state := _source_state.duplicate(true)
	var replace_editor := _replace_editor
	hide()
	draft_confirmed.emit(source_state, parameters, draft, replace_editor)
	_confirming = false


func _on_hidden() -> void:
	_clear_request()
	_source = null
	_source_state.clear()
	_source_is_current = Callable()
	_preview.show_population(null)


func _exit_tree() -> void:
	if _cancellation != null:
		_cancellation.cancel()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
