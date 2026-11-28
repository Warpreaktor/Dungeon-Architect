class_name BattleEnvironment
extends Control

enum DrawOrder { BACKGROUND = 0, FLOOR = 1, FIGURES = 2, FOREGROUND = 8, HUD = 9 }

const ENVIRONMENT_LIGHT_MASK := 2

var profile: BattleEnvironmentProfile
var _stage_rect := Rect2()
var _image_rect := Rect2()
var _stage_is_set := false
var _planes: Dictionary = {}
var _contents: Dictionary = {}
var _layer_slots: Dictionary[String, Control] = {}
var _fog_layers: Array[BattleEnvironmentFog] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout_layers)
	if profile == null:
		set_profile(BattleEnvironmentCatalog.get_profile())
	else:
		_layout_layers()


func set_profile(value: BattleEnvironmentProfile) -> void:
	var next := value if value != null and value.is_valid() else BattleEnvironmentCatalog.DEFAULT_PROFILE
	if profile == next and not _planes.is_empty():
		return
	for plane in _planes.values():
		remove_child(plane)
		plane.queue_free()
	_planes.clear()
	_contents.clear()
	_layer_slots.clear()
	_fog_layers.clear()
	profile = next
	_create_plane(BattleEnvironmentLayer.LayerPlane.BACKGROUND, "Background", DrawOrder.BACKGROUND)
	_create_plane(BattleEnvironmentLayer.LayerPlane.FLOOR, "FloorEffects", DrawOrder.FLOOR)
	_create_plane(BattleEnvironmentLayer.LayerPlane.FOREGROUND, "Foreground", DrawOrder.FOREGROUND)
	var background: Control = _contents[BattleEnvironmentLayer.LayerPlane.BACKGROUND]
	_add_texture(background, profile.background, Rect2(Vector2.ZERO, profile.background.get_size()), profile.background_tint, profile.background_normal)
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
	_add_atmosphere()
	_layout_layers()


func set_stage_rect(value: Rect2) -> void:
	if _stage_is_set and _stage_rect.is_equal_approx(value):
		return
	_stage_rect = value
	_stage_is_set = true
	_layout_layers()


func stage_rect() -> Rect2:
	return (_stage_rect if _stage_is_set else Rect2(Vector2.ZERO, size)).intersection(Rect2(Vector2.ZERO, size))


func image_rect() -> Rect2:
	return _image_rect


func normalized_to_local(point: Vector2) -> Vector2:
	return _image_rect.position + point * _image_rect.size


func local_to_normalized(point: Vector2) -> Vector2:
	if _image_rect.size.x <= 0.0 or _image_rect.size.y <= 0.0:
		return Vector2.ZERO
	return (point - _image_rect.position) / _image_rect.size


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
	var point := local_to_normalized(get_global_transform().affine_inverse() * global_point)
	for fog in _fog_layers:
		fog.disperse(point, intensity)


func reset_fog_dispersion() -> void:
	for fog in _fog_layers:
		fog.reset_dispersion()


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


func _create_plane(plane: BattleEnvironmentLayer.LayerPlane, label: String, order: int) -> void:
	var clip := Control.new()
	clip.name = label
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.clip_contents = true
	clip.z_index = order
	add_child(clip)
	var content := Control.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(content)
	_planes[plane] = clip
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
		_add_texture(slot, layer.texture, Rect2(Vector2.ZERO, bounds.size), Color.WHITE, layer.normal_map)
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
	_image_rect = cover_rect(stage, source_size, profile.crop_alignment)
	for plane in _planes:
		var clip: Control = _planes[plane]
		var content: Control = _contents[plane]
		clip.position = stage.position
		clip.size = stage.size
		clip.visible = stage.has_area()
		content.position = _image_rect.position - stage.position
		content.size = source_size
		content.scale = _image_rect.size / source_size
	queue_redraw()


func _draw() -> void:
	if profile != null:
		draw_rect(Rect2(Vector2.ZERO, size), profile.backdrop_color)
