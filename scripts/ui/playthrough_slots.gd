class_name PlaythroughSlots
extends MarginContainer

signal slot_chosen(slot_id: int, token: String)
signal create_requested(category: String)
signal slot_deleted(category: String, slot_id: int, token: String)
signal back_requested
signal records_requested

@export var card_width := 280.0
@export var card_max_width := 360.0
const CARD_FRAME_PATH := "res://assets/ui/saves/save_card_frame.png"
const NEW_EXPEDITION_PATH := "res://assets/ui/saves/new_expedition.png"
const FRAME_SLICE_RATIO := 0.125
const FRAME_TEXTURE_LIMIT := 160.0
const PORTRAIT_SIDE := 42.0



var _card_frame: StyleBoxTexture
var _new_emblem: Texture2D
var _title: Label
var _scroll: ScrollContainer
var _list: CenteredCardGrid
var _back: StoneMenuButton
var _records: StoneMenuButton
var _error: Label
var _confirm: GameConfirmationDialog
var _entries: Array[Dictionary] = []
var _cards: Array[Button] = []
var _continue_buttons: Dictionary = {}
var _menus: Dictionary = {}
var _new_card: Button
var _selected_slot := 0
var _selection_by_category: Dictionary = {}
var _creation_focus_by_category: Dictionary = {}
var _unavailable_cards: Dictionary = {}
var _category := ""
var _pending: Dictionary = {}
var _gallery_window: Window
var _previous_scale_mode: Window.ContentScaleMode
var _focus_reveal_pending := false
var _actions: HFlowContainer


func _ready() -> void:
	_load_gallery_artwork()
	_title = $Column/Title
	var ornament: TextureRect = $Column/HeaderOrnament
	ornament.texture = _artwork_texture(ornament.texture.resource_path) if ornament.texture != null else null
	ornament.visible = ornament.texture != null
	_scroll = $Column/Scroll
	_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_NONE
	_list = $Column/Scroll/Cards
	_scroll.resized.connect(_layout_gallery)
	_error = $Column/Error
	_actions = $Column/Actions
	_back = $Column/Actions/Back
	_back.pressed.connect(func() -> void:
		if _pending.is_empty():
			back_requested.emit())
	_records = $Column/Actions/Records
	_records.pressed.connect(func() -> void:
		if _pending.is_empty():
			records_requested.emit())
	_confirm = GameConfirmationDialog.new()
	_confirm.ok_button_text = "Удалить"
	_confirm.cancel_button_text = "Отмена"
	_confirm.confirmed.connect(_confirmed)
	_confirm.canceled.connect(_cancel_delete)
	add_child(_confirm)
	visibility_changed.connect(_close_hidden_dialogs)
	visibility_changed.connect(_sync_window_scale)
	_sync_window_scale()
	resized.connect(_layout_footer)
	_layout_footer()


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
	_layout_footer()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_entries.clear()
	_cards.clear()
	_continue_buttons.clear()
	_menus.clear()
	_unavailable_cards.clear()
	_new_card = null
	_entries = PlaythroughGalleryModel.cards_for(category, entries)
	_selected_slot = 0
	_selection_by_category.erase(category)
	for entry in _entries:
		var card := _build_card(entry)
		_cards.append(card)
	if can_create:
		_new_card = _build_new_card(category)
		_new_card.pressed.connect(_create.bind(_new_card))
	_layout_gallery()
	var restore_creation := bool(_creation_focus_by_category.get(category, false))
	for index in range(_entries.size()):
		if int(_entries[index].slot_id) == previous_slot:
			_select_slot(previous_slot)
			if restore_creation and _new_card != null:
				_creation_focus_by_category[category] = true
				_new_card.grab_focus()
			else:
				_cards[index].grab_focus()
			return
	if restore_creation and _new_card != null:
		_new_card.grab_focus()
		return
	_creation_focus_by_category.erase(category)
	if not _cards.is_empty():
		_cards[mini(previous_index, _cards.size() - 1)].grab_focus()
	elif _new_card != null:
		_new_card.grab_focus()
	else:
		_back.grab_focus()


