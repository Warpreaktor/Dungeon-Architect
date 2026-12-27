@tool
class_name AdventureRouteAction
extends Button

@export_range(16, 48, 1) var preferred_font_size := 20:
	set(value):
		preferred_font_size = value
		if is_node_ready():
			_fit_caption()
@export_range(12, 24, 1) var minimum_font_size := 15
@export_range(0.05, 1.0, 0.05) var response_seconds := 0.15
@export var single_line_caption := false

@onready var _artwork: TextureRect = $Artwork
@onready var _material: ShaderMaterial = _artwork.material

var _highlight := 0.0
var _held := false


func _ready() -> void:
	resized.connect(_fit_caption)
	_fit_caption()
	if Engine.is_editor_hint():
		set_process(false)
		return
	button_down.connect(func() -> void: _held = true)
	button_up.connect(func() -> void: _held = false)
	focus_exited.connect(func() -> void: _held = false)
	visibility_changed.connect(_reset_feedback)
	_reset_feedback()


func _process(delta: float) -> void:
	var active := not disabled and (is_hovered() or has_focus() or _held)
	_highlight = move_toward(_highlight, 1.0 if active else 0.0, delta / response_seconds)
	_material.set_shader_parameter("highlight", _highlight)
	_material.set_shader_parameter("pressed", 1.0 if _held and not disabled else 0.0)
	_material.set_shader_parameter("disabled", 1.0 if disabled else 0.0)


func _reset_feedback() -> void:
	_held = false
	_highlight = 0.0
	_material.set_shader_parameter("highlight", 0.0)
	_material.set_shader_parameter("pressed", 0.0)
	_material.set_shader_parameter("disabled", 1.0 if disabled else 0.0)
	set_process(is_visible_in_tree())


func _fit_caption() -> void:
	if not is_node_ready() or size.x <= 0.0:
		return
	var font := get_theme_font("font")
	var margins := get_theme_stylebox("normal").get_minimum_size()
	var available := maxf(1.0, size.x - margins.x)
	var font_size := preferred_font_size
	var words := PackedStringArray([text]) if single_line_caption else text.split(" ", false)
	while font_size > mini(minimum_font_size, preferred_font_size):
		var longest := 0.0
		for word in words:
			longest = maxf(longest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		if longest <= available:
			break
		font_size -= 1
	if get_theme_font_size("font_size") != font_size:
		add_theme_font_size_override("font_size", font_size)
