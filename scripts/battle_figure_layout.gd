class_name BattleFigureLayout
extends RefCounted

const GROUND_POINT := Vector2(0.5, 0.88)
const ACTIVE_TURN_INDICATOR := preload("res://scenes/ui/battle/components/active_turn_indicator.tscn")
const FIGURE_HEIGHT_FRACTION: float = 0.78
const SINGLE_SLOT_WIDTH_FRACTION: float = 0.78
const FIELD_HEIGHT_FRACTION: float = 0.90
const CARD_INSET: float = 12.0
const DEPTH_FRACTION: float = 0.22
const HUD_RESERVE: float = 112.0
const FORMATION_WIDTH_FRACTION: float = 0.92
const FORMATION_EDGE_CLEARANCE: float = 0.60
const FORMATION_INNER_CLEARANCE: float = 0.22
const FORMATION_HEADROOM_FRACTION: float = 0.04


static func idle_texture(profile: CombatVisualProfile) -> AtlasTexture:
	if profile == null:
		return null
	var pose: CombatVisualPose = profile.resolve_pose(&"idle")
	if pose == null:
		return null
	var source_size: Vector2 = pose.texture.get_size() if pose.texture != null else Vector2.ZERO
	if profile.uses_idle_rig():
		source_size = profile.idle_rig_canvas_size
	elif pose.has_scene_layout():
		source_size = (pose.scene_geometry()["bounds"] as Rect2).size.ceil()
	if source_size.x <= 0.0 or source_size.y <= 0.0:
		return null
	var anchor: Vector2 = profile.activity_center_anchor() * source_size
	var logical_height: float = _idle_body_height(profile, source_size) / (FIGURE_HEIGHT_FRACTION * profile.idle_reference_scale() * profile.display_scale)
	logical_height = maxf(logical_height, anchor.y / GROUND_POINT.y)
	logical_height = maxf(logical_height, (source_size.y - anchor.y) / (1.0 - GROUND_POINT.y))
	var logical_width: float = maxf(logical_height, maxf(anchor.x / GROUND_POINT.x, (source_size.x - anchor.x) / (1.0 - GROUND_POINT.x)))
	if not profile.fit_idle_height:
		logical_height = logical_width
	var logical_size := Vector2(ceilf(logical_width), ceilf(logical_height))
	var texture := AtlasTexture.new()
	texture.atlas = pose.texture
	texture.region = Rect2(Vector2.ZERO, source_size)
	texture.margin = Rect2(logical_size * GROUND_POINT - anchor, logical_size - source_size)
	if profile.uses_idle_rig():
		var frame := profile.idle_render_frame()
		var render_anchor := anchor - frame.position
		var expanded := logical_size.max(render_anchor / GROUND_POINT).max((frame.size - render_anchor) / (Vector2.ONE - GROUND_POINT)).ceil()
		texture.region = Rect2(Vector2.ZERO, frame.size)
		texture.margin = Rect2(expanded * GROUND_POINT - anchor + frame.position, expanded - frame.size)
	texture.filter_clip = true
	return texture


static func _idle_body_height(profile: CombatVisualProfile, source_size: Vector2) -> float:
	var pose := profile.resolve_pose(&"idle")
	if not profile.uses_idle_rig() and pose != null and pose.has_scene_layout():
		var bounds: Rect2 = pose.scene_geometry()["bounds"]
		return source_size.y * CombatPoseScene.REFERENCE_HEIGHT / bounds.size.y
	if profile.uses_idle_rig():
		return source_size.y * profile.idle_rig_canvas_size.y / profile.idle_render_frame().size.y * profile.idle_body_height_fraction
	return source_size.y * profile.idle_body_height_fraction


