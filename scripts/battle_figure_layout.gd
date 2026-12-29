@tool
class_name BattleFigureLayout
extends RefCounted

const ACTIVE_TURN_INDICATOR := preload("res://scenes/ui/battle/components/active_turn_indicator.tscn")
const FIGURE_HEIGHT_FRACTION: float = 0.78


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
	return BattleRigCanvas.normalized_anchor(geometry) if not geometry.is_empty() else slot_ground_point()


static func ground_point(portrait: TextureRect, layout_size: Vector2 = Vector2.ZERO) -> Vector2:
	if layout_size == Vector2.ZERO:
		layout_size = portrait.size
	if not is_combat_figure(portrait):
		return layout_size * slot_ground_point(minf(layout_size.x, layout_size.y))
	var rect := visual_rect(portrait, layout_size)
	var profile := combat_profile(portrait)
	if profile == null:
		return layout_size * slot_ground_point(minf(layout_size.x, layout_size.y))
	return rect.position + CombatVisualPose.point_offset(_render_anchor(profile), rect.size, portrait.flip_h)


static func reference_height(portrait: TextureRect, profile: CombatVisualProfile) -> float:
	return _idle_body_height(profile, visual_rect(portrait).size) / profile.idle_reference_scale()


static func slot_marker_rect(side: float) -> Rect2:
	var state := ACTIVE_TURN_INDICATOR.get_state()
	var top_left := Vector2.ZERO
	var bottom_right := Vector2.ZERO
	var top_left_offset := Vector2.ZERO
	var bottom_right_offset := Vector2.ZERO
	for index in state.get_node_property_count(0):
		var value: Variant = state.get_node_property_value(0, index)
		match state.get_node_property_name(0, index):
			&"anchor_left": top_left.x = float(value)
			&"anchor_top": top_left.y = float(value)
			&"anchor_right": bottom_right.x = float(value)
			&"anchor_bottom": bottom_right.y = float(value)
			&"offset_left": top_left_offset.x = float(value)
			&"offset_top": top_left_offset.y = float(value)
			&"offset_right": bottom_right_offset.x = float(value)
			&"offset_bottom": bottom_right_offset.y = float(value)
	var start := top_left * side + top_left_offset
	return Rect2(start, bottom_right * side + bottom_right_offset - start)


static func slot_ground_point(side: float = 1.0) -> Vector2:
	return slot_marker_rect(maxf(side, 1.0)).get_center() / maxf(side, 1.0)
