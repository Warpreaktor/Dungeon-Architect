class_name DungeonGenerationPopup
extends MobileKeyboardPopup

signal creation_requested(draft: DungeonGenerationDraft)
signal discard_confirmed(draft: DungeonGenerationDraft)

const PROFILE_SAMPLE_SEED := 42
const PROFILE_SAMPLE_SIZE := 32
const SIZE_PRESET_LABELS := {"small": "Маленький", "medium": "Средний", "large": "Большой"}
const FIELDS_WIDTH := 280
const TOUCH_HEIGHT := 48
const PREVIEW_MIN_WIDTH := 160
const MIN_FIELDS_WIDTH := 180

var _profile_id: String
var _profile_cards: Dictionary = {}
var _profile_list: GridContainer
var _size_cards: Dictionary = {}
var _size_list: GridContainer
var _advanced_toggle: Button
var _advanced: VBoxContainer
var _exact_dimensions: BoxContainer
var _seed_row: BoxContainer
var _width: SpinBox
var _height: SpinBox
var _seed: LineEdit
var _dense: CheckBox
var _preview_area: Control
var _preview: DungeonCanvas
var _status_overlay: CenterContainer
var _status: Label
var _actual_seed: LineEdit
var _copy_seed: Button
var _generate: Button
var _repeat_seed: Button
var _last_requested_seed: String = ""
var _creation_in_progress: bool = false
var _create: Button
var _fit: Button
var _draft: DungeonGenerationDraft
var _thread: Thread
var _cancellation: DungeonGenerationService.Cancellation
var _last_hidden_frame: int = -1
var _reopen_pending: bool = false
var _request_id: int = 0
var _running_id: int = -1
var _pending: DungeonGenerationParameters
var _updating_fields: bool = false
var _parameters_dirty: bool = false
var _main: BoxContainer
var _fields_scroll: ScrollContainer
var _fields: VBoxContainer
var _actions: GridContainer
var _title: Label
var _margin: MarginContainer
var _discard_confirmation: GameConfirmationDialog
var _discard_confirmation_draft: DungeonGenerationDraft


