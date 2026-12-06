class_name DungeonRewardPopup
extends MobileKeyboardPopup

signal draft_confirmed(source_state: Dictionary, parameters: DungeonTreasureParameters, draft: Dictionary, replace_editor: bool)

const TOUCH_HEIGHT := 44

var _source: DungeonMap
var _source_state: Dictionary = {}
var _source_is_current: Callable
var _profile_id := ""
var _profiles: Dictionary = {}
var _profile_grid: GridContainer
var _mode: OptionButton
var _distribution: OptionButton
var _difficulty: OptionButton
var _advanced_toggle: Button
var _settings_form: DungeonTreasureSettingsForm
var _advanced: VBoxContainer
var _scroll: ScrollContainer
var _main: BoxContainer
var _preview: DungeonRewardPreview
var _preview_area: VBoxContainer
var _detail_panel: VBoxContainer
var _detail_text: RichTextLabel
var _actions: GridContainer
var _legend: FlowContainer
var _status: Label
var _count: Label
var _seed: LineEdit
var _actual_seed: LineEdit
var _repeat: Button
var _confirm: Button
var _another: Button
var _draft: Dictionary = {}
var _parameters: DungeonTreasureParameters
var _replace_editor := false
var _request_id := 0
var _running_id := -1
var _pending: Dictionary = {}
var _thread: Thread
var _cancellation: GenerationCancellation
var _updating := false
var _confirming := false
var _last_seed := ""
var _submitted_seed_text := ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "DungeonRewardPopup"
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
	title.text = "Наполнить объектами"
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
	for id in DungeonTreasureCatalog.list_ids():
		var profile := DungeonTreasureCatalog.definition(id)
		var button := _button(_profile_grid, profile.display_name, _select_profile.bind(id))
		button.toggle_mode = true
		_profiles[id] = button
	_distribution = DungeonPopulationSettingsForm.distribution_option()
	_add_field(fields, "Распределение", _distribution)
	_distribution.item_selected.connect(_on_distribution_selected)
	_difficulty = OptionButton.new()
	_difficulty.custom_minimum_size.y = TOUCH_HEIGHT
	_difficulty.fit_to_longest_item = false
	_difficulty.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for id in DungeonPopulationCatalog.list_ids():
		_difficulty.add_item(DungeonPopulationCatalog.definition(id).display_name)
		_difficulty.set_item_metadata(_difficulty.item_count - 1, id)
	_add_field(fields, "Сложность", _difficulty)
	_difficulty.item_selected.connect(_on_distribution_selected)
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
	_settings_form = DungeonTreasureSettingsForm.new()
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
	_preview = DungeonRewardPreview.new()
	_preview.name = "Preview"
	_preview.custom_minimum_size.y = 80
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_area.add_child(_preview)
	_preview.set_preview_map(null)
	_preview.reward_selected.connect(_show_reward_details)
	_detail_panel = VBoxContainer.new()
	_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_area.add_child(_detail_panel)
	_detail_text = RichTextLabel.new()
	_detail_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_panel.add_child(_detail_text)
	_button(_detail_panel, "Карта", _show_map)
	_detail_panel.hide()
	_legend = FlowContainer.new()
	_preview_area.add_child(_legend)
	for entry in [["Сохранены", DungeonRewardPreview.RETAINED_COLOR], ["Новые", DungeonRewardPreview.NEW_COLOR], ["Заменяются", DungeonRewardPreview.REPLACED_COLOR]]:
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
	DungeonPopulationSettingsForm.select_distribution(_distribution, "progressive")
	var configuration := source.random_population_configuration()
	var difficulty_id := DungeonPopulationCatalog.DEFAULT_PROFILE_ID
	if configuration.parameters != null:
		difficulty_id = configuration.parameters.to_dict().profile_id
	DungeonPopulationSettingsForm.select_distribution(_difficulty, difficulty_id)
	_advanced_toggle.set_pressed_no_signal(false)
	_advanced.hide()
	_scroll.scroll_vertical = 0
	_load_profile(DungeonTreasureCatalog.DEFAULT_PROFILE_ID)
	_updating = false
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.94)
	_layout(target)
	popup(Rect2i(Vector2i((available - Vector2(target)) * 0.5), target))
	size = target
	_request_generation()


func _load_profile(id: String) -> void:
	var profile := DungeonTreasureCatalog.definition(id)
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


func _on_distribution_selected(_index: int) -> void:
	_request_generation()


