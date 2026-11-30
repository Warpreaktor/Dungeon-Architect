class_name DungeonGenerationPopup
extends MobileKeyboardPopup

signal creation_requested(draft: DungeonGenerationDraft)
signal discard_confirmed(draft: DungeonGenerationDraft)

const PROFILE_SAMPLE_SEED := 42
const PROFILE_SAMPLE_SIZE := 32

var _profile_id: String
var _profile_cards: Dictionary = {}
var _profile_list: GridContainer
var _width: SpinBox
var _height: SpinBox
var _seed: LineEdit
var _dense: CheckBox
var _preview_area: Control
var _preview: DungeonCanvas
var _status_overlay: CenterContainer
var _status: Label
var _actual_seed: LineEdit
var _generate: Button
var _create: Button
var _fit: Button
var _draft: DungeonGenerationDraft
var _thread: Thread
var _request_id: int = 0
var _running_id: int = -1
var _pending: DungeonGenerationParameters
var _updating_fields: bool = false
var _main: BoxContainer
var _fields_scroll: ScrollContainer
var _fields: VBoxContainer
var _actions: BoxContainer
var _title: Label
var _discard_confirmation: ConfirmationDialog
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
	var margin := MarginContainer.new()
	background.add_child(margin)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)
	_title = Label.new()
	_title.text = "Создать случайный лабиринт"
	_title.add_theme_font_size_override("font_size", 22)
	body.add_child(_title)
	_main = BoxContainer.new()
	_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main.add_theme_constant_override("separation", 12)
	body.add_child(_main)
	_fields_scroll = ScrollContainer.new()
	_fields_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fields_scroll.custom_minimum_size.x = 210
	_main.add_child(_fields_scroll)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 8)
	_fields_scroll.add_child(_fields)
	_profile_list = GridContainer.new()
	_profile_list.name = "Profiles"
	_profile_list.columns = 1
	_profile_list.add_theme_constant_override("h_separation", 6)
	_profile_list.add_theme_constant_override("v_separation", 6)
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
	var dimensions := HBoxContainer.new()
	_fields.add_child(dimensions)
	_width = _dimension(dimensions, "Width", "Ширина")
	_height = _dimension(dimensions, "Height", "Высота")
	_dense = CheckBox.new()
	_dense.name = "Dense"
	_dense.text = "Плотная застройка"
	_dense.custom_minimum_size.y = 40
	_fields.add_child(_dense)
	_dense.toggled.connect(_parameters_changed.unbind(1))
	_seed = LineEdit.new()
	_seed.name = "Seed"
	_seed.placeholder_text = "Случайный"
	_seed.custom_minimum_size = Vector2(190, 40)
	_add_field(_fields, "Seed", _seed)
	_actual_seed = LineEdit.new()
	_actual_seed.name = "ActualSeed"
	_actual_seed.editable = false
	_actual_seed.custom_minimum_size = Vector2(190, 40)
	_add_field(_fields, "Seed карты", _actual_seed)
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
	var result_row := HBoxContainer.new()
	result_row.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(result_row)
	_fit = _button(result_row, "Вписать", _preview.fit_to_view)
	_actions = BoxContainer.new()
	_actions.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(_actions)
	_button(_actions, "Отмена", hide)
	_generate = _button(_actions, "Сгенерировать", _request_generation)
	_create = _button(_actions, "Создать как новую карту", _request_creation)
	_create.name = "CreateMap"
	_discard_confirmation = ConfirmationDialog.new()
	_discard_confirmation.confirmed.connect(_confirm_discard)
	_discard_confirmation.canceled.connect(_cancel_discard)
	add_child(_discard_confirmation)
	popup_hide.connect(_discard)
	get_tree().root.size_changed.connect(_on_root_resized)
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
	field.custom_minimum_size = Vector2(84, 40)
	_add_field(parent, caption, field)
	return field


func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func open() -> void:
	_discard()
	_updating_fields = true
	var default_id := DungeonGenerationCatalog.DEFAULT_PROFILE_ID
	if not _profile_cards.has(default_id):
		default_id = str(_profile_cards.keys()[0]) if not _profile_cards.is_empty() else ""
	_select_profile(default_id)
	var profile := _selected_profile()
	if profile != null:
		_update_dimension_limits(profile)
		_width.set_value_no_signal(profile.default_size.x)
		_height.set_value_no_signal(profile.default_size.y)
		_width.get_line_edit().text = str(profile.default_size.x)
		_height.get_line_edit().text = str(profile.default_size.y)
	_seed.clear()
	_dense.set_pressed_no_signal(false)
	_updating_fields = false
	_generate.text = "Сгенерировать"
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.92)
	_update_layout(target)
	popup(Rect2i(Vector2i((available - Vector2(target)) * 0.5), target))
	size = target
	_request_generation()