func _card_button(template: PackedScene) -> Button:
	var card := template.instantiate() as Button
	_style_button(card, true)
	if _card_frame != null:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			card.add_theme_stylebox_override(state, _card_frame)
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.draw.connect(_draw_card_state.bind(card))
	card.focus_entered.connect(card.queue_redraw)
	card.focus_exited.connect(card.queue_redraw)
	card.mouse_entered.connect(card.queue_redraw)
	card.mouse_exited.connect(card.queue_redraw)
	card.toggled.connect(card.queue_redraw.unbind(1))
	_list.add_child(card)
	return card


func _build_new_card(category: String) -> Button:
	var card := _card_button(preload("res://scenes/ui/menu/components/new_save_card.tscn"))
	var title := "Новая кампания" if category == PlaythroughCategory.CAMPAIGN else "Новый поход"
	card.accessibility_name = title
	var content: VBoxContainer = card.get_node("NewContent")
	var emblem: TextureRect = content.get_node("Emblem")
	emblem.texture = _new_emblem
	emblem.visible = _new_emblem != null
	content.get_node("Mark").visible = _new_emblem == null
	content.get_node("Heading").text = title
	content.minimum_size_changed.connect(_fit_card_height.bind(card, content))
	_fit_card_height(card, content)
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


func _draw_card_state(card: Button) -> void:
	var bounds := Rect2(Vector2.ZERO, card.size)
	if _unavailable_cards.has(card):
		card.draw_rect(bounds.grow(-3.0), Color("14191c80"))
	if card.is_hovered():
		card.draw_rect(bounds.grow(-4.0), Color("aa9060"), false, 1.0, true)
	if card.button_pressed:
		card.draw_rect(bounds.grow(-7.0), Color("e8bf76"), false, 3.0, true)
	if card.has_focus():
		card.draw_rect(bounds.grow(-11.0), Color("e5e9f0"), false, 2.0, true)


func _build_card(entry: Dictionary) -> Button:
	var card := _card_button(preload("res://scenes/ui/menu/components/save_card.tscn"))
	card.pressed.connect(_select_entry.bind(entry))
	var content: VBoxContainer = card.get_node("Content")
	var raid := int(entry.get("raid", 0))
	content.get_node("Top/Raid").text = "Поход %d" % raid if raid > 0 else ""
	var menu: MenuButton = content.get_node("Top/Manage")
	menu.accessibility_name = "%s: %s" % [menu.tooltip_text, str(entry.heading)]
	_style_button(menu)
	var popup := menu.get_popup()
	popup.add_theme_constant_override("v_separation", 14)
	popup.add_item("Удалить", 0)
	popup.id_pressed.connect(_on_manage_action.bind(entry, menu))
	_menus[int(entry.slot_id)] = menu
	var heading: Label = content.get_node("Heading")
	heading.text = str(entry.heading)
	card.tooltip_text = heading.text
	card.accessibility_name = heading.text
	var portraits: HFlowContainer = content.get_node("Portraits")
	for hero_id: String in entry.hero_ids:
		portraits.add_child(_hero_portrait(hero_id))
	portraits.visible = portraits.get_child_count() > 0
	var available := bool(entry.get("available", false))
	if not available:
		_unavailable_cards[card] = true
	var stage: Label = content.get_node("Stage")
	stage.text = entry.stage_text
	if not available:
		stage.add_theme_color_override("font_color", Color("e2a095"))
	stage.visible = not stage.text.is_empty()
	var place: Label = content.get_node("Location")
	place.text = entry.location
	place.visible = available and not place.text.is_empty() and place.text != heading.text
	var date: Label = content.get_node("SavedAt")
	date.text = str(entry.saved_at)
	date.visible = not date.text.is_empty()
	var proceed: Button = content.get_node("Continue")
	proceed.accessibility_name = "%s: %s" % [proceed.text, heading.text]
	proceed.disabled = not available
	_style_button(proceed)
	proceed.pressed.connect(_choose.bind(entry))
	_continue_buttons[int(entry.slot_id)] = proceed
	content.minimum_size_changed.connect(_fit_card_height.bind(card, content))
	_fit_card_height(card, content)
	return card


