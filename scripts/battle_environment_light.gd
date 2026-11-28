class_name BattleEnvironmentLight
extends Node2D

const FLAME_SHADER := preload("res://shaders/procedural_fire.gdshader")
const SPARK_TEXTURE := preload("res://assets/effects/fire_spark.png")
const TEXTURE_SIZE := 256

static var _light_texture: GradientTexture2D
var _profile: BattleEnvironmentLightProfile
var _rng := RandomNumberGenerator.new()
var _light: PointLight2D
var _flame: ColorRect
var _flame_material: ShaderMaterial
var _sparks: CPUParticles2D
var _tween: Tween
var _radius: float
var _flame_size: Vector2
var _flicker: float = 1.0
var _reaction_dim := 1.0
var _reaction_gust := 0.0


func configure(profile: BattleEnvironmentLightProfile, source_size: Vector2, light_mask: int) -> void:
	_profile = profile
	_rng.randomize()
	_radius = maxf(0.0, profile.light_radius) * source_size.x
	_flame_size = profile.flame_size * source_size
	if _radius > 0.0 and profile.energy > 0.0:
		_light = PointLight2D.new()
		_light.name = "WallLight"
		_light.texture = _radial_texture()
		_light.range_item_cull_mask = light_mask
		_light.blend_mode = Light2D.BLEND_MODE_ADD
		_light.color = profile.light_color
		_light.energy = profile.energy
		_light.shadow_enabled = profile.shadows_enabled
		_light.shadow_color = profile.shadow_color
		_light.shadow_filter = Light2D.SHADOW_FILTER_PCF13
		_light.shadow_filter_smooth = profile.shadow_smooth
		_light.texture_scale = 2.0 * _radius / TEXTURE_SIZE
		add_child(_light)
	if _flame_size.x > 0.0 and _flame_size.y > 0.0:
		_build_flame()
		if profile.spark_count > 0:
			_build_sparks()
	_apply_flicker(1.0)
	if profile.flicker_strength > 0.0:
		_next_flicker()


func _build_flame() -> void:
	_flame = ColorRect.new()
	_flame.name = "Flame"
	_flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flame_material = ShaderMaterial.new()
	_flame_material.shader = FLAME_SHADER
	_flame_material.set_shader_parameter("phase", _rng.randf_range(0.0, 1000.0))
	_flame_material.set_shader_parameter("speed", _profile.flame_speed)
	_flame_material.set_shader_parameter("sway", _profile.flame_sway)
	_flame.material = _flame_material
	add_child(_flame)


func _build_sparks() -> void:
	_sparks = CPUParticles2D.new()
	_sparks.name = "Sparks"
	_sparks.texture = SPARK_TEXTURE
	_sparks.amount = _profile.spark_count
	_sparks.lifetime = 1.1
	_sparks.preprocess = 0.6
	_sparks.randomness = 0.7
	_sparks.local_coords = true
	_sparks.position = Vector2(0.0, -_flame_size.y * 0.35)
	_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_sparks.emission_rect_extents = Vector2(_flame_size.x * 0.16, _flame_size.y * 0.08)
	_sparks.direction = Vector2.UP
	_sparks.spread = 25.0
	_sparks.gravity = Vector2(0.0, -_flame_size.y * 0.15)
	_sparks.initial_velocity_min = _flame_size.y * 0.5
	_sparks.initial_velocity_max = _flame_size.y * 1.2
	var particle_scale := _flame_size.x * 0.045 / maxf(1.0, SPARK_TEXTURE.get_width())
	_sparks.scale_amount_min = particle_scale * 0.6
	_sparks.scale_amount_max = particle_scale * 1.5
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.9, 0.5, 0.0), Color(1.0, 0.9, 0.5), Color(1.0, 0.44, 0.08, 0.8), Color(0.7, 0.18, 0.03, 0.0)])
	_sparks.color_ramp = ramp
	add_child(_sparks)


func _next_flicker() -> void:
	var interval := _profile.flicker_interval
	var duration := _rng.randf_range(maxf(0.03, minf(interval.x, interval.y)), maxf(0.03, maxf(interval.x, interval.y)))
	var strength := _profile.flicker_strength
	_tween = create_tween()
	_tween.tween_method(_apply_flicker, _flicker, _rng.randf_range(1.0 - strength, 1.0 + strength), duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_next_flicker)


func _apply_flicker(value: float) -> void:
	_flicker = value
	if _light != null:
		_light.energy = _profile.energy * value * _reaction_dim * (1.0 + _reaction_gust * 0.35)
		_light.texture_scale = 2.0 * _radius / TEXTURE_SIZE * (0.7 + 0.3 * value)
		var blend := 0.0
		if _profile.flicker_strength > 0.0:
			blend = clampf(0.5 + (value - 1.0) / (_profile.flicker_strength * 2.0), 0.0, 1.0)
		_light.color = _profile.light_color.lerp(_profile.flicker_color, blend)
	if _flame != null:
		_flame.size = _flame_size * Vector2((0.8 + 0.2 * value) * (1.0 + _reaction_gust * 0.6), (0.5 + 0.5 * value) * (1.0 + _reaction_gust * 0.25))
		_flame.position = Vector2(-_flame.size.x * 0.5, -_flame.size.y)
		_flame_material.set_shader_parameter("intensity", clampf(value * _reaction_dim * (1.0 + _reaction_gust * 0.35), 0.0, 1.8))
		_flame_material.set_shader_parameter("sway", clampf(_profile.flame_sway + _reaction_gust, 0.0, 1.0))


func set_reaction(dim: float, gust: float) -> void:
	_reaction_dim = dim
	_reaction_gust = gust
	_apply_flicker(_flicker)


func _exit_tree() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()


static func _radial_texture() -> GradientTexture2D:
	if _light_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(0.8, 0.8, 0.8), Color(0.35, 0.35, 0.35), Color(0.065, 0.065, 0.065), Color.BLACK])
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = gradient
		_light_texture.width = TEXTURE_SIZE
		_light_texture.height = TEXTURE_SIZE
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
	return _light_texture
