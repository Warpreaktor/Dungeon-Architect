@tool
class_name AdventureRouteActions
extends HBoxContainer

signal save_exit_requested
signal depart_requested

@export_range(120.0, 500.0, 1.0) var save_width := 268.0:
	set(value):
		save_width = value
		_fit_buttons()
@export_range(120.0, 600.0, 1.0) var depart_width := 320.0:
	set(value):
		depart_width = value
		_fit_buttons()

@onready var _save_slot: Control = $SaveSlot
@onready var _depart_slot: Control = $DepartSlot
@onready var _balance: Control = $Balance
@onready var _save: Button = $SaveSlot/SaveExit
@onready var _depart: Button = $DepartSlot/Depart


func _ready() -> void:
	resized.connect(_fit_layout)
	_save_slot.resized.connect(_fit_buttons)
	_depart_slot.resized.connect(_fit_buttons)
	_fit_layout()
	if not Engine.is_editor_hint():
		_save.pressed.connect(func() -> void: save_exit_requested.emit())
		_depart.pressed.connect(func() -> void: depart_requested.emit())


func set_departure_enabled(enabled: bool) -> void:
	_depart.disabled = not enabled


func can_depart() -> bool:
	return is_visible_in_tree() and not _depart.disabled


func _fit_layout() -> void:
	if not is_node_ready():
		return
	var slot_minimum := maxf(_save_slot.custom_minimum_size.x, _depart_slot.custom_minimum_size.x)
	_balance.visible = size.x >= slot_minimum * 3.0 + get_theme_constant("separation") * 2.0
	_fit_buttons()


func _fit_buttons() -> void:
	if not is_node_ready():
		return
	_save.offset_right = minf(save_width, _save_slot.size.x)
	var half_width := minf(depart_width, _depart_slot.size.x) * 0.5
	_depart.offset_left = -half_width
	_depart.offset_right = half_width
