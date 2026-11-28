class_name BattleEnvironmentParticles
extends CPUParticles2D

static var _dust_texture: GradientTexture2D


func configure(profile: BattleEnvironmentParticleProfile, source_size: Vector2) -> void:
	position = profile.bounds.get_center() * source_size
	texture = profile.texture if profile.texture != null else _soft_particle()
	amount = maxi(1, profile.amount)
	lifetime = profile.lifetime
	preprocess = lifetime
	randomness = 0.5
	local_coords = true
	emission_shape = EMISSION_SHAPE_RECTANGLE
	emission_rect_extents = profile.bounds.size * source_size * 0.5
	direction = profile.direction.normalized() if not profile.direction.is_zero_approx() else Vector2.RIGHT
	spread = profile.spread
	gravity = Vector2.ZERO
	initial_velocity_min = maxf(0.0, minf(profile.speed_range.x, profile.speed_range.y)) * source_size.x
	initial_velocity_max = maxf(initial_velocity_min, maxf(profile.speed_range.x, profile.speed_range.y) * source_size.x)
	var texture_width := maxf(1.0, texture.get_width())
	scale_amount_min = maxf(0.0, minf(profile.size_range.x, profile.size_range.y)) * source_size.x / texture_width
	scale_amount_max = maxf(scale_amount_min, maxf(profile.size_range.x, profile.size_range.y) * source_size.x / texture_width)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.7, 1.0])
	var transparent := Color(profile.color, 0.0)
	ramp.colors = PackedColorArray([transparent, profile.color, profile.color, transparent])
	color_ramp = ramp
	var canvas_material := CanvasItemMaterial.new()
	canvas_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = canvas_material
	emitting = profile.amount > 0


static func _soft_particle() -> GradientTexture2D:
	if _dust_texture == null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
		_dust_texture = GradientTexture2D.new()
		_dust_texture.gradient = gradient
		_dust_texture.width = 16
		_dust_texture.height = 16
		_dust_texture.fill = GradientTexture2D.FILL_RADIAL
		_dust_texture.fill_from = Vector2(0.5, 0.5)
		_dust_texture.fill_to = Vector2(1.0, 0.5)
	return _dust_texture