static func set_idle_rig(portrait: TextureRect, profile: CombatVisualProfile, texture: AtlasTexture) -> void:
	var previous := portrait.get_node_or_null("CombatIdleViewport") as SubViewport
	var enabled := texture != null and profile != null and profile.uses_idle_rig()
	var static_pose: CombatVisualPose = profile.resolve_pose(&"idle") if profile != null and texture != null and not enabled else null
	if static_pose != null and static_pose.has_scene_layout() and previous != null and previous.get_meta(&"rig_scene", null) == static_pose.rig_scene:
		texture.atlas = previous.get_texture()
		return
	if enabled:
		var rig_scale: Vector2 = texture.region.size / profile.idle_render_frame().size
		var viewport_size := Vector2i(texture.region.size)
		if previous != null and previous.get_meta(&"rig_scene", null) == profile.idle_rig and previous.size == viewport_size and previous.get_meta(&"rig_scale", Vector2.ZERO) == rig_scale:
			texture.atlas = previous.get_texture()
			var player := rig_playback(portrait)
			if player != null:
				player.speed_scale = profile.idle_rig_speed
			return
	if previous != null:
		portrait.remove_child(previous)
		previous.queue_free()
	if not enabled:
		if static_pose != null and static_pose.has_scene_layout():
			var static_bounds: Rect2 = static_pose.scene_geometry()["bounds"]
			var static_viewport := CombatPoseScene.viewport_for(portrait, static_pose.rig_scene, static_bounds)
			if static_viewport != null:
				static_viewport.name = "CombatIdleViewport"
				static_viewport.set_meta(&"rig_scene", static_pose.rig_scene)
				texture.atlas = static_viewport.get_texture()
		return
	var instance := profile.idle_rig.instantiate()
	if not instance is Node2D:
		instance.free()
		return
	var rig := instance as Node2D
	var animation_player := rig.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation_player != null:
		for library_name in profile.rig_animation_libraries:
			var library: AnimationLibrary = profile.rig_animation_libraries[library_name]
			if library != null and not animation_player.has_animation_library(library_name):
				animation_player.add_animation_library(library_name, library)
	var viewport := SubViewport.new()
	viewport.name = "CombatIdleViewport"
	var rig_scale: Vector2 = texture.region.size / profile.idle_render_frame().size
	viewport.size = Vector2i(texture.region.size)
	viewport.set_meta(&"rig_scene", profile.idle_rig)
	viewport.set_meta(&"rig_scale", rig_scale)
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	portrait.add_child(viewport)
	viewport.add_child(rig)
	rig.scale = rig_scale
	rig.position = -profile.idle_render_frame().position * rig_scale
	var player := rig_playback(portrait)
	if player != null:
		player.speed_scale = profile.idle_rig_speed
	texture.atlas = viewport.get_texture()


static func rig_playback(portrait: TextureRect) -> Node:
	return rig_playback_for_viewport(portrait.get_node_or_null("CombatIdleViewport") as SubViewport)


static func rig_playback_for_viewport(viewport: SubViewport) -> Node:
	if not is_instance_valid(viewport) or viewport.get_child_count() == 0:
		return null
	var rig := viewport.get_child(0)
	if rig is CombatRigController:
		return rig
	return rig.get_node_or_null("AnimationPlayer") as AnimationPlayer


static func idle_rig_player(portrait: TextureRect) -> AnimationPlayer:
	var playback := rig_playback(portrait)
	if playback is CombatRigController:
		return playback.player_for(&"idle")
	return playback as AnimationPlayer


static func set_idle_rig_playing(portrait: TextureRect, playing: bool) -> void:
	var player := rig_playback(portrait)
	if player == null or not player.has_animation(&"idle"):
		return
	if playing:
		if not player.is_playing() or player.assigned_animation != &"idle":
			player.play(&"idle")
			player.advance(0.0)
	else:
		player.pause()


static func hud_reserve(field_height: float) -> float:
	return clampf(field_height * 0.23, 80.0, HUD_RESERVE)


static func slot_side(half_width: float, field_height: float) -> float:
	return maxf(1.0, floorf(minf(half_width * SINGLE_SLOT_WIDTH_FRACTION - CARD_INSET, field_height * FIELD_HEIGHT_FRACTION)))


static func combat_profile(portrait: TextureRect) -> CombatVisualProfile:
	if Engine.is_editor_hint() and portrait is BattleFigureImage:
		return portrait.preview_visual_profile
	return portrait.get_meta(&"combat_profile") as CombatVisualProfile if portrait.has_meta(&"combat_profile") else null


static func is_combat_figure(portrait: TextureRect) -> bool:
	if Engine.is_editor_hint() and portrait is BattleFigureImage:
		return portrait.preview_visual_profile != null
	return portrait.has_meta(&"combat_figure")


static func portrait_size(portrait: TextureRect, side: float) -> Vector2:
	if is_combat_figure(portrait) and portrait.texture != null:
		var canvas_size := portrait.texture.get_size()
		if canvas_size.y > 0.0:
			var atlas := portrait.texture as AtlasTexture
			var profile := combat_profile(portrait)
			if atlas != null and profile != null:
				var body_height := _idle_body_height(profile, atlas.region.size)
				if body_height > 0.0:
					return canvas_size * (side * FIGURE_HEIGHT_FRACTION * profile.display_scale / body_height)
			return Vector2(side * canvas_size.x / canvas_size.y, side)
	return Vector2.ONE * side


static func lane_offset(index: int, count: int, span: float) -> float:
	return span if count <= 1 else span * float(index) / float(count - 1)