func _ready() -> void:
	name = "DungeonGenerationPopup"
	size = Vector2i(get_tree().root.get_visible_rect().size * 0.92)
	var background := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#19232d")
	style.border_color = Color("#506473")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	background.add_theme_stylebox_override("panel", style)
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin = MarginContainer.new()
	background.add_child(_margin)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_margin.add_theme_constant_override(side, 12)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_margin.add_child(body)
	_title = Label.new()
	_title.text = "Создать лабиринт"
	_title.add_theme_font_size_override("font_size", 22)
	var header := HBoxContainer.new()
	body.add_child(header)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_title)
	_advanced_toggle = _button(header, "Настройки", _toggle_advanced)
	_advanced_toggle.name = "AdvancedSettings"
	_advanced_toggle.icon = preload("res://assets/icons/commands/settings.png")
	_advanced_toggle.add_theme_constant_override("icon_max_width", 24)
	_advanced_toggle.toggle_mode = true
	_main = BoxContainer.new()
	_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main.add_theme_constant_override("separation", 12)
	body.add_child(_main)
	_fields_scroll = ScrollContainer.new()
	_fields_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fields_scroll.follow_focus = true
	_fields_scroll.scroll_deadzone = 12
	_fields_scroll.resized.connect(_on_fields_resized)
	_fields_scroll.get_v_scroll_bar().changed.connect(_on_fields_resized)
	_fields_scroll.custom_minimum_size.x = FIELDS_WIDTH
	_main.add_child(_fields_scroll)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 4)
	_fields_scroll.add_child(_fields)
	_profile_list = GridContainer.new()
	_profile_list.name = "Profiles"
	_profile_list.columns = 1
	_profile_list.add_theme_constant_override("h_separation", 6)
	_profile_list.add_theme_constant_override("v_separation", 4)
	_add_field(_fields, "Характер", _profile_list)
	for id in DungeonGenerationCatalog.list_ids():
		var definition := DungeonGenerationCatalog.definition(id)
		var card := Button.new()
		card.name = id
		card.text = definition.display_name
		card.toggle_mode = true
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		card.expand_icon = true
		card.add_theme_constant_override("icon_max_width", 60)
		card.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card.icon = _profile_thumbnail(id, definition)
		var selected_style := style.duplicate() as StyleBoxFlat
		selected_style.bg_color = Color("#29465b")
		selected_style.border_color = Color("#83c9f0")
		selected_style.set_border_width_all(2)
		card.add_theme_stylebox_override("pressed", selected_style)
		card.add_theme_stylebox_override("hover_pressed", selected_style)
		card.pressed.connect(_on_profile_selected.bind(id))
		_profile_list.add_child(card)
		_profile_cards[id] = card
	_layout_profile_cards(1)
	_size_list = GridContainer.new()
	_size_list.name = "SizePresets"
	_size_list.columns = SIZE_PRESET_LABELS.size()
	_size_list.add_theme_constant_override("h_separation", 4)
	_add_field(_fields, "Размер", _size_list)
	for id in SIZE_PRESET_LABELS:
		var card := Button.new()
		card.name = id
		card.text = SIZE_PRESET_LABELS[id]
		card.toggle_mode = true
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 54)
		card.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card.add_theme_font_size_override("font_size", 14)
		card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var selected_style := style.duplicate() as StyleBoxFlat
		selected_style.bg_color = Color("#29465b")
		selected_style.border_color = Color("#83c9f0")
		selected_style.set_border_width_all(2)
		card.add_theme_stylebox_override("pressed", selected_style)
		card.add_theme_stylebox_override("hover_pressed", selected_style)
		card.pressed.connect(_on_size_selected.bind(id))
		_size_list.add_child(card)
		_size_cards[id] = card
	_advanced = VBoxContainer.new()
	_advanced.name = "AdvancedParameters"
	_fields.add_child(_advanced)
	_exact_dimensions = BoxContainer.new()
	_advanced.add_child(_exact_dimensions)
	_width = _dimension(_exact_dimensions, "Width", "Ширина")
	_height = _dimension(_exact_dimensions, "Height", "Высота")
	_advanced.hide()
	_dense = CheckBox.new()
	_dense.name = "Dense"
	_dense.text = "Плотная застройка"
	_dense.custom_minimum_size.y = TOUCH_HEIGHT
	_advanced.add_child(_dense)
	_dense.toggled.connect(_parameters_changed.unbind(1))
	_seed = LineEdit.new()
	_seed.name = "Seed"
	_seed.placeholder_text = "Случайный"
	_seed.custom_minimum_size.y = TOUCH_HEIGHT
	_add_field(_advanced, "Seed", _seed)
	_actual_seed = LineEdit.new()
	_actual_seed.name = "ActualSeed"
	_actual_seed.editable = false
	_actual_seed.custom_minimum_size.y = TOUCH_HEIGHT
	_actual_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_row = BoxContainer.new()
	_add_field(_advanced, "Seed карты", _seed_row)
	_seed_row.add_child(_actual_seed)
	_copy_seed = _button(_seed_row, "Копировать", _copy_actual_seed)
	_copy_seed.name = "CopyActualSeed"
	_repeat_seed = _button(_advanced, "Применить параметры", _request_generation)
	_repeat_seed.name = "ApplyGenerationParameters"
	_width.value_changed.connect(_parameters_changed.unbind(1))
	_width.get_line_edit().text_changed.connect(_parameters_changed.unbind(1))
	_height.value_changed.connect(_parameters_changed.unbind(1))
	_height.get_line_edit().text_changed.connect(_parameters_changed.unbind(1))
	_seed.text_changed.connect(_parameters_changed.unbind(1))
	_seed.text_submitted.connect(_request_generation.unbind(1))
	_preview_area = Control.new()
	_preview_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_area.custom_minimum_size.y = 80
	_preview_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main.add_child(_preview_area)
	_preview = DungeonCanvas.new()
	_preview.name = "Preview"
	_preview_area.add_child(_preview)
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview.set_preview_map(null)
	_status_overlay = CenterContainer.new()
	_status_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_area.add_child(_status_overlay)
	_status_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var status_panel := PanelContainer.new()
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_overlay.add_child(status_panel)
	var status_style := style.duplicate() as StyleBoxFlat
	status_style.content_margin_left = 12
	status_style.content_margin_right = 12
	status_style.content_margin_top = 8
	status_style.content_margin_bottom = 8
	status_panel.add_theme_stylebox_override("panel", status_style)
	_status = Label.new()
	_status.name = "GenerationStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.add_child(_status)
	_preview_area.resized.connect(_resize_status)
	_set_status("")
	_actions = GridContainer.new()
	_actions.columns = 4
	_actions.add_theme_constant_override("h_separation", 8)
	_actions.add_theme_constant_override("v_separation", 6)
	body.add_child(_actions)
	_fit = _button(_actions, "Вписать", _preview.fit_to_view)
	_button(_actions, "Отмена", hide).name = "CancelGeneration"
	_generate = _button(_actions, "Другой вариант", _request_another_variant)
	_generate.icon = preload("res://assets/icons/commands/random_action.png")
	_generate.name = "AnotherVariant"
	_create = _button(_actions, "Создать карту", _request_creation)
	_create.name = "CreateMap"
	for button: Button in _actions.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_discard_confirmation = GameConfirmationDialog.new()
	_discard_confirmation.confirmed.connect(_confirm_discard)
	_discard_confirmation.canceled.connect(_cancel_discard)
	add_child(_discard_confirmation)
	popup_hide.connect(_on_popup_hidden)
	get_tree().root.size_changed.connect(_on_root_resized)
	size_changed.connect(_on_popup_resized)
	_update_actions()


