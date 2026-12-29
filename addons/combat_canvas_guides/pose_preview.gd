@tool
extends Control

const SlotOverlay := preload("res://addons/combat_canvas_guides/slot_overlay.gd")

var _slots: Array[Dictionary] = [{}, {}]
var _viewports: Array[SubViewport] = [null, null]


func _ready() -> void:
	custom_minimum_size.y = 260.0
	resized.connect(queue_redraw)


func set_character(index: int, profile: CombatVisualProfile, entry: Dictionary, scene_override: PackedScene = null, geometry_override: Dictionary = {}) -> void:
	if index < 0 or index >= _slots.size():
		return
	_clear_viewport(index)
	_slots[index] = {}
	if profile == null or entry.is_empty():
		queue_redraw()
		return
	var pose: CombatVisualPose = entry.get("pose")
	if pose == null:
		queue_redraw()
		return
	var rig_scene := BattleRigCanvas.entry_scene(profile, entry)
	var idle_pose := (rig_scene != null and rig_scene == profile.idle_rig and profile.uses_idle_rig()) or pose == profile.resolve_pose(&"idle")
	var geometry := geometry_override if not geometry_override.is_empty() else BattleRigCanvas.pose_geometry(profile, pose, idle_pose, scene_override)
	if scene_override != null:
		rig_scene = scene_override
	if geometry.is_empty():
		queue_redraw()
		return
	var data := {"label": entry.get("label", ""), "texture": pose.texture,
		"geometry": geometry, "artwork": Rect2()}
	var frame: Rect2 = geometry["frame"]
	if rig_scene != null and pose.has_scene_layout() and not (idle_pose and profile.uses_idle_rig()):
		var viewport := CombatPoseScene.viewport_for(self, rig_scene, frame)
		if viewport != null:
			data.texture = viewport.get_texture()
			_viewports[index] = viewport
	elif rig_scene != null:
		var instance := rig_scene.instantiate() as Node2D
		if instance != null:
			var viewport := SubViewport.new()
			viewport.disable_3d = true
			viewport.transparent_bg = true
			viewport.world_2d = World2D.new()
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			viewport.size = Vector2i(frame.size)
			add_child(viewport)
			viewport.add_child(instance)
			BattleRigCanvas.configure_viewport(viewport, instance, frame)
			var player := BattleRigCanvas.rig_playback(instance, profile.rig_animation_libraries if idle_pose else {})
			var animation := &"idle" if pose == profile.idle else pose.rig_animation
			if player != null and player.has_animation(animation):
				player.play(animation)
			data.texture = viewport.get_texture()
			_viewports[index] = viewport
	if _viewports[index] == null:
		data.artwork = SlotOverlay.texture_artwork(data.texture)
	_slots[index] = data
	queue_redraw()


func _clear_viewport(index: int) -> void:
	if is_instance_valid(_viewports[index]):
		_viewports[index].queue_free()
	_viewports[index] = null


func _exit_tree() -> void:
	for index in range(_viewports.size()):
		_clear_viewport(index)


func _process(_delta: float) -> void:
	if is_visible_in_tree() and (is_instance_valid(_viewports[0]) or is_instance_valid(_viewports[1])):
		queue_redraw()


func _draw() -> void:
	var extent := BattleRigCanvas.slot_frame(Vector2.ZERO, 1.0)
	for data in _slots:
		if not data.is_empty():
			extent = extent.merge(BattleRigCanvas.frame_on_slot(data.geometry, Vector2.ZERO, 1.0))
	for index in range(_slots.size()):
		var slot := SlotOverlay.preview_frame(size, index, extent)
		var data: Dictionary = _slots[index]
		var artwork := Rect2()
		if not data.is_empty():
			artwork = _draw_figure(index, data, slot)
		SlotOverlay.draw_slot(self, Transform2D.IDENTITY, slot)
		SlotOverlay.draw_artwork(self, Transform2D.IDENTITY, artwork, slot)
		if not data.is_empty():
			var geometry: Dictionary = data.geometry
			var ground := slot.position + BattleFigureLayout.slot_marker_rect(slot.size.x).get_center()
			var frame := BattleRigCanvas.frame_on_slot(geometry, ground, slot.size.y)
			SlotOverlay.draw_canvas(self, Transform2D.IDENTITY, frame, artwork, geometry["frame"].size)
			var label_point := Vector2(slot.position.x, slot.end.y + 16.0)
			SlotOverlay.label(self, label_point, data.label, SlotOverlay.FRAME)
			if artwork.has_area():
				SlotOverlay.label(self, label_point + Vector2(0, 16), SlotOverlay.artwork_label(artwork, slot), SlotOverlay.artwork_color(artwork, slot))


func _draw_figure(index: int, data: Dictionary, slot: Rect2) -> Rect2:
	var texture: Texture2D = data.texture
	if texture == null:
		return Rect2()
	var geometry: Dictionary = data.geometry
	var source: Rect2 = geometry["frame"]
	var artwork: Rect2 = data.artwork
	if is_instance_valid(_viewports[index]) and _viewports[index].get_child_count() > 0:
		artwork = BattleRigCanvas.artwork_bounds(_viewports[index].get_child(0) as Node2D)
	var ground := slot.position + BattleFigureLayout.slot_marker_rect(slot.size.x).get_center()
	var display := BattleRigCanvas.frame_on_slot(geometry, ground, slot.size.y)
	draw_texture_rect(texture, display, false, Color.WHITE if index == 0 else Color(0.53, 0.82, 1.0, 0.66))
	return SlotOverlay.map_artwork(artwork, source, display)