static func visual_rect(portrait: TextureRect, layout_size: Vector2 = Vector2.ZERO) -> Rect2:
	if layout_size == Vector2.ZERO:
		layout_size = portrait.size
	var texture: AtlasTexture = portrait.texture as AtlasTexture
	if texture == null or not is_combat_figure(portrait):
		return Rect2(Vector2.ZERO, layout_size)
	var canvas_size: Vector2 = texture.get_size()
	var factor: float = minf(layout_size.x / canvas_size.x, layout_size.y / canvas_size.y)
	var origin: Vector2 = (layout_size - canvas_size * factor) * 0.5
	var offset: Vector2 = texture.margin.position
	if portrait.flip_h:
		offset.x = canvas_size.x - offset.x - texture.region.size.x
	return Rect2(origin + offset * factor, texture.region.size * factor)


static func _render_anchor(profile: CombatVisualProfile) -> Vector2:
	if not profile.uses_idle_rig():
		return profile.activity_center_anchor()
	var frame := profile.idle_render_frame()
	return (profile.activity_center_anchor() * profile.idle_rig_canvas_size - frame.position) / frame.size


static func ground_point(portrait: TextureRect, layout_size: Vector2 = Vector2.ZERO) -> Vector2:
	if layout_size == Vector2.ZERO:
		layout_size = portrait.size
	if not is_combat_figure(portrait):
		return layout_size * GROUND_POINT
	var rect := visual_rect(portrait, layout_size)
	var profile := combat_profile(portrait)
	if profile == null:
		return layout_size * GROUND_POINT
	return rect.position + CombatVisualPose.point_offset(_render_anchor(profile), rect.size, portrait.flip_h)


static func reference_height(portrait: TextureRect, profile: CombatVisualProfile) -> float:
	return _idle_body_height(profile, visual_rect(portrait).size) / profile.idle_reference_scale()


static func marker_rect_for_body_height(body_height: float, stance_width_fraction: float, indicator: ActiveTurnIndicator = null) -> Rect2:
	if indicator != null:
		return indicator.marker_rect(body_height, stance_width_fraction)
	var template := ACTIVE_TURN_INDICATOR.instantiate() as ActiveTurnIndicator
	var rect := template.marker_rect(body_height, stance_width_fraction)
	template.free()
	return rect


static func marker_rect(portrait: TextureRect, profile: CombatVisualProfile, indicator: ActiveTurnIndicator = null) -> Rect2:
	return marker_rect_for_body_height(_idle_body_height(profile, visual_rect(portrait).size), profile.stance_width_fraction, indicator)


static func configure_marker(panel: Panel, figure: bool, active_turn: bool, profile: CombatVisualProfile = null) -> void:
	if not panel.has_meta(&"portrait_style"):
		panel.set_meta(&"portrait_style", panel.get_theme_stylebox("panel"))
	var indicator := panel.get_node_or_null("ActiveTurnIndicator") as ActiveTurnIndicator
	if indicator != null:
		indicator.hide()
	panel.show_behind_parent = false
	panel.z_index = 1
	if not figure:
		panel.add_theme_stylebox_override("panel", panel.get_meta(&"portrait_style") as StyleBox)
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	if active_turn:
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if indicator == null:
			indicator = ACTIVE_TURN_INDICATOR.instantiate() as ActiveTurnIndicator
			panel.add_child(indicator)
		panel.show_behind_parent = true
		panel.z_index = 0
		fit_active_marker(panel, indicator, profile)
		indicator.show()
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#f5c568")
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_left = 0.36 if active_turn else 0.28
	panel.anchor_right = 0.64 if active_turn else 0.72
	panel.anchor_top = 0.967 if active_turn else 0.981
	panel.anchor_bottom = 0.979 if active_turn else 0.993
	panel.offset_left = 0.0
	panel.offset_right = 0.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0


static func fit_active_marker(panel: Panel, indicator: ActiveTurnIndicator, profile: CombatVisualProfile) -> void:
	var portrait := panel.get_parent() as TextureRect
	var canvas := Vector2.ONE
	var center := GROUND_POINT
	var body_height := 1.0
	var stance_width_fraction := 0.5
	if profile != null and portrait != null:
		var atlas := portrait.texture as AtlasTexture
		if atlas != null:
			canvas = atlas.get_size()
			center = atlas.margin.position + _render_anchor(profile) * atlas.region.size
			if portrait.flip_h:
				center.x = canvas.x - center.x
			body_height = _idle_body_height(profile, atlas.region.size)
			stance_width_fraction = profile.stance_width_fraction
	indicator.fit_to_canvas(center, canvas, body_height, stance_width_fraction)
