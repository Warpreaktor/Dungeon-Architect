class_name BattleFigureLayout
extends RefCounted

const ACTIVE_TURN_INDICATOR := preload("res://scenes/ui/battle/components/active_turn_indicator.tscn")
const GROUND_POINT := Vector2(0.5, 0.88)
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


static func _idle_body_height(profile: CombatVisualProfile, render_size: Vector2) -> float:
	var geometry := BattleRigCanvas.idle_geometry(profile)
	if geometry.is_empty():
		return 0.0
	return float(geometry["body_height"]) * render_size.y / float(geometry["frame"].size.y)


static func set_idle_rig(portrait: TextureRect, profile: CombatVisualProfile) -> bool:
	var previous := portrait.get_node_or_null("CombatIdleViewport") as SubViewport
	var geometry := BattleRigCanvas.idle_geometry(profile)
	var pose := profile.resolve_pose(&"idle") if not geometry.is_empty() else null
	var scene: PackedScene = null
	if pose != null:
		if profile.uses_idle_rig():
			scene = profile.idle_rig
		elif pose.has_scene_layout():
			scene = pose.rig_scene
	var frame: Rect2 = geometry.get("frame", Rect2())
	if scene != null and previous != null and previous.get_meta(&"rig_scene", null) == scene and previous.get_meta(&"render_frame", Rect2()) == frame:
		portrait.texture = previous.get_texture()
		var playback := rig_playback(portrait)
		if playback != null:
			playback.speed_scale = profile.idle_rig_speed
		return true
	if previous != null:
		portrait.remove_child(previous)
		previous.queue_free()
	if geometry.is_empty():
		return false
	if scene == null:
		portrait.texture = pose.texture
		return portrait.texture != null
	var viewport: SubViewport
	if profile.uses_idle_rig():
		var instance := scene.instantiate()
		if not instance is Node2D:
			instance.free()
			return false
		viewport = SubViewport.new()
		viewport.disable_3d = true
		viewport.transparent_bg = true
		viewport.world_2d = World2D.new()
		viewport.gui_disable_input = true
		viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		portrait.add_child(viewport)
		viewport.add_child(instance)
		BattleRigCanvas.configure_viewport(viewport, instance as Node2D, frame)
		var playback := BattleRigCanvas.rig_playback(instance, profile.rig_animation_libraries)
		if playback != null:
			playback.speed_scale = profile.idle_rig_speed
	else:
		viewport = CombatPoseScene.viewport_for(portrait, scene, frame)
		if viewport == null:
			return false
	viewport.name = "CombatIdleViewport"
	viewport.set_meta(&"rig_scene", scene)
	viewport.set_meta(&"render_frame", frame)
	portrait.texture = viewport.get_texture()
	return true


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
	return portrait.get_meta(&"combat_profile") as CombatVisualProfile if portrait.has_meta(&"combat_profile") else null


static func is_combat_figure(portrait: TextureRect) -> bool:
	return portrait.has_meta(&"combat_figure")


static func portrait_size(portrait: TextureRect, side: float) -> Vector2:
	if is_combat_figure(portrait):
		var geometry := BattleRigCanvas.idle_geometry(combat_profile(portrait))
		if not geometry.is_empty():
			return BattleRigCanvas.frame_on_slot(geometry, Vector2.ZERO, side, portrait.flip_h).size
	return Vector2.ONE * side


static func lane_offset(index: int, count: int, span: float) -> float:
	return span if count <= 1 else span * float(index) / float(count - 1)


static func visual_rect(portrait: TextureRect, layout_size: Vector2 = Vector2.ZERO) -> Rect2:
	if layout_size == Vector2.ZERO:
		layout_size = portrait.size
	if not is_combat_figure(portrait) or portrait.texture == null:
		return Rect2(Vector2.ZERO, layout_size)
	var canvas_size := portrait.texture.get_size()
	if canvas_size.x <= 0.0 or canvas_size.y <= 0.0:
		return Rect2(Vector2.ZERO, layout_size)
	var render_size := canvas_size * minf(layout_size.x / canvas_size.x, layout_size.y / canvas_size.y)
	return Rect2((layout_size - render_size) * 0.5, render_size)


static func _render_anchor(profile: CombatVisualProfile) -> Vector2:
	var geometry := BattleRigCanvas.idle_geometry(profile)
	return BattleRigCanvas.normalized_anchor(geometry) if not geometry.is_empty() else GROUND_POINT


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
		panel.z_index = 0
		if indicator == null:
			indicator = ACTIVE_TURN_INDICATOR.instantiate() as ActiveTurnIndicator
			panel.add_child(indicator)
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
		var geometry := BattleRigCanvas.idle_geometry(profile)
		if not geometry.is_empty():
			canvas = geometry["frame"].size
			center = CombatVisualPose.point_offset(BattleRigCanvas.normalized_anchor(geometry), canvas, portrait.flip_h)
			body_height = float(geometry["body_height"])
			stance_width_fraction = profile.stance_width_fraction
	indicator.fit_to_canvas(center, canvas, body_height, stance_width_fraction)
