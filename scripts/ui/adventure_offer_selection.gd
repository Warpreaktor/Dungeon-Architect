class_name AdventureOfferSelection
extends VBoxContainer

signal selection_changed(map_id: String)

@export var card_scene: PackedScene
@export_range(0.5, 1.0, 0.01) var card_height_fraction := 0.88
@export_range(16, 42, 1) var minimum_title_font_size := 24

var selected_map_id: String:
	get:
		return _selected_id

var _selected_id := ""
var _buttons: Dictionary[String, AdventureOfferCard] = {}
var _group := ButtonGroup.new()
@onready var _title: Label = $Header/Title
@onready var _title_font_size := _title.get_theme_font_size("font_size")
@onready var _raid: Label = $Header/TopLine/Raid
@onready var _gold: Label = $Header/TopLine/Status/Wallet/Amount
@onready var _difficulty: Label = $Header/TopLine/Status/Difficulty
@onready var _error: Label = $Header/Error
var _scroll: ScrollContainer
var _grid: GridContainer
var _depth: AdventureDepthView
var _offer_dimensions: Dictionary[String, Vector2i] = {}


func _ready() -> void:
	_scroll = $OffersScroll
	_grid = $OffersScroll/Column/OffersGrid
	_depth = $OffersScroll/Column/TopSpace/AdventureDepthView
	_scroll.resized.connect(_update_columns)
	_title.resized.connect(_fit_title)
	_fit_title()
	_group.allow_unpress = false


func configure(passports: Array[Dictionary], difficulty_id: String, settings: AdventureDifficultySettings, confirmed_map_id: String, history: Array[Dictionary] = []) -> void:
	clear()
	_depth.configure(history)
	var difficulty := settings.profile(difficulty_id) if settings != null else null
	var difficulty_name := "Не выбрана" if difficulty_id.is_empty() else "Неизвестная"
	if difficulty != null:
		difficulty_name = difficulty.display_name
	_difficulty.text = difficulty_name
	for passport in passports:
		var id: String = passport.id
		_offer_dimensions[id] = Vector2i(passport.width, passport.height)
		var card := card_scene.instantiate() as AdventureOfferCard
		_grid.add_child(card)
		card.configure(passport, _architecture_name(passport.architecture_id), _theme_name(passport.theme_id), _group)
		card.pressed.connect(_select.bind(id))
		_buttons[id] = card
	if _buttons.has(confirmed_map_id):
		_select(confirmed_map_id)
	_update_columns()


func update_header(raid_number: int, gold: int) -> void:
	_raid.text = "Поход %d" % raid_number
	_gold.text = str(gold)
	_gold.accessibility_name = "Золото: %d" % gold


func show_error(message: String) -> void:
	_error.text = message
	_error.visible = not message.is_empty()


func clear() -> void:
	show_error("")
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
		_buttons[_selected_id].focus_card()
	elif not _buttons.is_empty():
		_buttons.values()[0].focus_card()


func _select(id: String) -> void:
	if not _buttons.has(id):
		return
	for key in _buttons:
		_buttons[key].set_selected(key == id)
	if _selected_id != id:
		_selected_id = id
		_depth.set_candidate(_offer_dimensions[id])
		selection_changed.emit(id)


func _fit_title() -> void:
	if _title.size.x <= 0.0:
		return
	var font := _title.get_theme_font("font")
	var font_size := _title_font_size
	var minimum := mini(minimum_title_font_size, font_size)
	while font_size > minimum and font.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > _title.size.x:
		font_size -= 1
	if _title.get_theme_font_size("font_size") != font_size:
		_title.add_theme_font_size_override("font_size", font_size)


func _update_columns() -> void:
	if _buttons.is_empty():
		return
	var reference: AdventureOfferCard = _buttons.values()[0]
	var separation := _grid.get_theme_constant("h_separation")
	var scrollbar_width := _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var available := maxf(0.0, _scroll.size.x - scrollbar_width)
	var minimum := reference.base_minimum_size()
	_grid.columns = clampi(floori((available + separation) / (minimum.x + separation)), 1, _buttons.size())
	var slot_width := (available - separation * (_grid.columns - 1)) / _grid.columns
	var card_height := minf(_scroll.size.y * card_height_fraction, slot_width / reference.ratio)
	for card in _buttons.values():
		card.fit_height(card_height)


static func _architecture_name(id: String) -> String:
	var profile := DungeonGenerationCatalog.definition(id)
	return profile.display_name if profile != null else "Неизвестная"


static func _theme_name(id: String) -> String:
	var definition := AdventureThemeCatalog.definition(id)
	return definition.display_name if definition != null else "Неизвестный"
