class_name MagicalLabel
extends Control

const EFFECT_SHADER := preload("res://shaders/magical_label.gdshader")
const DISPLAY_FONT := preload("res://themes/battle_display_font.tres")

@export_multiline var text := "":
	set(value):
		text = value
		_sync_label()
@export var font: Font = DISPLAY_FONT:
	set(value):
		font = value
		_sync_label()
@export_range(1, 128, 1, "or_greater") var font_size := 24:
	set(value):
		font_size = maxi(value, 1)
		_sync_label()
@export var autowrap_mode: TextServer.AutowrapMode = TextServer.AUTOWRAP_WORD_SMART:
	set(value):
		autowrap_mode = value
		_sync_label()
@export var vertical_alignment: VerticalAlignment = VERTICAL_ALIGNMENT_CENTER:
	set(value):
		vertical_alignment = value
		_sync_label()
@export var effect_profile: MagicalLabelProfile = MagicalLabelProfile.new():
	set(value):
		if effect_profile != null and effect_profile.changed.is_connected(_sync_profile):
			effect_profile.changed.disconnect(_sync_profile)
		effect_profile = value if value != null else MagicalLabelProfile.new()
		if is_node_ready():
			effect_profile.changed.connect(_sync_profile)
			_sync_profile()

var _viewport: SubViewport
var _label: Label
var _display: TextureRect
var _effect: ShaderMaterial
var _transition: Tween
var _revealed := false
var _progress := 0.0
var _padding := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.disable_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.add_child(_label)
	_label.minimum_size_changed.connect(update_minimum_size)
	_display = TextureRect.new()
	_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_display.texture = _viewport.get_texture()
	_effect = ShaderMaterial.new()
	_effect.shader = EFFECT_SHADER
	_effect.set_shader_parameter("glyph_mask", _display.texture)
	_display.material = _effect
	add_child(_display)
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_sync_layout)
	visibility_changed.connect(_on_visibility_changed)
	effect_profile.changed.connect(_sync_profile)
	_sync_label()
	_sync_profile()
	_set_progress(1.0 if _revealed else 0.0)


func _get_minimum_size() -> Vector2:
	if not is_instance_valid(_label):
		return Vector2.ZERO
	return _label.get_minimum_size() + Vector2.ONE * (_padding * 2)


func set_revealed(value: bool, animated := true) -> void:
	if _revealed == value and animated:
		return
	_revealed = value
	if not is_node_ready():
		return
	_stop_transition()
	var target := 1.0 if value else 0.0
	var duration := effect_profile.appear_duration if value else effect_profile.disappear_duration
	if not animated or not is_visible_in_tree() or is_equal_approx(_progress, target) or duration <= 0.0:
		_set_progress(target)
		if value:
			_request_mask()
		return
	_display.show()
	_request_mask()
	_transition = create_tween()
	_transition.tween_method(_set_progress, _progress, target, duration * absf(target - _progress))


func is_revealed() -> bool:
	return _revealed


func _stop_transition() -> void:
	if _transition != null:
		_transition.kill()
		_transition = null


func _set_progress(value: float) -> void:
	_progress = value
	_effect.set_shader_parameter("reveal", value)
	_display.visible = value > 0.0 or _revealed
	if not _display.visible:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _on_visibility_changed() -> void:
	_stop_transition()
	_set_progress(1.0 if _revealed else 0.0)
	if is_visible_in_tree():
		_request_mask()
	else:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _sync_label() -> void:
	if not is_instance_valid(_label):
		return
	_label.text = text
	_label.add_theme_font_override("font", font if font != null else DISPLAY_FONT)
	_label.add_theme_font_size_override("font_size", font_size)
	_label.autowrap_mode = autowrap_mode
	_label.vertical_alignment = vertical_alignment
	_sync_profile()


func _sync_profile() -> void:
	if not is_instance_valid(_effect):
		return
	_padding = effect_profile.padding_for_font(font_size)
	_effect.set_shader_parameter("glyph_size", float(font_size))
	_effect.set_shader_parameter("text_color", effect_profile.text_color)
	_effect.set_shader_parameter("glow_color", effect_profile.glow_color)
	_effect.set_shader_parameter("glow_radius", effect_profile.glow_radius)
	_effect.set_shader_parameter("glow_strength", effect_profile.glow_strength)
	_effect.set_shader_parameter("haze_strength", effect_profile.haze_strength)
	_effect.set_shader_parameter("distortion", effect_profile.distortion)
	_effect.set_shader_parameter("flow", effect_profile.flow)
	_effect.set_shader_parameter("motion_speed", effect_profile.motion_speed)
	_effect.set_shader_parameter("spark_strength", effect_profile.spark_strength)
	_effect.set_shader_parameter("flame_strength", effect_profile.flame_strength)
	_sync_layout()
	update_minimum_size()


func _sync_layout() -> void:
	if not is_instance_valid(_viewport):
		return
	_viewport.size = Vector2i(size.ceil()).max(Vector2i(2, 2))
	_label.position = Vector2.ONE * _padding
	_label.size = (Vector2(_viewport.size) - Vector2.ONE * (_padding * 2)).max(Vector2.ONE)
	_request_mask()


func _request_mask() -> void:
	if is_visible_in_tree() and (_revealed or _progress > 0.0):
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