func _update_layout(target: Vector2i) -> void:
	_main.vertical = target.x < 620 and target.y >= 520
	_layout_profile_cards(maxi(1, int((target.x - 40) / 140.0)) if _main.vertical else 1)
	_fields_scroll.custom_minimum_size.y = mini(290, int(target.y * 0.43)) if _main.vertical else 0
	_actions.vertical = target.x < 510
	_title.add_theme_font_size_override("font_size", 18 if target.x < 510 else 22)


func _on_root_resized() -> void:
	if not visible or _keyboard_open:
		return
	var available := get_tree().root.get_visible_rect().size
	var target := Vector2i(available * 0.92)
	_update_layout(target)
	size = target
	position = Vector2i((available - Vector2(target)) * 0.5)
	_preview.fit_to_view.call_deferred()


func _keyboard_layout_changed(opened: bool) -> void:
	_preview_area.visible = not opened
	if opened:
		_fields_scroll.custom_minimum_size = Vector2.ZERO
		_fields_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fields_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		_fields_scroll.custom_minimum_size.x = 210
		_fields_scroll.size_flags_horizontal = Control.SIZE_FILL
		_fields_scroll.size_flags_vertical = Control.SIZE_FILL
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
		card.custom_minimum_size = Vector2(0, 88 if horizontal else 70)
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
	if not visible or not _profile_cards.has(id):
		return
	var changed := id != _profile_id
	_select_profile(id)
	if not changed:
		return
	var profile := _selected_profile()
	if profile != null:
		_updating_fields = true
		_width.apply()
		_height.apply()
		_update_dimension_limits(profile)
		_width.get_line_edit().text = str(int(_width.value))
		_height.get_line_edit().text = str(int(_height.value))
		_updating_fields = false
	_request_generation()


func _parameters_changed() -> void:
	if _updating_fields:
		return
	_discard()
	_generate.text = "Сгенерировать"


func _discard() -> void:
	_cancel_discard()
	_discard_confirmation.hide()
	_request_id += 1
	_pending = null
	_draft = null
	_preview.set_preview_map(null)
	_actual_seed.clear()
	_set_status("")
	_update_actions()


func _resize_status() -> void:
	_status.custom_minimum_size.x = clampf(_preview_area.size.x - 32.0, 0.0, 320.0)


func _set_status(message: String) -> void:
	_status.text = message
	_status_overlay.visible = not message.is_empty()
	if _status_overlay.visible:
		_resize_status()


func _request_generation() -> void:
	if not visible:
		return
	if _profile_id.is_empty():
		_set_status("Нет доступных профилей.")
		return
	_width.apply()
	_height.apply()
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
	_pending = prepared["parameters"]
	_set_status("Генерация…")
	_generate.text = "Сгенерировать ещё"
	_start_pending()


func _start_pending() -> void:
	if _thread != null or _pending == null:
		return
	var parameters := _pending
	_pending = null
	_running_id = _request_id
	_thread = Thread.new()
	var error := _thread.start(DungeonGenerationService.generate.bind(parameters))
	if error != OK:
		_thread = null
		_set_generation_error("Не удалось запустить генерацию.")


func _process(delta: float) -> void:
	super._process(delta)
	if _thread == null or _thread.is_alive():
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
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
	_generate.text = "Повторить"


func _update_actions() -> void:
	_generate.disabled = _profile_cards.is_empty()
	_create.disabled = _draft == null or not creation_requested.has_connections()
	_fit.disabled = _draft == null


func _request_creation() -> void:
	_width.apply()
	_height.apply()
	if visible and _draft != null and not _create.disabled and not _discard_confirmation.visible:
		creation_requested.emit(_draft)


func has_draft(draft: DungeonGenerationDraft) -> bool:
	return visible and draft != null and _draft == draft


func show_creation_error(message: String) -> void:
	_set_status(message)


func confirm_discard(template: ConfirmationDialog) -> void:
	_discard_confirmation_draft = _draft
	_discard_confirmation.title = template.title
	_discard_confirmation.dialog_text = template.dialog_text
	_discard_confirmation.ok_button_text = template.ok_button_text
	_discard_confirmation.popup_centered()


func _confirm_discard() -> void:
	var draft := _discard_confirmation_draft
	_cancel_discard()
	if has_draft(draft):
		discard_confirmed.emit(draft)


func _cancel_discard() -> void:
	_discard_confirmation_draft = null


func _exit_tree() -> void:
	_pending = null
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
