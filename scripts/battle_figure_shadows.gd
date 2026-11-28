class_name BattleFigureShadows
extends Node2D

var environment: BattleEnvironment
var figures: Dictionary
var animators: Dictionary
var replaced_figures: Dictionary
static var _soft_texture: GradientTexture2D


func configure(value: BattleEnvironment, originals: Dictionary, playback: Dictionary, replaced: Dictionary) -> void:
	environment = value
	figures = originals
	animators = playback
	replaced_figures = replaced
	light_mask = 0


func _process(_delta: float) -> void:
	queue_redraw()


func samples() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for figure in figures:
		if not replaced_figures.has(figure):
			_append_sample(result, figure, figures[figure], null)
	var seen: Dictionary = {}
	for animator in animators.values():
		if animator == null or seen.has(animator.figure):
			continue
		seen[animator.figure] = true
		_append_sample(result, animator.figure, animator.profile, animator)
	return result


func _append_sample(result: Array[Dictionary], figure: TextureRect, visual: CombatVisualProfile, animator: BattleFigureAnimator) -> void:
	if not is_instance_valid(figure) or visual == null or not figure.is_visible_in_tree() or figure.modulate.a <= 0.0:
		return
	var pose := visual.resolve_pose(BattleFigureAnimator.IDLE)
	if pose == null:
		return
	var rect := BattleFigureLayout.visual_rect(figure)
	var anchor := rect.position + CombatVisualPose.point_offset(pose.ground_anchor, rect.size, figure.flip_h)
	var reference_height := rect.size.y / pose.height_scale
	if animator != null:
		anchor = animator.ground
		reference_height = animator.reference_height
	var transform := get_global_transform().affine_inverse() * figure.get_global_transform()
	var height := transform.basis_xform(Vector2(0.0, reference_height)).length()
	if height <= 0.0:
		return
	var elevation := visual.shadow_hover_fraction
	var ground := transform * anchor + Vector2(0.0, elevation * height)
	if animator != null and animator.visual_lift > 0.0:
		var parent_transform := get_global_transform().affine_inverse() * (figure.get_parent() as CanvasItem).get_global_transform()
		var offset := parent_transform.basis_xform(Vector2(0.0, animator.visual_lift))
		ground += offset
		elevation += offset.length() / height
	result.append({"figure": figure, "ground": ground, "height": height, "elevation": elevation,
		"width": visual.shadow_width_fraction, "opacity": figure.modulate.a * visual.shadow_opacity})


func _draw() -> void:
	if not is_instance_valid(environment) or environment.profile == null:
		return
	var config := environment.profile.figure_shadows
	if config == null:
		return
	var active := samples()
	for sample in active:
		_draw_directional(sample, config)
	for sample in active:
		var elevation: float = sample.elevation
		var spread := 1.0 + elevation * config.height_spread
		var extent := Vector2(sample.width, config.contact_depth) * float(sample.height) * spread
		var color := config.color
		color.a *= float(sample.opacity) / (1.0 + elevation * config.height_fade)
		_draw_ellipse(sample.ground, extent, 0.0, color)


func _draw_directional(sample: Dictionary, config: BattleEnvironmentShadowProfile) -> void:
	if config.directional_opacity <= 0.0 or config.directional_length <= 0.0:
		return
	var transform := get_global_transform().affine_inverse() * environment.get_global_transform()
	var reach := transform.basis_xform(Vector2(environment.image_rect().size.x * config.directional_reach, 0.0)).length()
	var ground: Vector2 = sample.ground
	var height: float = sample.height
	var candidates: Array[Dictionary] = []
	for light in environment.profile.lights:
		if light == null or not light.shadows_enabled or light.energy <= 0.0 or not environment.profile.anchors.has(light.anchor_id):
			continue
		var origin := transform * environment.normalized_to_local(environment.profile.anchors[light.anchor_id])
		var delta := ground - origin
		var weight := clampf(1.0 - delta.length() / maxf(reach, 1.0), 0.0, 1.0) * minf(light.energy, 1.0)
		if weight > 0.0:
			candidates.append({"delta": delta, "weight": weight})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.weight > b.weight)
	for candidate in candidates.slice(0, 2):
		var delta: Vector2 = candidate.delta
		var direction := Vector2(delta.x, delta.y * 0.28).normalized()
		if direction.is_zero_approx():
			continue
		var length := height * config.directional_length * (0.65 + 0.35 * float(candidate.weight))
		var color := config.color
		color.a *= config.directional_opacity * float(candidate.weight) * float(sample.opacity) / (1.0 + float(sample.elevation))
		_draw_ellipse(ground + direction * length * 0.33, Vector2(length, height * float(sample.width) * 0.5), direction.angle(), color)


func _draw_ellipse(center: Vector2, extent: Vector2, angle: float, color: Color) -> void:
	draw_set_transform(center, angle)
	draw_texture_rect(_texture(), Rect2(-extent * 0.5, extent), false, color)
	draw_set_transform(Vector2.ZERO)


static func _texture() -> GradientTexture2D:
	if _soft_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.82), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0)])
		_soft_texture = GradientTexture2D.new()
		_soft_texture.gradient = gradient
		_soft_texture.width = 128
		_soft_texture.height = 128
		_soft_texture.fill = GradientTexture2D.FILL_RADIAL
		_soft_texture.fill_from = Vector2(0.5, 0.5)
		_soft_texture.fill_to = Vector2(1.0, 0.5)
	return _soft_texture