static func _fit_card_height(card: Button, content: VBoxContainer) -> void:
	var base_height := float(card.get_meta("base_height", card.custom_minimum_size.y))
	card.set_meta("base_height", base_height)
	card.custom_minimum_size.y = maxf(base_height, content.get_combined_minimum_size().y + content.offset_top - content.offset_bottom)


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
			style.border_color = Color("e5e9f0")
		elif state == "disabled":
			style.bg_color = Color("242627")
			style.border_color = Color("655e50")
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_color", Color("f0d7a4"))
	button.add_theme_color_override("font_disabled_color", Color("a09b91"))


func _layout_footer() -> void:
	if _actions == null:
		return
	var available_width := maxf(1.0, size.x - get_theme_constant("margin_left") - get_theme_constant("margin_right"))
	var button_count := 2 if _records.visible else 1
	var width_per_button := (available_width - _list.gap * (button_count - 1)) / button_count
	var desired_width := clampf(minf(available_width, size.y) * 0.24, 112.0, 224.0)
	var button_width := maxf(1.0, minf(width_per_button, desired_width))
	for button in [_back, _records]:
		button.custom_minimum_size = Vector2(button_width, button.height_for_width(button_width))
	_title.add_theme_font_size_override("font_size", roundi(clampf(size.y * 0.035, 26.0, 42.0)))


func _layout_gallery() -> void:
	if _list == null:
		return
	var width := maxf(1.0, _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x)
	var columns := maxi(1, floori((width + _list.gap) / (card_width + _list.gap)))
	_list.columns = mini(columns, maxi(1, _list.get_child_count()))
	var cell_width := floorf((width - _list.gap * (_list.columns - 1)) / _list.columns)
	for child: Control in _list.get_children():
		child.custom_minimum_size.x = minf(card_max_width, maxf(1.0, cell_width))
	_list.update_minimum_size()
	_list.queue_sort()
	_update_focus_navigation()
	if not _focus_reveal_pending:
		_focus_reveal_pending = true
		get_tree().process_frame.connect(_reveal_focus_after_layout, CONNECT_ONE_SHOT)


func _reveal_focus_after_layout() -> void:
	_focus_reveal_pending = false
	if not is_visible_in_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and _list.is_ancestor_of(focused):
		_scroll.ensure_control_visible(focused)


func _sync_window_scale() -> void:
	if is_visible_in_tree():
		if _gallery_window == null:
			_gallery_window = get_window()
			_previous_scale_mode = _gallery_window.content_scale_mode
			_gallery_window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	else:
		_restore_window_scale()


func _restore_window_scale() -> void:
	if is_instance_valid(_gallery_window):
		_gallery_window.content_scale_mode = _previous_scale_mode
	_gallery_window = null


func _exit_tree() -> void:
	if is_instance_valid(_gallery_window):
		_gallery_window.set_deferred("content_scale_mode", _previous_scale_mode)
	_gallery_window = null


func _focus_group(card: Button) -> Array[Control]:
	var index := _cards.find(card)
	if index < 0:
		return [card]
	var slot_id := int(_entries[index].slot_id)
	var group: Array[Control] = [_menus[slot_id], card]
	var proceed := _continue_buttons[slot_id] as Button
	if not proceed.disabled:
		group.append(proceed)
	return group


static func _focus_link(control: Control, target: Control, side: Side) -> void:
	control.set_focus_neighbor(side, control.get_path_to(target))