func _add_field(parent: Container, caption: String, control: Control) -> void:
	var field := VBoxContainer.new()
	parent.add_child(field)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label := Label.new()
	label.text = caption
	field.add_child(label)
	field.add_child(control)


func _dimension(parent: Container, field_name: String, caption: String) -> SpinBox:
	var field := SpinBox.new()
	field.name = field_name
	field.step = 1
	field.max_value = DungeonMap.MAX_SIZE
	field.custom_minimum_size = Vector2(84, TOUCH_HEIGHT)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field(parent, caption, field)
	return field


func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = TOUCH_HEIGHT
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _on_popup_hidden() -> void:
	_last_hidden_frame = Engine.get_process_frames()
	_discard()


func _reopen_after_hide() -> void:
	await get_tree().process_frame
	_reopen_pending = false
	if is_inside_tree() and not visible:
		open()


func open() -> void:
	if _creation_in_progress or _discard_confirmation_draft != null or visible or _reopen_pending:
		return
	if _last_hidden_frame == Engine.get_process_frames():
		_reopen_pending = true
		_reopen_after_hide()
		return
	_discard()
	_updating_fields = true
	var default_id := DungeonGenerationCatalog.DEFAULT_PROFILE_ID
	if not _profile_cards.has(default_id):
		default_id = str(_profile_cards.keys()[0]) if not _profile_cards.is_empty() else ""
	_select_profile(default_id)
	var profile := _selected_profile()
	if profile != null:
		_update_dimension_limits(profile)
		_set_dimensions(profile.default_size)
		_refresh_size_cards(profile)
	_advanced_toggle.set_pressed_no_signal(false)
	_advanced.hide()
	_fields_scroll.scroll_vertical = 0
	_seed.clear()
	_dense.set_pressed_no_signal(false)
	_parameters_dirty = false
	_updating_fields = false
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.92)
	_update_layout(target)
	popup(Rect2i(Vector2i((available - Vector2(target)) * 0.5), target))
	size = target
	_request_generation()


