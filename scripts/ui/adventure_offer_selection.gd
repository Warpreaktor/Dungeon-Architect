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
var _depth: AdventureDepthView
var _offer_dimensions: Dictionary[String, Vector2i] = {}


func _ready() -> void:
	_difficulty = $Difficulty
	_scroll = $OffersScroll
	_grid = $OffersScroll/Column/OffersGrid
	_depth = $OffersScroll/Column/TopSpace/AdventureDepthView
	_scroll.resized.connect(_update_columns)
	_group.allow_unpress = false


func configure(passports: Array[Dictionary], difficulty_id: String, settings: AdventureDifficultySettings, confirmed_map_id: String, history: Array[Dictionary] = []) -> void:
	clear()
	_depth.configure(history)
	var difficulty := settings.profile(difficulty_id) if settings != null else null
	var difficulty_name := "Не выбрана" if difficulty_id.is_empty() else "Неизвестная"
	if difficulty != null:
		difficulty_name = difficulty.display_name
	_difficulty.text = "Сложность: %s" % difficulty_name
	for passport in passports:
		var id: String = passport.id
		_offer_dimensions[id] = Vector2i(passport.width, passport.height)
		var card := Button.new()
		card.toggle_mode = true
		card.button_group = _group
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = CARD_MIN_HEIGHT
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.theme_type_variation = &"AdventureOffer"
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
	_offer_dimensions.clear()
	_depth.configure([])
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
		_depth.set_candidate(_offer_dimensions[id])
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
