class_name DungeonTrapPopup
extends MobileKeyboardPopup

signal draft_confirmed(source_state: Dictionary, parameters: DungeonTrapParameters, draft: Dictionary, replace_editor: bool)

const TOUCH_HEIGHT := 44

var _source: DungeonMap
var _source_state: Dictionary = {}
var _source_is_current: Callable
var _profile_id := ""
var _profiles: Dictionary = {}
var _profile_grid: GridContainer
var _mode: OptionButton
var _advanced_toggle: Button
var _settings_form: DungeonTrapSettingsForm
var _advanced: VBoxContainer
var _scroll: ScrollContainer
var _main: BoxContainer
var _preview: DungeonTrapPreview
var _preview_area: VBoxContainer
var _actions: GridContainer
var _legend: FlowContainer
var _status: Label
var _count: Label
var _seed: LineEdit
var _actual_seed: LineEdit
var _repeat: Button
var _another: Button
var _confirm: Button
var _draft: Dictionary = {}
var _parameters: DungeonTrapParameters
var _replace_editor := false
var _request_id := 0
var _running_id := -1
var _pending: Dictionary = {}
var _thread: Thread
var _cancellation: GenerationCancellation
var _updating := false
var _last_seed := ""
var _submitted_seed_text := ""
var _rng := RandomNumberGenerator.new()
var _stale_check_time := 0.0
var _source_stale := false


func _ready() -> void:
	name = "DungeonTrapPopup"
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
	title.text = "Расставить ловушки"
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
	for id in DungeonTrapCatalog.list_ids():
		var profile := DungeonTrapCatalog.definition(id)
		var button := _button(_profile_grid, profile.display_name, _select_profile.bind(id))
		button.toggle_mode = true
		_profiles[id] = button
	_mode = OptionButton.new()
	_mode.custom_minimum_size.y = TOUCH_HEIGHT
	_mode.add_item("Дополнить", 0)
	_mode.add_item("Заменить автоматические", 1)
	_mode.fit_to_longest_item = false
	_mode.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fields.add_child(_mode)
	_mode.item_selected.connect(_on_mode_selected)
	_advanced = VBoxContainer.new()
	fields.add_child(_advanced)
	_settings_form = DungeonTrapSettingsForm.new()
	_advanced.add_child(_settings_form)
	_settings_form.settings_changed.connect(_invalidate)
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
	_preview = DungeonTrapPreview.new()
	_preview.name = "Preview"
	_preview.custom_minimum_size.y = 80
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_area.add_child(_preview)
	_preview.set_preview_map(null)
	_legend = FlowContainer.new()
	_preview_area.add_child(_legend)
	for entry in [["Сохранены", DungeonTrapPreview.RETAINED_COLOR], ["Новые", DungeonTrapPreview.NEW_COLOR], ["Заменяются", DungeonTrapPreview.REPLACED_COLOR]]:
		var label := _add_label(_legend, entry[0])
		label.add_theme_color_override("font_color", entry[1])
	_count = _add_label(_preview_area, "")
	_count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status = _add_label(_preview_area, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.hide()
	_actions = GridContainer.new()
	_actions.columns = 4
	body.add_child(_actions)
	_button(_actions, "Вписать", _fit_preview)
	_button(_actions, "Отмена", hide)
	_another = _button(_actions, "Другой вариант", _another_variant)
	_another.icon = preload("res://assets/icons/commands/random_action.png")
	_confirm = _button(_actions, "Расставить", _confirm_draft)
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


func open(source: DungeonMap, source_is_current: Callable) -> void:
	if visible or source == null:
		return
	_source = source.copy_for_population()
	_source_state = source.to_dict().duplicate(true)
	_source_is_current = source_is_current
	_last_seed = ""
	_source_stale = false
	_stale_check_time = 0.0
	_another.disabled = false
	_updating = true
	_seed.clear()
	_actual_seed.clear()
	_mode.select(0)
	_advanced_toggle.set_pressed_no_signal(false)
	_advanced.hide()
	_scroll.scroll_vertical = 0
	_load_profile(DungeonTrapCatalog.DEFAULT_PROFILE_ID)
	_updating = false
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.94)
	_layout(target)
	popup(Rect2i(Vector2i((available - Vector2(target)) * 0.5), target))
	size = target
	_request_generation()


func _load_profile(id: String) -> void:
	var profile := DungeonTrapCatalog.definition(id)
	if profile == null:
		return
	_profile_id = id
	var previous := _updating
	_updating = true
	for profile_id in _profiles:
		_profiles[profile_id].set_pressed_no_signal(profile_id == id)
	var settings := profile.settings()
	_settings_form.load_settings(settings)
	_updating = previous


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