func _update_layout(target: Vector2i) -> void:
	var padding := 8 if target.x < FIELDS_WIDTH * 2 else 10
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_margin.add_theme_constant_override(side, padding)
	var inner_width := maxi(1, target.x - padding * 2 - 8)
	_advanced_toggle.text = "Настройки" if inner_width >= FIELDS_WIDTH + 160 else ""
	_title.add_theme_font_size_override("font_size", 18 if inner_width < 510 else 22)
	if _keyboard_open:
		_main.vertical = false
		_fields_scroll.custom_minimum_size = Vector2.ZERO
		_fields_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fields_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_layout_advanced(inner_width)
		return
	var separation := _main.get_theme_constant("separation")
	_main.vertical = inner_width < MIN_FIELDS_WIDTH + PREVIEW_MIN_WIDTH + separation or target.y > target.x
	var fields_width := clampi(int(inner_width * 0.4), MIN_FIELDS_WIDTH, FIELDS_WIDTH)
	_fields_scroll.custom_minimum_size.x = 0 if _main.vertical else fields_width
	_fields_scroll.size_flags_horizontal = Control.SIZE_FILL
	_fields_scroll.size_flags_vertical = Control.SIZE_FILL
	var columns := clampi(int(inner_width / 132.0), 1, maxi(1, _profile_cards.size())) if _main.vertical else 1
	_layout_profile_cards(columns)
	var rows := ceili(float(_profile_cards.size()) / columns)
	var choices_height := rows * (88 if columns > 1 else 64) + maxi(0, rows - 1) * 4 + 156
	var choices_share := 0.30 if columns < _profile_cards.size() else 0.40
	_fields_scroll.custom_minimum_size.y = mini(choices_height, int(target.y * choices_share)) if _main.vertical else 0
	var action_width := 0
	for button: Button in _actions.get_children():
		var font := button.get_theme_font("font")
		var font_size := button.get_theme_font_size("font_size")
		action_width = maxi(action_width, ceili(font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 20)
	var action_gap := _actions.get_theme_constant("h_separation")
	_actions.columns = 4 if inner_width >= action_width * 4 + action_gap * 3 else 2
	var choices_width := inner_width if _main.vertical else fields_width
	_size_list.columns = SIZE_PRESET_LABELS.size() if choices_width >= FIELDS_WIDTH - 10 else 1
	for card: Button in _size_cards.values():
		var stacked := _size_list.columns == 1
		card.custom_minimum_size.y = TOUCH_HEIGHT if stacked else 54
		card.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if stacked else HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER if stacked else VERTICAL_ALIGNMENT_TOP
	_layout_advanced(choices_width)


func _layout_advanced(available_width: int) -> void:
	_exact_dimensions.vertical = available_width < 220
	_seed_row.vertical = available_width < 270


func _on_root_resized() -> void:
	if not visible:
		return
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.92)
	_saved_size = target
	_saved_position = Vector2i((available - Vector2(target)) * 0.5)
	if _keyboard_open:
		return
	_update_layout(target)
	size = target
	position = Vector2i((available - Vector2(target)) * 0.5)
	_preview.fit_to_view.call_deferred()


func _on_popup_resized() -> void:
	if _keyboard_open:
		_update_layout(size)
		_ensure_keyboard_focus.call_deferred()


func _on_fields_resized() -> void:
	if _keyboard_open:
		_ensure_keyboard_focus.call_deferred()


func _ensure_keyboard_focus() -> void:
	if not visible or not _keyboard_open:
		return
	var focused := gui_get_focus_owner()
	if focused != null and _advanced.is_ancestor_of(focused):
		_fields_scroll.ensure_control_visible(focused)


func _keyboard_layout_changed(opened: bool) -> void:
	_preview_area.visible = not opened
	_actions.visible = not opened
	_profile_list.get_parent().visible = not opened
	_size_list.get_parent().visible = not opened
	if opened:
		_update_layout(size)
		_ensure_keyboard_focus.call_deferred()
	else:
		_update_layout(_saved_size)
		_preview.fit_to_view.call_deferred()


