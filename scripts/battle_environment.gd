@tool
class_name BattleEnvironment
extends Control

enum DrawOrder { BACKGROUND = 0, FLOOR = 1, FIGURES = 2, FOREGROUND = 8, HUD = 9 }

const ENVIRONMENT_LIGHT_MASK := 2
const WAVE_SHADER := preload("res://shaders/battle_environment_wave.gdshader")
const WAVE_GRID := Vector2i(8, 24)

var profile: BattleEnvironmentProfile
var _stage_rect := Rect2()
var _image_rect := Rect2()
var _layout_image_rect := Rect2()
var _plane_rects: Dictionary = {}
var _camera_offset := Vector2.ZERO
var _camera_zoom := 1.0
var _motion_time := 0.0
var _ambient_motion_enabled := true
var _wave_materials: Array[ShaderMaterial] = []
var _wave_amplitudes: Array[Vector2] = []
var _stage_is_set := false
var _planes: Dictionary = {}
var _contents: Dictionary = {}
var _layer_slots: Dictionary[String, Control] = {}
var _fog_layers: Array[BattleEnvironmentFog] = []
var _light_sources: Array[BattleEnvironmentLight] = []
var _reaction_tween: Tween
var _reaction_dim := 1.0
var _reaction_strength := 0.0
var _reaction_flash: PointLight2D
var _reaction_dust: CPUParticles2D
var _reaction_point := Vector2.ZERO
var _reaction_ground := Vector2.ZERO


func _ready() -> void:
	set_process(false)
	if Engine.is_editor_hint():
		_setup_editor_preview()
		return
	if not resized.is_connected(_layout_layers):
		resized.connect(_layout_layers)
	if profile == null or _planes.is_empty():
		set_profile(BattleEnvironmentCatalog.get_profile())
	else:
		_layout_layers()
		_update_motion_processing()


func _setup_editor_preview() -> void:
	profile = BattleEnvironmentCatalog.DEFAULT_PROFILE
	$Backdrop.color = profile.backdrop_color
	var image := $Background/Content/Image as TextureRect
	image.texture = profile.background
	image.modulate = profile.background_tint * profile.ambient_tint
	_register_plane(BattleEnvironmentLayer.LayerPlane.BACKGROUND, $Background)
	resized.connect(_layout_editor_preview)
	var bottom := get_parent().get_node_or_null("OuterMargin/Main/BottomPanel") as Control
	if bottom != null:
		bottom.item_rect_changed.connect(_layout_editor_preview)
	_layout_editor_preview.call_deferred()


func _layout_editor_preview() -> void:
	if not is_inside_tree():
		return
	var bottom := get_parent().get_node_or_null("OuterMargin/Main/BottomPanel") as Control
	var stage_bottom := (get_global_transform().affine_inverse() * bottom.global_position).y if bottom != null and bottom.visible else size.y
	set_stage_rect(Rect2(Vector2.ZERO, Vector2(size.x, clampf(stage_bottom, 0.0, size.y))))


