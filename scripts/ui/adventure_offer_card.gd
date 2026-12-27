class_name AdventureOfferCard
extends AspectRatioContainer

signal pressed

@export_group("Feedback")
@export_range(1.0, 1.10, 0.01) var hover_scale := 1.03
@export_range(1.0, 1.10, 0.01) var selected_scale := 1.05
@export_range(0.0, 8.0, 0.5) var hover_lift := 2.0
@export_range(0.0, 8.0, 0.5) var selected_lift := 4.0
@export_range(0.0, 1.0, 0.05) var hover_glow := 0.45
@export_range(0.0, 1.0, 0.05) var selected_glow := 1.0
@export_range(0.05, 0.6, 0.01) var feedback_duration := 0.18

@onready var _button: Button = $CardSlot/CardButton
@onready var _visual: Control = $CardSlot/CardButton/Visual
@onready var _illustration: AdventureRouteIllustration = $CardSlot/CardButton/Visual/Padding/Content/Illustration
@onready var _title: Label = $CardSlot/CardButton/Visual/Padding/Content/Caption/Title
@onready var _location: Label = $CardSlot/CardButton/Visual/Padding/Content/Caption/Location
@onready var _metadata: Label = $CardSlot/CardButton/Visual/Padding/Content/Caption/Metadata
@onready var _dimensions: Label = $CardSlot/CardButton/Visual/Padding/Content/Caption/Dimensions
@onready var _frame: NinePatchRect = $CardSlot/CardButton/Visual/Frame
@onready var _halo: ColorRect = $CardSlot/CardButton/Visual/Halo
@onready var _focus_ring: Panel = $CardSlot/CardButton/Visual/FocusRing
@onready var _frame_glow: ShaderMaterial = _frame.material
@onready var _halo_glow: ShaderMaterial = _halo.material
@onready var _base_minimum_size := custom_minimum_size

var _hovered := false
var _target_state := -1
var _glow_strength := 0.0
var _feedback: Tween


func _ready() -> void:
	_button.pressed.connect(func() -> void: pressed.emit())
	_button.toggled.connect(func(_value: bool) -> void: _refresh_selection())
	_button.focus_entered.connect(_refresh_selection)
	_button.focus_exited.connect(_refresh_selection)
	_button.mouse_entered.connect(_set_hovered.bind(true))
	_button.mouse_exited.connect(_set_hovered.bind(false))
	_visual.resized.connect(_sync_geometry)
	_halo.resized.connect(_sync_geometry)
	_sync_geometry()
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


func _set_hovered(hovered: bool) -> void:
	_hovered = hovered
	_refresh_selection()


func _sync_geometry() -> void:
	_visual.pivot_offset = _visual.size * 0.5
	_halo_glow.set_shader_parameter("card_size", _visual.size)
	_halo_glow.set_shader_parameter("halo_size", _halo.size)


func _apply_glow(strength: float) -> void:
	_glow_strength = strength
	_frame_glow.set_shader_parameter("intensity", strength)
	_halo_glow.set_shader_parameter("intensity", strength)


func _refresh_selection() -> void:
	var selected := _button.button_pressed
	_focus_ring.visible = _button.has_focus() and not selected
	_visual.z_index = 3 if _hovered else (2 if selected else 0)
	var state := 2 if selected else (1 if _hovered else 0)
	if _target_state == state:
		return
	var initial := _target_state < 0
	_target_state = state
	var target_scale := Vector2.ONE * (selected_scale if selected else (hover_scale if _hovered else 1.0))
	var target_lift := selected_lift if selected else (hover_lift if _hovered else 0.0)
	var target_glow := selected_glow if selected else (hover_glow if _hovered else 0.0)
	if initial:
		_visual.scale = target_scale
		_visual.position.y = -target_lift
		_apply_glow(target_glow)
		return
	if _feedback != null and _feedback.is_valid():
		_feedback.kill()
	_feedback = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_feedback.tween_property(_visual, "scale", target_scale, feedback_duration)
	_feedback.tween_property(_visual, "position:y", -target_lift, feedback_duration)
	_feedback.tween_method(_apply_glow, _glow_strength, target_glow, feedback_duration)