func _profile_thumbnail(id: String, profile: DungeonGenerationProfile) -> Texture2D:
	var sample_size := Vector2i(
		clampi(profile.default_size.x, profile.minimum_size, maxi(profile.minimum_size, PROFILE_SAMPLE_SIZE)),
		clampi(profile.default_size.y, profile.minimum_size, maxi(profile.minimum_size, PROFILE_SAMPLE_SIZE)))
	var prepared := DungeonGenerationParameters.prepare(sample_size, id, PROFILE_SAMPLE_SEED)
	if not prepared["ok"]:
		return null
	var result := DungeonGenerationService.generate(prepared["parameters"])
	if not result["ok"]:
		return null
	var map: DungeonMap = result["draft"].map_data
	var image := Image.create(map.width, map.height, false, Image.FORMAT_RGB8)
	image.fill(Color("#17212a"))
	for y in range(map.height):
		for x in range(map.width):
			if map.get_terrain(x, y) == "floor":
				image.set_pixel(x, y, Color("#d0bf9e"))
	return ImageTexture.create_from_image(image)


func _layout_profile_cards(columns: int) -> void:
	_profile_list.columns = columns
	var horizontal := columns > 1
	for card: Button in _profile_cards.values():
		card.custom_minimum_size = Vector2(0, 88 if horizontal else 64)
		card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if horizontal else HORIZONTAL_ALIGNMENT_LEFT
		card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if horizontal else VERTICAL_ALIGNMENT_CENTER
		card.alignment = HORIZONTAL_ALIGNMENT_CENTER if horizontal else HORIZONTAL_ALIGNMENT_LEFT


func _select_profile(id: String) -> void:
	_profile_id = id
	for card_id in _profile_cards:
		var card: Button = _profile_cards[card_id]
		card.set_pressed_no_signal(card_id == id)


func _selected_profile() -> DungeonGenerationProfile:
	return DungeonGenerationCatalog.definition(_profile_id) if not _profile_id.is_empty() else null


func _update_dimension_limits(profile: DungeonGenerationProfile) -> void:
	_width.min_value = profile.minimum_size
	_height.min_value = profile.minimum_size


func _on_profile_selected(id: String) -> void:
	if not visible or _creation_in_progress or _discard_confirmation_draft != null or not _profile_cards.has(id):
		return
	var changed := id != _profile_id
	_select_profile(id)
	if not changed:
		return
	var profile := _selected_profile()
	if profile != null:
		_updating_fields = true
		_apply_dimensions()
		_update_dimension_limits(profile)
		_set_dimensions(Vector2i(int(_width.value), int(_height.value)))
		_refresh_size_cards(profile)
		_updating_fields = false
	_request_generation()


func _apply_dimensions() -> void:
	if _advanced.is_visible_in_tree():
		_width.apply()
		_height.apply()
	_set_dimensions(Vector2i(int(_width.value), int(_height.value)))


func _set_dimensions(dimensions: Vector2i) -> void:
	_width.set_value_no_signal(dimensions.x)
	_height.set_value_no_signal(dimensions.y)
	_width.get_line_edit().text = str(int(_width.value))
	_height.get_line_edit().text = str(int(_height.value))


func _refresh_size_cards(profile: DungeonGenerationProfile) -> void:
	var presets := profile.size_presets()
	var largest: Vector2i = presets["large"]
	for id in _size_cards:
		var card: Button = _size_cards[id]
		card.icon = _size_icon(presets[id], largest)
	_sync_size_cards()


func _size_icon(dimensions: Vector2i, largest: Vector2i) -> Texture2D:
	var image := Image.create(28, 26, false, Image.FORMAT_RGBA8)
	var extent := Vector2i(Vector2(dimensions) / float(maxi(largest.x, largest.y)) * 24.0).clamp(Vector2i(10, 10), Vector2i(24, 24))
	var origin := (Vector2i(image.get_width(), image.get_height()) - extent) / 2
	image.fill_rect(Rect2i(origin, extent), Color("#d0bf9e"))
	image.fill_rect(Rect2i(origin + Vector2i.ONE, extent - Vector2i(2, 2)), Color("#405363"))
	return ImageTexture.create_from_image(image)