func set_profile(value: BattleEnvironmentProfile) -> void:
	var next := value if BattleEnvironmentProfile.is_usable(value) else BattleEnvironmentCatalog.DEFAULT_PROFILE
	if not BattleEnvironmentProfile.is_usable(next):
		set_process(false)
		return
	if profile == next and not _planes.is_empty():
		return
	reset_reactions()
	_light_sources.clear()
	for plane in [$Background, $FloorEffects, $Foreground]:
		var content: Control = plane.get_node("Content")
		for child in content.get_children():
			if child.owner == null and child != $Background/Content/Image:
				content.remove_child(child)
				child.queue_free()
	_planes.clear()
	_contents.clear()
	_layer_slots.clear()
	_fog_layers.clear()
	_plane_rects.clear()
	_wave_materials.clear()
	_wave_amplitudes.clear()
	_camera_offset = Vector2.ZERO
	_camera_zoom = 1.0
	_motion_time = 0.0
	profile = next
	$Backdrop.color = profile.backdrop_color
	set_process(false)
	_register_plane(BattleEnvironmentLayer.LayerPlane.BACKGROUND, $Background)
	_register_plane(BattleEnvironmentLayer.LayerPlane.FLOOR, $FloorEffects)
	_register_plane(BattleEnvironmentLayer.LayerPlane.FOREGROUND, $Foreground)
	var background: Control = _contents[BattleEnvironmentLayer.LayerPlane.BACKGROUND]
	var image: TextureRect = $Background/Content/Image
	image.texture = _make_canvas_texture(profile.background, profile.background_normal)
	image.modulate = profile.background_tint * profile.ambient_tint
	if profile.environment_scene != null:
		_add_scene(background, profile.environment_scene)
	for layer in profile.layers:
		if layer != null and _contents.has(layer.plane):
			_add_layer(layer)
	for occluder in profile.occluders:
		if occluder != null and not occluder.polygon.is_empty():
			_add_occluder(background, occluder, profile.background.get_size())
	for light in profile.lights:
		if light != null and profile.anchors.has(light.anchor_id):
			var source := BattleEnvironmentLight.new()
			source.position = profile.anchors[light.anchor_id] * profile.background.get_size()
			background.add_child(source)
			source.configure(light, profile.background.get_size(), ENVIRONMENT_LIGHT_MASK)
			_light_sources.append(source)
	_add_atmosphere()
	_layout_layers()
	_update_motion_processing()


func set_stage_rect(value: Rect2) -> void:
	if _stage_is_set and _stage_rect.is_equal_approx(value):
		return
	_stage_rect = value
	_stage_is_set = true
	_layout_layers()


func stage_rect() -> Rect2:
	return (_stage_rect if _stage_is_set else Rect2(Vector2.ZERO, size)).intersection(Rect2(Vector2.ZERO, size))


func image_rect(plane: BattleEnvironmentLayer.LayerPlane = BattleEnvironmentLayer.LayerPlane.BACKGROUND) -> Rect2:
	return _plane_rects.get(plane, _image_rect)


func layout_image_rect() -> Rect2:
	return _layout_image_rect


func normalized_to_local(point: Vector2, plane: BattleEnvironmentLayer.LayerPlane = BattleEnvironmentLayer.LayerPlane.BACKGROUND) -> Vector2:
	var rect := image_rect(plane)
	return rect.position + point * rect.size


func local_to_normalized(point: Vector2, plane: BattleEnvironmentLayer.LayerPlane = BattleEnvironmentLayer.LayerPlane.BACKGROUND) -> Vector2:
	var rect := image_rect(plane)
	if not rect.has_area():
		return Vector2.ZERO
	return (point - rect.position) / rect.size


func set_camera_motion(offset: Vector2, zoom: float = 1.0) -> void:
	_camera_offset = offset
	_camera_zoom = maxf(1.0, zoom)
	_apply_camera_motion()


func set_ambient_motion_enabled(enabled: bool) -> void:
	_ambient_motion_enabled = enabled
	for i in _wave_materials.size():
		_wave_materials[i].set_shader_parameter("amplitude", _wave_amplitudes[i] * (1.0 + _reaction_strength * (profile.reactions.cloth_gust if profile != null and profile.reactions != null else 0.0)) if enabled else Vector2.ZERO)
	_update_motion_processing()
	_apply_camera_motion()


func _update_motion_processing() -> void:
	set_process(profile != null and _ambient_motion_enabled and not profile.parallax_idle_amplitude.is_zero_approx() and profile.parallax_idle_speed > 0.0)


func _process(delta: float) -> void:
	if profile == null:
		set_process(false)
		return
	_motion_time += delta * profile.parallax_idle_speed
	_apply_camera_motion()


func layer_content(plane: BattleEnvironmentLayer.LayerPlane) -> Control:
	return _contents.get(plane) as Control


