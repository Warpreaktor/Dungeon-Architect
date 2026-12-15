class_name PlaythroughSlots
extends MarginContainer

signal slot_chosen(slot_id: int, token: String)
signal create_requested(category: String)
signal slot_deleted(category: String, slot_id: int, token: String)
signal back_requested
signal records_requested

const DISPLAY_FONT := preload("res://themes/battle_display_font.tres")
const CARD_WIDTH := 280.0
const CARD_HEIGHT := 306.0
const CARD_PADDING := Vector2(18, 16)
const CARD_FRAME_PATH := "res://assets/ui/saves/save_card_frame.png"
const NEW_EXPEDITION_PATH := "res://assets/ui/saves/new_expedition.png"
const HEADER_ORNAMENT_PATH := "res://assets/ui/saves/save_header_ornament.png"
const FRAME_SLICE_RATIO := 0.125
const FRAME_TEXTURE_LIMIT := 160.0
const PORTRAIT_SIDE := 42.0
const CARD_GAP := 14

var _card_frame: StyleBoxTexture
var _new_emblem: Texture2D
var _title: Label
var _scroll: ScrollContainer
var _list: GridContainer
var _back: Button
var _records: Button
var _error: Label
var _confirm: GameConfirmationDialog
var _entries: Array[Dictionary] = []
var _cards: Array[Button] = []
var _continue_buttons: Dictionary = {}
var _menus: Dictionary = {}
var _new_card: Button
var _selected_slot := 0
var _selection_by_category: Dictionary = {}
var _category := ""
var _pending: Dictionary = {}