func _sync_size_cards() -> void:
	var profile := _selected_profile()
	if profile == null:
		return
	var dimensions := Vector2i(int(_width.value), int(_height.value))
	var presets := profile.size_presets()
	var selected := ""
	for id in ["medium", "small", "large"]:
		if presets[id] == dimensions:
			selected = id
			break
	for id in _size_cards:
		_size_cards[id].set_pressed_no_signal(id == selected)


func _on_size_selected(id: String) -> void:
	if not visible or _creation_in_progress or _discard_confirmation_draft != null or not _size_cards.has(id):
		return
	var profile := _selected_profile()
	if profile == null:
		return
	var dimensions: Vector2i = profile.size_presets()[id]
	_updating_fields = true
	_apply_dimensions()
	var changed := dimensions != Vector2i(int(_width.value), int(_height.value))
	_set_dimensions(dimensions)
	_sync_size_cards()
	_updating_fields = false
	if changed or (_draft == null and _pending == null and (_thread == null or _running_id != _request_id)):
		_request_generation()


func _toggle_advanced() -> void:
	if _advanced_toggle.button_pressed:
		_set_dimensions(Vector2i(int(_width.value), int(_height.value)))
		_advanced.show()
		_scroll_to_advanced.call_deferred()
	else:
		_apply_dimensions()
		_advanced.hide()
		if _keyboard_open:
			DisplayServer.virtual_keyboard_hide()
		_fields_scroll.scroll_vertical = 0
		if _parameters_dirty:
			_request_generation()
	_sync_size_cards()


func _scroll_to_advanced() -> void:
	if _advanced.is_visible_in_tree():
		_fields_scroll.ensure_control_visible(_exact_dimensions)


func _copy_actual_seed() -> void:
	if not _copy_seed.disabled:
		DisplayServer.clipboard_set(_actual_seed.text)


func _parameters_changed() -> void:
	if _updating_fields:
		return
	_parameters_dirty = true
	_sync_size_cards()
	_discard()


func _discard() -> void:
	_cancel_discard()
	_discard_confirmation.hide()
	_request_id += 1
	if _cancellation != null:
		_cancellation.cancel()
	_pending = null
	_draft = null
	_preview.set_preview_map(null)
	_actual_seed.clear()
	_set_status("")
	_update_actions()


func _resize_status() -> void:
	_status.custom_minimum_size.x = clampf(_preview_area.size.x - 32.0, 0.0, 320.0)


func _set_status(message: String) -> void:
	_status.remove_theme_color_override("font_color")
	_status.text = message
	_status_overlay.visible = not message.is_empty()
	if _status_overlay.visible:
		_resize_status()


func _request_another_variant() -> void:
	if not visible or _creation_in_progress or _discard_confirmation_draft != null:
		return
	var previous_input := _seed.text.strip_edges()
	_seed.clear()
	_request_generation(true, previous_input)


func _request_generation(fresh_seed: bool = false, previous_input: String = "") -> void:
	if not visible or _creation_in_progress or _discard_confirmation_draft != null:
		return
	if _profile_id.is_empty():
		_set_status("Нет доступных профилей.")
		return
	_apply_dimensions()
	_parameters_dirty = false
	_sync_size_cards()
	if OS.has_feature("mobile"):
		close_soft_keyboard(_width.get_line_edit())
		close_soft_keyboard(_height.get_line_edit())
		close_soft_keyboard(_seed)
	_discard()
	var seed_text := _seed.text.strip_edges()
	var seed_value: Variant = null if seed_text.is_empty() else seed_text
	var prepared := DungeonGenerationParameters.prepare(Vector2i(int(_width.value), int(_height.value)), _profile_id, seed_value, _dense.button_pressed)
	if not prepared["ok"]:
		_set_generation_error("Недопустимый seed." if prepared["error"] == "invalid_seed" else "Недопустимые параметры генерации.")
		return
	var parameters: DungeonGenerationParameters = prepared["parameters"]
	var requested_seed: String = parameters.to_dict()["seed"]
	if fresh_seed:
		var random_seed := int(requested_seed)
		for offset in range(3):
			requested_seed = str(random_seed ^ offset)
			if requested_seed != _last_requested_seed and requested_seed != previous_input:
				break
		if requested_seed != str(random_seed):
			parameters = DungeonGenerationParameters.prepare(Vector2i(int(_width.value), int(_height.value)), _profile_id, requested_seed, _dense.button_pressed)["parameters"]
	_last_requested_seed = requested_seed
	_pending = parameters
	_set_status("Генерация…")
	_start_pending()


