class_name AdventureOfferSelection
extends VBoxContainer

signal selection_changed(map_id: String)

const CARD_MIN_WIDTH := 240.0
const CARD_MIN_HEIGHT := 144.0

var selected_map_id: String:
	get:
		return _selected_id

var _selected_id := ""
var _buttons: Dictionary[String, Button] = {}
var _group := ButtonGroup.new()
var _difficulty: Label
var _scroll: ScrollContainer
var _grid: GridContainer


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_difficulty = Label.new()
	_difficulty.name = "Difficulty"
	_difficulty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_difficulty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_difficulty.add_theme_font_size_override("font_size", 18)
	add_child(_difficulty)
	_scroll = ScrollContainer.new()
	_scroll.name = "OffersScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 48
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	_scroll.add_child(column)
	_add_spacer(column)
	_grid = GridContainer.new()
	_grid.name = "OffersGrid"
	_grid.columns = 1
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	column.add_child(_grid)
	_add_spacer(column)
	_scroll.resized.connect(_update_columns)
	_group.allow_unpress = false


func _add_spacer(column: VBoxContainer) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)


func configure(passports: Array[Dictionary], difficulty_id: String, settings: AdventureDifficultySettings, confirmed_map_id: String, styles: Dictionary) -> void:
	clear()
	var difficulty := settings.profile(difficulty_id) if settings != null else null
	var difficulty_name := "Не выбрана" if difficulty_id.is_empty() else "Неизвестная"
	if difficulty != null:
		difficulty_name = difficulty.display_name
	_difficulty.text = "Сложность: %s" % difficulty_name
	for passport in passports:
		var id: String = passport.id
		var card := Button.new()
		card.toggle_mode = true
		card.button_group = _group
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = CARD_MIN_HEIGHT
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.add_theme_font_size_override("font_size", 18)
		card.add_theme_color_override("font_pressed_color", Color(0.98, 0.88, 0.65))
		for state in styles:
			card.add_theme_stylebox_override(state, styles[state])
		card.text = "%s\n%d × %d\nАрхитектура: %s\nСтиль: %s" % [passport.name, passport.width, passport.height,
			_architecture_name(passport.architecture_id), _theme_name(passport.theme_id)]
		card.pressed.connect(_select.bind(id))
		_grid.add_child(card)
		_buttons[id] = card
	if _buttons.has(confirmed_map_id):
		_select(confirmed_map_id)
	_update_columns()


func clear() -> void:
	_selected_id = ""
	for card in _grid.get_children():
		_grid.remove_child(card)
		card.queue_free()
	_buttons.clear()
	_grid.columns = 1
	_scroll.scroll_vertical = 0


func focus_selection() -> void:
	if _buttons.has(_selected_id):
		_buttons[_selected_id].grab_focus()
	elif not _buttons.is_empty():
		_buttons.values()[0].grab_focus()


func _select(id: String) -> void:
	if not _buttons.has(id):
		return
	for key in _buttons:
		_buttons[key].set_pressed_no_signal(key == id)
	if _selected_id != id:
		_selected_id = id
		selection_changed.emit(id)


func _update_columns() -> void:
	var separation := _grid.get_theme_constant("h_separation")
	var scrollbar_width := _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var available := maxf(0.0, _scroll.size.x - scrollbar_width)
	_grid.columns = clampi(floori((available + separation) / (CARD_MIN_WIDTH + separation)), 1, maxi(1, _buttons.size()))


static func _architecture_name(id: String) -> String:
	var profile := DungeonGenerationCatalog.definition(id)
	return profile.display_name if profile != null else "Неизвестная"


static func _theme_name(id: String) -> String:
	var definition := AdventureThemeCatalog.definition(id)
	return definition.display_name if definition != null else "Неизвестный"