func _fit_preview() -> void:
	_preview.fit_to_view()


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
	_actions.columns = 2 if portrait else 4
	_another.text = "Вариант" if compact_landscape else "Другой вариант"
	_preview.custom_minimum_size.y = 60 if compact_landscape else 80
	for index in range(_legend.get_child_count()):
		var label: Label = _legend.get_child(index)
		label.text = (["Старые", "Новые", "Замена"] if compact_landscape else ["Сохранены", "Новые", "Заменяются"])[index]
		if compact_landscape:
			label.add_theme_font_size_override("font_size", 12)
		else:
			label.remove_theme_font_size_override("font_size")
	for label in [_count, _status]:
		if compact_landscape:
			label.add_theme_font_size_override("font_size", 12)
		else:
			label.remove_theme_font_size_override("font_size")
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
	var settings := _settings_form.collect_settings()
	return settings


func _invalidate() -> void:
	if _updating or not visible or _source_stale:
		return
	var had_preview := not _draft.is_empty()
	_clear_request()
	if had_preview:
		_preview.show_traps(_source)


func _clear_request() -> void:
	_request_id += 1
	if _cancellation != null:
		_cancellation.cancel()
	_pending.clear()
	_draft.clear()
	_confirm.disabled = true
	_parameters = null
	_count.text = ""
	_actual_seed.clear()
	_set_status("")
	_repeat.disabled = _last_seed.is_empty()


func _set_status(message: String) -> void:
	_status.text = message
	_status.visible = not message.is_empty()


func _request_generation() -> void:
	if not visible or _source == null or _source_stale:
		return
	if not _check_source():
		return
	_updating = true
	var settings := _collect_settings()
	_updating = false
	_clear_request()
	_preview.show_traps(_source)
	var seed_text := _seed.text.strip_edges()
	if not seed_text.is_empty() and (not seed_text.is_valid_int() or str(int(seed_text)) != seed_text):
		_set_status("Недопустимый seed")
		return
	var prepared := DungeonTrapParameters.prepare(_profile_id, settings)
	if not prepared["ok"]:
		_set_status("Недопустимые параметры")
		return
	if OS.has_feature("mobile"):
		var focused := gui_get_focus_owner()
		if focused != null:
			close_soft_keyboard(focused)
	var seed_value := int(seed_text) if not seed_text.is_empty() else (_rng.randi() | (_rng.randi() << 32))
	_submitted_seed_text = seed_text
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
	DungeonTrapGenerationService.prepare()
	_thread = Thread.new()
	var entrances: Array[Vector2i] = []
	var reserved: Array[Vector2i] = []
	var error := _thread.start(DungeonTrapGenerationService.generate.bind(_source, _parameters, request["seed"], null, DungeonHeroForecast.PROFILE, entrances, reserved, _cancellation, _replace_editor))
	if error != OK:
		_thread = null
		_cancellation = null
		_parameters = null
		_set_status("Не удалось запустить генерацию")


func _process(delta: float) -> void:
	super._process(delta)
	if visible and not _source_stale:
		_stale_check_time += delta
		if _stale_check_time >= 0.25:
			_stale_check_time = 0.0
			_check_source()
	if _thread == null or _thread.is_alive():
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	_cancellation = null
	if visible and _running_id == _request_id and _check_source():
		if result["ok"] and result.get("validation", {}).get("ok", false) and _preview.show_traps(_source, result["draft"]):
			_draft = result["draft"]
			_last_seed = str(result["seed"])
			_actual_seed.text = _last_seed
			_repeat.disabled = false
			_count.text = "Новых: %d (на дверях: %d)\nСохранено: %d   Замена: %d" % [_draft.placed_count, _draft.door_traps.size(), _preview._retained.size(), _draft.replace_floor_ids.size() + _draft.replace_door_ids.size()]
			_set_status("")
			_confirm.disabled = false
		else:
			_set_status("Не удалось создать расстановку")
	_start_pending()


func _confirm_draft() -> void:
	if not visible or _confirm.disabled or _draft.is_empty() or _parameters == null or _running_id != _request_id or _thread != null:
		return
	if not _check_source():
		return
	_updating = true
	var prepared := DungeonTrapParameters.prepare(_profile_id, _collect_settings())
	_updating = false
	if not prepared.ok or prepared.parameters.to_dict() != _parameters.to_dict() or (_mode.get_selected_id() == 1) != _replace_editor or _seed.text.strip_edges() != _submitted_seed_text:
		_invalidate()
		return
	_confirm.disabled = true
	var draft := _draft.duplicate(true)
	var parameters := _parameters
	var source_state := _source_state.duplicate(true)
	var replace_editor := _replace_editor
	draft_confirmed.emit(source_state, parameters, draft, replace_editor)
	hide()


func _check_source() -> bool:
	if _source_stale:
		return false
	if _source_is_current.is_valid() and _source_is_current.call(_source_state):
		return true
	_source_stale = true
	_clear_request()
	_preview.show_traps(null)
	_another.disabled = true
	_repeat.disabled = true
	_set_status("Карта изменилась")
	return false


func _on_hidden() -> void:
	if visible:
		return
	_clear_request()
	_source = null
	_source_state.clear()
	_source_is_current = Callable()
	_preview.show_traps(null)


func _exit_tree() -> void:
	if _cancellation != null:
		_cancellation.cancel()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