func _ready() -> void:
	_load_gallery_artwork()
	for edge in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + edge, 16)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	_title = _label("", 26, Color("f1d5a1"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", DISPLAY_FONT)
	_title.add_theme_color_override("font_outline_color", Color("15191f"))
	_title.add_theme_constant_override("outline_size", 4)
	column.add_child(_title)
	var ornament_texture := _artwork_texture(HEADER_ORNAMENT_PATH)
	if ornament_texture != null:
		var ornament := TextureRect.new()
		ornament.name = "HeaderOrnament"
		ornament.texture = ornament_texture
		ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ornament.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ornament.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ornament.custom_minimum_size.y = 24.0
		column.add_child(ornament)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_list = GridContainer.new()
	_list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_list.add_theme_constant_override("h_separation", CARD_GAP)
	_list.add_theme_constant_override("v_separation", CARD_GAP)
	_scroll.add_child(_list)
	_scroll.resized.connect(_layout_gallery)
	_error = _label("", 16, Color("f1a08a"))
	_error.hide()
	column.add_child(_error)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(actions)
	_back = StoneMenuButton.adventure_action("Назад")
	_back.pressed.connect(func() -> void:
		if _pending.is_empty():
			back_requested.emit())
	actions.add_child(_back)
	_records = StoneMenuButton.adventure_action("Рекорды")
	_records.pressed.connect(func() -> void:
		if _pending.is_empty():
			records_requested.emit())
	actions.add_child(_records)
	_confirm = GameConfirmationDialog.new()
	_confirm.ok_button_text = "Удалить"
	_confirm.cancel_button_text = "Отмена"
	_confirm.confirmed.connect(_confirmed)
	_confirm.canceled.connect(_cancel_delete)
	add_child(_confirm)
	visibility_changed.connect(_close_hidden_dialogs)


func configure(category: String, entries: Array[Dictionary], can_create: bool) -> void:
	var previous_slot := int(_selection_by_category.get(category, 0))
	var previous_index := 0
	if _category == category:
		for index in range(_entries.size()):
			if int(_entries[index].slot_id) == previous_slot:
				previous_index = index
				break
	_clear_management()
	_category = category
	_error.hide()
	_title.text = "Кампании" if category == PlaythroughCategory.CAMPAIGN else "Случайные приключения"
	_records.visible = category == PlaythroughCategory.ADVENTURE
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_entries.clear()
	_cards.clear()
	_continue_buttons.clear()
	_menus.clear()
	_new_card = null
	for entry in entries:
		if not str(entry.get("token", "")).is_empty():
			_entries.append(entry.duplicate(true))
	_entries.sort_custom(_newest_first)
	_selected_slot = 0
	_selection_by_category.erase(category)
	for entry in _entries:
		var card := _build_card(entry)
		_cards.append(card)
	if can_create:
		_new_card = _build_new_card(category)
		_new_card.pressed.connect(_create.bind(_new_card))
	_layout_gallery()
	for index in range(_entries.size()):
		if int(_entries[index].slot_id) == previous_slot:
			_select_slot(previous_slot)
			_cards[index].grab_focus()
			return
	if not _cards.is_empty():
		_cards[mini(previous_index, _cards.size() - 1)].grab_focus()
	elif _new_card != null:
		_new_card.grab_focus()
	else:
		_back.grab_focus()


func _card_button() -> Button:
	var card := Button.new()
	card.custom_minimum_size.y = CARD_HEIGHT
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.clip_contents = true
	_style_button(card, true)
	if _card_frame != null:
		card.draw.connect(_draw_card_art.bind(card))
	_list.add_child(card)
	return card


func _build_new_card(category: String) -> Button:
	var card := _card_button()
	var title := "Новая кампания" if category == PlaythroughCategory.CAMPAIGN else "Новый поход"
	card.accessibility_name = title
	var content := VBoxContainer.new()
	content.name = "NewContent"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 12)
	card.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = CARD_PADDING.x
	content.offset_right = -CARD_PADDING.x
	content.offset_top = CARD_PADDING.y
	content.offset_bottom = -CARD_PADDING.y
	if _new_emblem != null:
		var emblem := TextureRect.new()
		emblem.name = "Emblem"
		emblem.texture = _new_emblem
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem.custom_minimum_size.y = 96.0
		content.add_child(emblem)
	else:
		var mark := _label("+", 48, Color("d0a967"))
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(mark)
	var heading := _label(title, 22, Color("efd2a0"))
	heading.add_theme_font_override("font", DISPLAY_FONT)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(heading)
	return card


func _load_gallery_artwork() -> void:
	_new_emblem = _artwork_texture(NEW_EXPEDITION_PATH)
	var texture := _artwork_texture(CARD_FRAME_PATH, FRAME_TEXTURE_LIMIT)
	if texture == null:
		return
	_card_frame = StyleBoxTexture.new()
	_card_frame.texture = texture
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var dimension := texture.get_width() if side in [SIDE_LEFT, SIDE_RIGHT] else texture.get_height()
		_card_frame.set_texture_margin(side, float(dimension) * FRAME_SLICE_RATIO)


static func _artwork_texture(path: String, limit: float = 0.0) -> Texture2D:
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	var texture := ResourceLoader.load(path) as Texture2D
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null or image.is_empty():
		return null
	var region := image.get_used_rect()
	if not region.has_area():
		return null
	image = image.get_region(region)
	if limit > 0.0:
		var factor := minf(1.0, limit / maxf(image.get_width(), image.get_height()))
		if factor < 1.0:
			image.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


func _draw_card_art(card: Button) -> void:
	card.draw_style_box(_card_frame, Rect2(Vector2.ZERO, card.size))
	if card.button_pressed or card.is_hovered() or card.has_focus():
		var inset := 4.0 if card.button_pressed else 7.0
		var color := Color("e8bf76") if card.button_pressed else Color("aa9060")
		if card.has_focus() and not card.button_pressed:
			color = Color("d9c6a0")
		card.draw_rect(Rect2(Vector2.ZERO, card.size).grow(-inset), color, false, 2.0 if card.button_pressed else 1.0, true)


func _build_card(entry: Dictionary) -> Button:
	var card := _card_button()
	card.toggle_mode = true
	card.pressed.connect(_select_entry.bind(entry))
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 6)
	card.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.name = "Content"
	content.offset_left = CARD_PADDING.x
	content.offset_right = -CARD_PADDING.x
	content.offset_top = CARD_PADDING.y
	content.offset_bottom = -CARD_PADDING.y
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(top)
	var raid := int(entry.get("raid", 0))
	var raid_label := _label("Поход %d" % raid if raid > 0 else "", 13, Color("c4a878"))
	raid_label.name = "Raid"
	raid_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(raid_label)
	var menu := MenuButton.new()
	menu.name = "Manage"
	menu.text = "…"
	menu.focus_mode = Control.FOCUS_ALL
	menu.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	menu.tooltip_text = "Управление сохранением"
	menu.accessibility_name = "%s: %s" % [menu.tooltip_text, _entry_name(entry)]
	menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	menu.custom_minimum_size = Vector2(44, 40)
	_style_button(menu)
	var popup := menu.get_popup()
	popup.add_theme_constant_override("v_separation", 14)
	popup.add_item("Удалить", 0)
	popup.id_pressed.connect(_on_manage_action.bind(entry, menu))
	top.add_child(menu)
	_menus[int(entry.slot_id)] = menu
	var heading := _label(_entry_name(entry), 20, Color("efd2a0"))
	heading.name = "Heading"
	heading.add_theme_font_override("font", DISPLAY_FONT)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.max_lines_visible = 3
	heading.custom_minimum_size.y = 48
	card.tooltip_text = heading.text
	content.add_child(heading)
	var portraits := HFlowContainer.new()
	portraits.name = "Portraits"
	portraits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portraits.add_theme_constant_override("h_separation", 4)
	portraits.add_theme_constant_override("v_separation", 4)
	content.add_child(portraits)
	var hero_ids: Variant = entry.get("hero_ids", [])
	if hero_ids is Array or hero_ids is PackedStringArray:
		for hero_id in hero_ids:
			if hero_id is String and not hero_id.is_empty():
				portraits.add_child(_hero_portrait(hero_id))
	portraits.visible = portraits.get_child_count() > 0
	var separator := HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := StyleBoxLine.new()
	line.color = Color("64583f")
	separator.add_theme_stylebox_override("separator", line)
	content.add_child(separator)
	var available := bool(entry.get("available", false))
	var stage_id := _entry_text(entry, "stage")
	var stage_text := stage_name(stage_id) if not stage_id.is_empty() else ""
	if not available:
		stage_text = "Продолжение недоступно"
	var stage := _label(stage_text, 13, Color("c4a878"))
	stage.name = "Stage"
	stage.visible = not stage_text.is_empty()
	stage.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stage.max_lines_visible = 2
	content.add_child(stage)
	var location := _entry_text(entry, "map_name")
	var place := _label(location, 15, Color("d1c8b7"))
	place.name = "Location"
	place.visible = available and not location.is_empty() and location != heading.text
	place.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place.max_lines_visible = 3
	content.add_child(place)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(spacer)
	var date := _label(_entry_date(entry), 12, Color("aaa79c"))
	date.name = "SavedAt"
	date.visible = not date.text.is_empty()
	content.add_child(date)
	var proceed := Button.new()
	proceed.text = "Продолжить"
	proceed.disabled = not bool(entry.get("available", false))
	proceed.custom_minimum_size.y = 44
	proceed.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(proceed)
	proceed.pressed.connect(_choose.bind(entry))
	content.add_child(proceed)
	_continue_buttons[int(entry.slot_id)] = proceed
	content.minimum_size_changed.connect(_fit_card_height.bind(card, content))
	_fit_card_height(card, content)
	return card