func _update_focus_navigation() -> void:
	var cards := _cards.duplicate()
	if _new_card != null:
		cards.append(_new_card)
	var footer: Array[Control] = [_back]
	if _records.visible:
		footer.append(_records)
	var tab_order: Array[Control] = []
	var columns := _list.columns
	for index in range(cards.size()):
		var card: Button = cards[index]
		var group := _focus_group(card)
		tab_order.append(card)
		for control in group:
			if control != card:
				tab_order.append(control)
		var previous_row := _neighbor_row_index(index, -1, columns, cards.size())
		var next_row := _neighbor_row_index(index, 1, columns, cards.size())
		var row_count := mini(columns, cards.size() - (index - index % columns))
		for row in range(group.size()):
			var control := group[row]
			var up := group[row - 1] if row > 0 else control
			if row == 0 and previous_row >= 0:
				up = _focus_group(cards[previous_row]).back()
			var down := group[row + 1] if row + 1 < group.size() else footer[0 if index % columns < row_count / 2.0 else footer.size() - 1]
			if row + 1 == group.size() and next_row >= 0:
				down = _focus_group(cards[next_row]).front()
			_focus_link(control, up, SIDE_TOP)
			_focus_link(control, down, SIDE_BOTTOM)
			var left: Control = control
			var right: Control = control
			if index % columns > 0:
				left = _horizontal_target(cards[index - 1], card, control, group)
			if index % columns < columns - 1 and index + 1 < cards.size():
				right = _horizontal_target(cards[index + 1], card, control, group)
			_focus_link(control, left, SIDE_LEFT)
			_focus_link(control, right, SIDE_RIGHT)
	for index in range(footer.size()):
		var control := footer[index]
		_focus_link(control, footer[maxi(0, index - 1)], SIDE_LEFT)
		_focus_link(control, footer[mini(footer.size() - 1, index + 1)], SIDE_RIGHT)
		_focus_link(control, control, SIDE_BOTTOM)
		var up: Control = control
		if not cards.is_empty():
			var bottom_start := floori(float(cards.size() - 1) / columns) * columns
			var target_index := bottom_start if index == 0 else cards.size() - 1
			up = _focus_group(cards[target_index]).back()
		_focus_link(control, up, SIDE_TOP)
	tab_order.append_array(footer)
	for index in range(tab_order.size()):
		var control := tab_order[index]
		control.focus_next = control.get_path_to(tab_order[(index + 1) % tab_order.size()])
		control.focus_previous = control.get_path_to(tab_order[posmod(index - 1, tab_order.size())])


static func _neighbor_row_index(index: int, direction: int, columns: int, card_count: int) -> int:
	var row_start := index - index % columns
	var target_start := row_start + direction * columns
	if target_start < 0 or target_start >= card_count:
		return -1
	var row_count := mini(columns, card_count - row_start)
	var target_count := mini(columns, card_count - target_start)
	var centered_column := float(index - row_start) - float(row_count - 1) * 0.5
	var target_column := clampi(roundi(centered_column + float(target_count - 1) * 0.5), 0, target_count - 1)
	return target_start + target_column


func _horizontal_target(neighbor: Button, card: Button, control: Control, group: Array[Control]) -> Control:
	var targets := _focus_group(neighbor)
	if control == card or targets.size() == 1:
		return neighbor
	if control == group.front():
		return targets.front()
	return targets.back()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _pending.is_empty() or not event.is_action_pressed("ui_cancel"):
		return
	for menu: MenuButton in _menus.values():
		if menu.get_popup().visible:
			return
	get_viewport().set_input_as_handled()
	back_requested.emit()


func _select_entry(entry: Dictionary) -> void:
	if is_visible_in_tree() and _pending.is_empty() and _entries.has(entry):
		_select_slot(int(entry.slot_id))


func _select_slot(slot_id: int) -> void:
	_selected_slot = slot_id
	_selection_by_category[_category] = slot_id
	_creation_focus_by_category.erase(_category)
	for index in range(_entries.size()):
		_cards[index].set_pressed_no_signal(int(_entries[index].slot_id) == slot_id)
		_cards[index].queue_redraw()


func _choose(entry: Dictionary) -> void:
	if not is_visible_in_tree() or not _entries.has(entry) or not bool(entry.get("available", false)) or not _pending.is_empty():
		return
	_select_slot(int(entry.slot_id))
	slot_chosen.emit(int(entry.slot_id), str(entry.token))


func _create(card: Button) -> void:
	if is_visible_in_tree() and card == _new_card and _pending.is_empty():
		_creation_focus_by_category[_category] = true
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
	_confirm.dialog_text = "Удалить сохранение «%s»?" % str(entry.heading)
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