func _on_mode_selected(_index: int) -> void:
	_request_generation()


func _show_reward_details(placement: Dictionary) -> void:
	if not visible or _draft.is_empty():
		return
	_detail_text.text = DungeonRewardPreview.describe_reward(placement)
	_preview.hide()
	_detail_panel.show()


func _fit_preview() -> void:
	_show_map()
	_preview.fit_to_view()


func _show_map() -> void:
	_detail_panel.hide()
	_preview.show()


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
	_difficulty.visible = not opened
	_layout(size if opened else _saved_size)
	_ensure_focus_visible.call_deferred()


func _collect_settings() -> Dictionary:
	var settings := _settings_form.collect_settings()
	return settings


func _invalidate() -> void:
	if _updating or not visible:
		return
	var had_preview := not _draft.is_empty()
	_clear_request()
	if had_preview:
		_preview.show_rewards(_source)


func _clear_request() -> void:
	_request_id += 1
	if _cancellation != null:
		_cancellation.cancel()
	_pending.clear()
	_draft.clear()
	_parameters = null
	_confirm.disabled = true
	_count.text = ""
	_show_map()
	_detail_text.clear()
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
	_preview.show_rewards(_source)
	var seed_text := _seed.text.strip_edges()
	if not seed_text.is_empty() and (not seed_text.is_valid_int() or str(int(seed_text)) != seed_text):
		_set_status("Недопустимый seed")
		return
	var prepared := DungeonTreasureParameters.prepare(_profile_id, settings)
	var source_ids := _settings_form.source_ids()
	if source_ids.is_empty():
		_set_status("Нет выбранных источников")
		return
	if not prepared["ok"]:
		_set_status("Недопустимые параметры")
		return
	if OS.has_feature("mobile"):
		var focused := gui_get_focus_owner()
		if focused != null:
			close_soft_keyboard(focused)
	var seed_value := int(seed_text) if not seed_text.is_empty() else (_rng.randi() | (_rng.randi() << 32))
	_pending = {"parameters": prepared["parameters"], "seed": seed_value, "seed_text": seed_text, "replace": _mode.get_selected_id() == 1, "sources": source_ids, "distribution": DungeonPopulationSettingsForm.distribution_id(_distribution), "difficulty": DungeonPopulationSettingsForm.distribution_id(_difficulty)}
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
	_submitted_seed_text = request["seed_text"]
	_replace_editor = request["replace"]
	_cancellation = GenerationCancellation.new()
	DungeonRewardService.prepare()
	_thread = Thread.new()
	var entrances: Array[Vector2i] = []
	var reserved: Array[Vector2i] = []
	var error := _thread.start(DungeonRewardService.generate.bind(_source, _parameters, request["seed"], _replace_editor, request["difficulty"], request["distribution"], null, DungeonHeroForecast.PROFILE, entrances, reserved, _cancellation, {}, request["sources"]))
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
		if not _source_is_current.is_valid() or not _source_is_current.call(_source_state):
			_set_status("Карта изменилась")
		elif result["ok"] and result.get("validation", {}).get("ok", false) and _preview.show_rewards(_source, result["draft"]):
			_draft = result["draft"]
			_last_seed = str(result["seed"])
			_actual_seed.text = _last_seed
			_repeat.disabled = false
			var diagnostics: Dictionary = _draft.diagnostics
			_count.text = "Новых: %d   Сохранено: %d   Замена: %d\nЦенность: %.2f / %.2f" % [diagnostics.placed_count, diagnostics.retained_count, _draft.replace_ids.size(), diagnostics.placed_value, diagnostics.available]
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
	_updating = true
	var prepared := DungeonTreasureParameters.prepare(_profile_id, _collect_settings())
	_updating = false
	if not prepared.ok or prepared.parameters.to_dict() != _draft.parameters or _settings_form.source_ids() != _draft.source_ids or DungeonPopulationSettingsForm.distribution_id(_distribution) != _draft.distribution_id or DungeonPopulationSettingsForm.distribution_id(_difficulty) != _draft.population_profile_id or (_mode.get_selected_id() == 1) != _draft.replace_editor or _seed.text.strip_edges() != _submitted_seed_text:
		_invalidate()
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
	if visible:
		return
	_clear_request()
	_source = null
	_source_state.clear()
	_source_is_current = Callable()
	_preview.show_rewards(null)


func _exit_tree() -> void:
	if _cancellation != null:
		_cancellation.cancel()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