static func _fit_card_height(card: Button, content: VBoxContainer) -> void:
	card.custom_minimum_size.y = maxf(CARD_HEIGHT, content.get_combined_minimum_size().y + CARD_PADDING.y * 2.0)


static func _hero_portrait(hero_id: String) -> Control:
	var definition: HeroDefinition = HeroCatalog.get_hero(hero_id) if HeroCatalog.has(hero_id) else null
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2.ONE * PORTRAIT_SIDE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if definition != null and definition.portrait != null:
		portrait.texture = definition.portrait
	else:
		var placeholder := PanelContainer.new()
		placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color("303336")
		style.border_color = Color("655e50")
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		placeholder.add_theme_stylebox_override("panel", style)
		portrait.add_child(placeholder)
		placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var mark := _label("?", 18, Color("aaa79c"))
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.add_child(mark)
	return portrait


static func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


static func _style_button(button: Button, card: bool = false) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("20272de8") if card else Color("413120")
		style.border_color = Color("806e51")
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		if state in ["hover", "pressed", "hover_pressed", "focus"]:
			style.border_color = Color("d0a967")
			style.bg_color = Color("32302aef") if card else Color("5d472d")
			style.set_border_width_all(2)
		if state == "focus":
			style.draw_center = false
		elif state == "disabled":
			style.bg_color = Color("242627")
			style.border_color = Color("655e50")
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_color", Color("f0d7a4"))


static func _newest_first(a: Dictionary, b: Dictionary) -> bool:
	var a_order := int(a.get("order", 0))
	var b_order := int(b.get("order", 0))
	return int(a.slot_id) < int(b.slot_id) if a_order == b_order else a_order > b_order