func floor_clip() -> Control:
	return _planes.get(BattleEnvironmentLayer.LayerPlane.FLOOR) as Control


func layer_slot(layer_id: String) -> Control:
	return _layer_slots.get(layer_id) as Control


static func cover_rect(area: Rect2, source_size: Vector2, alignment: Vector2) -> Rect2:
	if area.size.x <= 0.0 or area.size.y <= 0.0 or source_size.x <= 0.0 or source_size.y <= 0.0:
		return Rect2(area.position, Vector2.ZERO)
	var factor := maxf(area.size.x / source_size.x, area.size.y / source_size.y)
	var drawn_size := source_size * factor
	return Rect2(area.position + (area.size - drawn_size) * alignment.clamp(Vector2.ZERO, Vector2.ONE), drawn_size)


func disperse_fog(global_point: Vector2, intensity: float = 1.0) -> void:
	if not _image_rect.has_area():
		return
	var point := get_global_transform().affine_inverse() * global_point
	for fog in _fog_layers:
		fog.disperse(local_to_normalized(point, fog._profile.plane), intensity)


func reset_fog_dispersion() -> void:
	for fog in _fog_layers:
		fog.reset_dispersion()


func begin_reaction(event: Dictionary, impact: BattleImpactProfile) -> void:
	if profile == null or profile.reactions == null:
		return
	_stop_reaction_tween()
	var intensity := impact.intensity_for(event) if impact != null else 1.0
	var dim := 1.0 - minf(0.65, profile.reactions.windup_dim * intensity)
	if BattleImpactProfile.is_miss(event):
		dim = lerpf(1.0, dim, profile.reactions.miss_multiplier)
	_reaction_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_reaction_tween.tween_method(_set_reaction_dim, _reaction_dim, dim, profile.reactions.windup_seconds)
	_reaction_tween.parallel().tween_method(_set_reaction_strength, _reaction_strength, 0.0, profile.reactions.windup_seconds)
	if is_instance_valid(_reaction_flash) and _reaction_flash.enabled:
		_reaction_tween.parallel().tween_property(_reaction_flash, "energy", 0.0, profile.reactions.windup_seconds)


func contact_reaction(event: Dictionary, impact: BattleImpactProfile, global_point: Vector2, global_ground: Vector2, magical: bool = false) -> void:
	var intensity := impact.intensity_for(event) if impact != null else 1.0
	if profile == null or profile.reactions == null:
		if not BattleImpactProfile.is_miss(event):
			disperse_fog(global_ground, intensity)
		return
	var config := profile.reactions
	_stop_reaction_tween()
	var missed := BattleImpactProfile.is_miss(event)
	if is_instance_valid(_reaction_dust):
		_reaction_dust.free()
		_reaction_dust = null
	var strength := intensity * (config.magic_multiplier if magical else 1.0)
	if missed:
		strength *= config.miss_multiplier
	var stage := stage_rect()
	if not stage.has_area():
		reset_reactions()
		return
	_reaction_point = (get_global_transform().affine_inverse() * global_point - stage.position) / stage.size
	_reaction_ground = (get_global_transform().affine_inverse() * global_ground - stage.position) / stage.size
	if not missed:
		disperse_fog(global_ground, strength * config.fog_multiplier)
		if config.flash_energy > 0.0 and config.flash_radius > 0.0:
			if not is_instance_valid(_reaction_flash):
				_reaction_flash = PointLight2D.new()
				_reaction_flash.texture = BattleEnvironmentLight._radial_texture()
				_reaction_flash.range_item_cull_mask = ENVIRONMENT_LIGHT_MASK
				_reaction_flash.blend_mode = Light2D.BLEND_MODE_ADD
				_contents[BattleEnvironmentLayer.LayerPlane.BACKGROUND].add_child(_reaction_flash)
			_reaction_flash.texture_scale = 2.0 * config.flash_radius * profile.background.get_width() / BattleEnvironmentLight.TEXTURE_SIZE
			var ink := impact.hit_color if impact != null else Color.WHITE
			if impact != null and BattleImpactProfile.is_critical(event):
				ink = impact.critical_color
			elif impact != null and BattleImpactProfile.is_block(event):
				ink = impact.block_color
			_reaction_flash.color = ink
			_reaction_flash.enabled = true
			_reaction_flash.energy = config.flash_energy * strength
		_spawn_reaction_dust(strength)
	elif is_instance_valid(_reaction_flash):
		_reaction_flash.enabled = false
	_position_reaction_nodes()
	_set_reaction_dim(1.0)
	_set_reaction_strength(strength)
	_reaction_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reaction_tween.tween_method(_set_reaction_strength, strength, 0.0, config.recovery_seconds)
	if is_instance_valid(_reaction_flash) and _reaction_flash.enabled:
		_reaction_tween.tween_property(_reaction_flash, "energy", 0.0, minf(config.recovery_seconds, maxf(0.12, impact.effect_seconds * 1.8 if impact != null else 0.4)))
	_reaction_tween.chain().tween_callback(_finish_reaction)


