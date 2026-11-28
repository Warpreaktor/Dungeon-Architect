class_name BattleEnvironmentFog
extends ColorRect

const FOG_SHADER := preload("res://shaders/battle_environment_fog.gdshader")
static var _noise_texture: ImageTexture
var _profile: BattleEnvironmentFogProfile
var _fog_material: ShaderMaterial
var _dispersion := 0.0
var _dispersion_tween: Tween


func configure(profile: BattleEnvironmentFogProfile, source_size: Vector2, phase: Vector2) -> void:
	_profile = profile
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = profile.bounds.position * source_size
	size = profile.bounds.size * source_size
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = FOG_SHADER
	_fog_material.set_shader_parameter("noise_map", _shared_noise())
	_fog_material.set_shader_parameter("fog_color", profile.color)
	_fog_material.set_shader_parameter("density", profile.density)
	_fog_material.set_shader_parameter("drift", profile.drift)
	_fog_material.set_shader_parameter("noise_scale", profile.noise_scale)
	_fog_material.set_shader_parameter("phase", phase)
	_fog_material.set_shader_parameter("region_origin", profile.bounds.position)
	_fog_material.set_shader_parameter("region_size", profile.bounds.size)
	_fog_material.set_shader_parameter("dispersion_radius", profile.dispersion_radius)
	material = _fog_material


func disperse(point: Vector2, intensity: float) -> void:
	if _profile.dispersion_strength <= 0.0 or intensity <= 0.0:
		return
	if not _profile.bounds.grow_individual(_profile.dispersion_radius.x, _profile.dispersion_radius.y, _profile.dispersion_radius.x, _profile.dispersion_radius.y).has_point(point):
		return
	if _dispersion_tween != null and _dispersion_tween.is_valid():
		_dispersion_tween.kill()
	_fog_material.set_shader_parameter("dispersion_center", point)
	var strength := maxf(_dispersion, clampf(_profile.dispersion_strength * intensity, 0.0, 1.0))
	_dispersion_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_dispersion_tween.tween_method(_set_dispersion, _dispersion, strength, _profile.dispersion_rise)
	_dispersion_tween.tween_method(_set_dispersion, strength, 0.0, _profile.dispersion_recovery)


func reset_dispersion() -> void:
	if _dispersion_tween != null and _dispersion_tween.is_valid():
		_dispersion_tween.kill()
	_dispersion_tween = null
	_set_dispersion(0.0)


func _set_dispersion(value: float) -> void:
	_dispersion = value
	_fog_material.set_shader_parameter("dispersion", value)


func _exit_tree() -> void:
	reset_dispersion()


static func _shared_noise() -> ImageTexture:
	if _noise_texture == null:
		var noise := FastNoiseLite.new()
		noise.seed = 1729
		noise.frequency = 0.011
		noise.fractal_octaves = 2
		_noise_texture = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	return _noise_texture
