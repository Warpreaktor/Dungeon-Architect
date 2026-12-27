class_name AdventureOfferCard
extends AspectRatioContainer

signal pressed

@onready var _button: Button = $CardButton
@onready var _illustration: AdventureRouteIllustration = $CardButton/Padding/Content/Illustration
@onready var _title: Label = $CardButton/Padding/Content/Caption/Title
@onready var _location: Label = $CardButton/Padding/Content/Caption/Location
@onready var _metadata: Label = $CardButton/Padding/Content/Caption/Metadata
@onready var _dimensions: Label = $CardButton/Padding/Content/Caption/Dimensions
@onready var _selection_ring: Panel = $CardButton/SelectionRing
@onready var _focus_ring: Panel = $CardButton/FocusRing
@onready var _base_minimum_size := custom_minimum_size


func _ready() -> void:
	_button.pressed.connect(func() -> void: pressed.emit())
	_button.toggled.connect(func(_value: bool) -> void: _refresh_selection())
	_button.focus_entered.connect(_refresh_selection)
	_button.focus_exited.connect(_refresh_selection)
	_refresh_selection()


func configure(passport: Dictionary, architecture_name: String, theme_name: String, group: ButtonGroup) -> void:
	_button.button_group = group
	_title.text = passport.name
	_illustration.configure_theme(passport.theme_id)
	_location.visible = _illustration.location != null
	_location.text = _illustration.location.display_name if _illustration.location != null else ""
	_metadata.text = "%s · %s" % [theme_name, architecture_name]
	_dimensions.text = "%d × %d" % [passport.width, passport.height]
	_button.accessibility_name = "%s, %s, %s" % [_title.text, _metadata.text, _dimensions.text]


func set_selected(selected: bool) -> void:
	_button.set_pressed_no_signal(selected)
	_refresh_selection()


func focus_card() -> void:
	_button.grab_focus()


func base_minimum_size() -> Vector2:
	return _base_minimum_size


func fit_height(height: float) -> void:
	custom_minimum_size.y = maxf(_base_minimum_size.y, height)


func _refresh_selection() -> void:
	_selection_ring.visible = _button.button_pressed
	_focus_ring.visible = _button.has_focus()