func _spawn_reaction_dust(strength: float) -> void:
	var config := profile.reactions
	if config.dust_amount <= 0:
		return
	if is_instance_valid(_reaction_dust):
		_reaction_dust.free()
	var dust := BattleEnvironmentParticleProfile.new()
	dust.bounds = Rect2(-0.025, -0.008, 0.05, 0.016)
	dust.amount = clampi(roundi(config.dust_amount * strength), 1, 64)
	dust.lifetime = config.recovery_seconds
	dust.color = config.dust_color
	dust.direction = Vector2.UP
	dust.spread = 85.0
	dust.speed_range = config.dust_speed * strength
	dust.size_range = config.dust_size
	var emitter := BattleEnvironmentParticles.new()
	emitter.configure(dust, profile.background.get_size())
	emitter.emitting = false
	emitter.preprocess = 0.0
	emitter.one_shot = true
	emitter.explosiveness = 0.9
	_contents[BattleEnvironmentLayer.LayerPlane.FLOOR].add_child(emitter)
	_reaction_dust = emitter
	emitter.restart()
	emitter.emitting = true


func _position_reaction_nodes() -> void:
	if profile == null:
		return
	var source_size := profile.background.get_size()
	var stage := stage_rect()
	if is_instance_valid(_reaction_flash):
		_reaction_flash.position = local_to_normalized(stage.position + _reaction_point * stage.size) * source_size
	if is_instance_valid(_reaction_dust):
		_reaction_dust.position = local_to_normalized(stage.position + _reaction_ground * stage.size, BattleEnvironmentLayer.LayerPlane.FLOOR) * source_size