func _layout_gallery() -> void:
	if _list == null:
		return
	var width := maxf(1.0, _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x)
	var columns := clampi(floori((width + CARD_GAP) / (CARD_WIDTH + CARD_GAP)), 1, 4)
	_list.columns = mini(columns, maxi(1, _list.get_child_count()))
	var cell_width := floorf((width - CARD_GAP * (_list.columns - 1)) / _list.columns)
	for child: Control in _list.get_children():
		child.custom_minimum_size.x = minf(360.0, maxf(1.0, cell_width))


static func stage_name(stage: String) -> String:
	match stage:
		ExpeditionState.HIRE: return "Наём героев"
		ExpeditionState.OFFERS: return "Формирование предложений"
		ExpeditionState.SELECTION: return "Выбор лабиринта"
		ExpeditionState.PREPARATION: return "Магазин и подготовка"
		ExpeditionState.EXPLORATION: return "Исследование"
		ExpeditionState.CREDIT: return "Зачёт прохождения"
		_: return "В процессе"


static func _entry_text(entry: Dictionary, key: String) -> String:
	var value: Variant = entry.get(key, "")
	return value.strip_edges() if value is String else ""


static func _entry_name(entry: Dictionary) -> String:
	for key in ["expedition_name", "campaign_name", "map_name"]:
		var title := _entry_text(entry, key)
		if not title.is_empty():
			return title
	return "Сохранение" if bool(entry.get("available", false)) else "Недоступное сохранение"


static func _entry_date(entry: Dictionary) -> String:
	var order: Variant = entry.get("order", 0)
	if not (order is int or order is float) or not is_finite(float(order)) or order <= 0 or order >= ProgressSaveStore.MAX_SAVE_ORDER:
		return ""
	var stamp := Time.get_datetime_dict_from_unix_time(int(float(order) / 1000.0))
	return "%02d.%02d.%04d · %02d:%02d UTC" % [stamp.day, stamp.month, stamp.year, stamp.hour, stamp.minute]


func _select_entry(entry: Dictionary) -> void:
	if is_visible_in_tree() and _pending.is_empty() and _entries.has(entry):
		_select_slot(int(entry.slot_id))


func _select_slot(slot_id: int) -> void:
	_selected_slot = slot_id
	_selection_by_category[_category] = slot_id
	for index in range(_entries.size()):
		_cards[index].set_pressed_no_signal(int(_entries[index].slot_id) == slot_id)


func _choose(entry: Dictionary) -> void:
	if not is_visible_in_tree() or not _entries.has(entry) or not bool(entry.get("available", false)) or not _pending.is_empty():
		return
	_select_slot(int(entry.slot_id))
	slot_chosen.emit(int(entry.slot_id), str(entry.token))


func _create(card: Button) -> void:
	if is_visible_in_tree() and card == _new_card and _pending.is_empty():
		create_requested.emit(_category)


func _on_manage_action(action: int, entry: Dictionary, menu: MenuButton) -> void:
	if action == 0:
		_request_delete(entry, menu)


func _request_delete(entry: Dictionary, menu: MenuButton) -> void:
	if not is_visible_in_tree() or not _pending.is_empty() or not _entries.has(entry):
		return
	var slot_id := int(entry.slot_id)
	if not is_instance_valid(menu) or _menus.get(slot_id) != menu or str(entry.get("token", "")).is_empty():
		return
	_select_slot(slot_id)
	_pending = {"category": _category, "slot_id": slot_id, "token": entry.token}
	_confirm.dialog_text = "Удалить сохранение «%s»?" % _entry_name(entry)
	_confirm.present(Vector2i(340, 140), 0.9)


func _clear_management() -> void:
	_pending.clear()
	_confirm.hide()
	for menu: MenuButton in _menus.values():
		menu.get_popup().hide()


func _close_hidden_dialogs() -> void:
	if not is_visible_in_tree():
		_clear_management()


func _cancel_delete() -> void:
	var request := _pending.duplicate()
	_pending.clear()
	if is_visible_in_tree() and request.get("category") == _category:
		var menu := _menus.get(int(request.slot_id)) as MenuButton
		if is_instance_valid(menu):
			menu.grab_focus()


func _confirmed() -> void:
	var request := _pending.duplicate()
	_pending.clear()
	if is_visible_in_tree() and request.get("category") == _category:
		slot_deleted.emit(_category, int(request.slot_id), str(request.token))


func show_error(message: String) -> void:
	_error.text = message
	_error.visible = not message.is_empty()