func _start_pending() -> void:
	if _thread != null or _pending == null:
		return
	var parameters := _pending
	_pending = null
	_running_id = _request_id
	_cancellation = DungeonGenerationService.Cancellation.new()
	_thread = Thread.new()
	var error := _thread.start(DungeonGenerationService.generate.bind(parameters, _cancellation))
	if error != OK:
		_thread = null
		_cancellation = null
		_set_generation_error("Не удалось запустить генерацию.")


func _process(delta: float) -> void:
	super._process(delta)
	if _thread == null or _thread.is_alive():
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	_cancellation = null
	if visible and _running_id == _request_id:
		_actual_seed.text = str(result.get("seed", ""))
		if result["ok"]:
			_draft = result["draft"]
			_preview.set_preview_map(_draft.map_data)
			_set_status("")
		else:
			_set_generation_error(str(result.get("message", "Не удалось создать лабиринт.")))
		_update_actions()
	_start_pending()


func _set_generation_error(message: String) -> void:
	_set_status(message)
	_status.add_theme_color_override("font_color", Color("#ffc090"))


func _update_actions() -> void:
	var creation_pending := _creation_in_progress or _discard_confirmation_draft != null
	_generate.disabled = _profile_cards.is_empty() or creation_pending
	_repeat_seed.disabled = _generate.disabled
	_copy_seed.disabled = _draft == null or _actual_seed.text.is_empty()
	_advanced_toggle.disabled = creation_pending
	for card: Button in _profile_cards.values():
		card.disabled = creation_pending
	for card: Button in _size_cards.values():
		card.disabled = creation_pending
	_dense.disabled = creation_pending
	_width.editable = not creation_pending
	_height.editable = not creation_pending
	_seed.editable = not creation_pending
	_create.disabled = creation_pending or _draft == null or not creation_requested.has_connections()
	_fit.disabled = _draft == null


func _request_creation() -> void:
	if not visible or _creation_in_progress or _create.disabled or _discard_confirmation_draft != null:
		return
	_apply_dimensions()
	if _draft != null and not _create.disabled:
		_creation_in_progress = true
		_update_actions()
		creation_requested.emit(_draft)
		_creation_in_progress = false
		_update_actions()


func has_draft(draft: DungeonGenerationDraft) -> bool:
	return visible and draft != null and _draft == draft


func show_creation_error(message: String) -> void:
	_set_generation_error(message)


func confirm_discard(template: GameConfirmationDialog) -> void:
	_discard_confirmation_draft = _draft
	_discard_confirmation.title = template.title
	_discard_confirmation.dialog_text = template.dialog_text
	_discard_confirmation.ok_button_text = template.ok_button_text
	_discard_confirmation.present()
	_update_actions()


func _confirm_discard() -> void:
	if _creation_in_progress:
		return
	var draft := _discard_confirmation_draft
	_discard_confirmation_draft = null
	if has_draft(draft):
		_creation_in_progress = true
		_update_actions()
		discard_confirmed.emit(draft)
		_creation_in_progress = false
	_update_actions()


func _cancel_discard() -> void:
	_discard_confirmation_draft = null
	_update_actions()


func _exit_tree() -> void:
	_pending = null
	if _cancellation != null:
		_cancellation.cancel()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	_cancellation = null