func _set_reaction_dim(value: float) -> void:
	_reaction_dim = value
	var background := layer_content(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	if is_instance_valid(background):
		background.modulate = Color(value, value, value, 1.0)
	_update_reaction_lights()


func _set_reaction_strength(value: float) -> void:
	_reaction_strength = value
	if profile == null or profile.reactions == null:
		return
	for i in _wave_materials.size():
		_wave_materials[i].set_shader_parameter("amplitude", _wave_amplitudes[i] * (1.0 + value * profile.reactions.cloth_gust) if _ambient_motion_enabled else Vector2.ZERO)
	_update_reaction_lights()


func _update_reaction_lights() -> void:
	if profile == null or profile.reactions == null:
		return
	for source in _light_sources:
		source.set_reaction(_reaction_dim, _reaction_strength * profile.reactions.flame_gust)


func _stop_reaction_tween() -> void:
	if _reaction_tween != null and _reaction_tween.is_valid():
		_reaction_tween.kill()
	_reaction_tween = null


func _finish_reaction() -> void:
	_set_reaction_dim(1.0)
	_set_reaction_strength(0.0)
	if is_instance_valid(_reaction_flash):
		_reaction_flash.enabled = false
	if is_instance_valid(_reaction_dust):
		_reaction_dust.queue_free()
		_reaction_dust = null


func reset_reactions() -> void:
	_stop_reaction_tween()
	_finish_reaction()
	if is_instance_valid(_reaction_flash):
		_reaction_flash.free()
	_reaction_flash = null
	reset_fog_dispersion()


func _add_atmosphere() -> void:
	var source_size := profile.background.get_size()
	for fog_profile in profile.fog_layers:
		if fog_profile == null or fog_profile.density <= 0.0 or not fog_profile.bounds.has_area() or not _contents.has(fog_profile.plane):
			continue
		var fog := BattleEnvironmentFog.new()
		if not fog_profile.layer_id.is_empty():
			fog.name = fog_profile.layer_id
		var index := float(_fog_layers.size())
		fog.configure(fog_profile, source_size, Vector2(index * 0.37, index * 0.61))
		_contents[fog_profile.plane].add_child(fog)
		_fog_layers.append(fog)
	for particle_profile in profile.ambient_particles:
		if particle_profile == null or particle_profile.amount <= 0 or not particle_profile.bounds.has_area() or not _contents.has(particle_profile.plane):
			continue
		var particles := BattleEnvironmentParticles.new()
		if not particle_profile.layer_id.is_empty():
			particles.name = particle_profile.layer_id
		particles.configure(particle_profile, source_size)
		_contents[particle_profile.plane].add_child(particles)


func _register_plane(plane: BattleEnvironmentLayer.LayerPlane, clip: Control) -> void:
	clip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_planes[plane] = clip
	var content: Control = clip.get_node("Content")
	content.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_contents[plane] = content


func _add_layer(layer: BattleEnvironmentLayer) -> void:
	var source_size := profile.background.get_size()
	var bounds := Rect2(layer.bounds.position * source_size, layer.bounds.size * source_size)
	var slot := Control.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.position = bounds.position
	slot.size = bounds.size
	slot.modulate = layer.tint
	_contents[layer.plane].add_child(slot)
	if not layer.layer_id.is_empty() and not _layer_slots.has(layer.layer_id):
		slot.name = layer.layer_id
		_layer_slots[layer.layer_id] = slot
	if layer.texture != null:
		if layer.wave_amplitude.is_zero_approx():
			_add_texture(slot, layer.texture, Rect2(Vector2.ZERO, bounds.size), Color.WHITE, layer.normal_map)
		else:
			_add_wave(slot, layer, bounds.size)
	if layer.scene != null:
		_add_scene(slot, layer.scene)


func _add_texture(parent: Control, texture: Texture2D, bounds: Rect2, tint: Color, normal_map: Texture2D = null) -> void:
	var image := TextureRect.new()
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture = _make_canvas_texture(texture, normal_map)
	image.modulate = tint * profile.ambient_tint
	image.light_mask = ENVIRONMENT_LIGHT_MASK
	image.position = bounds.position
	image.size = bounds.size
	parent.add_child(image)


func _add_wave(slot: Control, layer: BattleEnvironmentLayer, extent: Vector2) -> void:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for y in range(WAVE_GRID.y + 1):
		for x in range(WAVE_GRID.x + 1):
			var uv := Vector2(float(x) / WAVE_GRID.x, float(y) / WAVE_GRID.y)
			vertices.append(Vector3(uv.x * extent.x, uv.y * extent.y, 0.0))
			uvs.append(uv)
	for y in WAVE_GRID.y:
		for x in WAVE_GRID.x:
			var i := y * (WAVE_GRID.x + 1) + x
			var j := i + WAVE_GRID.x + 1
			indices.append_array(PackedInt32Array([i, i + 1, j, i + 1, j + 1, j]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var image := MeshInstance2D.new()
	image.mesh = mesh
	image.texture = _make_canvas_texture(layer.texture, layer.normal_map)
	image.modulate = profile.ambient_tint
	image.light_mask = ENVIRONMENT_LIGHT_MASK
	var shader := ShaderMaterial.new()
	shader.shader = WAVE_SHADER
	var amplitude := layer.wave_amplitude * extent
	shader.set_shader_parameter("amplitude", amplitude if _ambient_motion_enabled else Vector2.ZERO)
	shader.set_shader_parameter("speed", layer.wave_speed)
	shader.set_shader_parameter("cycles", layer.wave_cycles)
	shader.set_shader_parameter("phase", layer.wave_phase)
	shader.set_shader_parameter("pin_top", layer.wave_pin_top)
	shader.set_shader_parameter("pin_side", float(layer.wave_pin_side))
	image.material = shader
	_wave_materials.append(shader)
	_wave_amplitudes.append(amplitude)
	slot.add_child(image)


func _add_occluder(parent: Node, occluder: BattleEnvironmentOccluderProfile, source_size: Vector2) -> void:
	var polygon := PackedVector2Array()
	for point in occluder.polygon:
		polygon.append(Vector2(point.x * source_size.x, point.y * source_size.y))
	if polygon.size() < 2:
		return
	var shape := OccluderPolygon2D.new()
	shape.polygon = polygon
	shape.closed = occluder.closed
	shape.cull_mode = occluder.cull_mode
	var light_occluder := LightOccluder2D.new()
	light_occluder.name = occluder.occluder_id if not occluder.occluder_id.is_empty() else "Occluder"
	light_occluder.occluder = shape
	light_occluder.occluder_light_mask = ENVIRONMENT_LIGHT_MASK
	parent.add_child(light_occluder)


func _make_canvas_texture(texture: Texture2D, normal_map: Texture2D = null) -> Texture2D:
	if texture == null or normal_map == null:
		return texture
	var canvas := CanvasTexture.new()
	canvas.diffuse_texture = texture
	canvas.normal_texture = normal_map
	return canvas


func _add_scene(parent: Control, scene: PackedScene) -> void:
	var instance := scene.instantiate()
	_ignore_input(instance)
	parent.add_child(instance)
	if instance is Control:
		(instance as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ignore_input(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(node as Control).focus_mode = Control.FOCUS_NONE
	for child in node.get_children():
		_ignore_input(child)


func _layout_layers() -> void:
	if profile == null:
		return
	var stage := stage_rect()
	var source_size := profile.background.get_size()
	_layout_image_rect = cover_rect(stage, source_size, profile.crop_alignment)
	for plane in _planes:
		var clip: Control = _planes[plane]
		var content: Control = _contents[plane]
		clip.position = stage.position
		clip.size = stage.size
		clip.visible = stage.has_area()
		content.size = source_size
	_apply_camera_motion()


func _apply_camera_motion() -> void:
	if profile == null:
		return
	if not _layout_image_rect.has_area():
		_plane_rects.clear()
		_image_rect = _layout_image_rect
		return
	var stage := stage_rect()
	var idle := Vector2.ZERO
	if _ambient_motion_enabled:
		idle = Vector2(sin(_motion_time), sin(_motion_time * 0.71)) * profile.parallax_idle_amplitude * stage.size
	for plane in _planes:
		var depth: float = profile.parallax_depths[int(plane)]
		var drawn_size := _layout_image_rect.size * (1.0 + profile.parallax_overscan) * (1.0 + (_camera_zoom - 1.0) * maxf(depth, 0.0))
		var origin := _layout_image_rect.position - (drawn_size - _layout_image_rect.size) * Vector2(0.5, profile.ground_line) + (idle + _camera_offset) * depth
		origin = origin.clamp(stage.end - drawn_size, stage.position)
		var rect := Rect2(origin, drawn_size)
		_plane_rects[plane] = rect
		var content: Control = _contents[plane]
		content.position = origin - stage.position
		content.scale = drawn_size / profile.background.get_size()
	_image_rect = image_rect(BattleEnvironmentLayer.LayerPlane.BACKGROUND)
	_position_reaction_nodes()
