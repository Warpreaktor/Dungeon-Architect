@tool
extends Control

const SlotOverlay := preload("res://addons/combat_canvas_guides/slot_overlay.gd")

var _slots: Array[Dictionary] = [{}, {}]
var _viewports: Array[SubViewport] = [null, null]


func _ready() -> void:
	custom_minimum_size.y = 260.0
	resized.connect(queue_redraw)


func set_character(index: int, profile: CombatVisualProfile, entry: Dictionary) -> void:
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
	var data := {"profile": profile, "pose": pose, "label": entry.get("label", ""), "texture": pose.texture,
		"canvas": Vector2.ZERO, "bounds": Rect2(), "idle_rig": false, "artwork": Rect2()}
	var rig_scene := BattleRigCanvas.entry_scene(profile, entry)
	if pose.has_scene_layout():
		var scene_bounds: Rect2 = pose.scene_geometry()["bounds"]
		var scene_viewport := CombatPoseScene.viewport_for(self, rig_scene, scene_bounds)
		if scene_viewport != null:
			data.bounds = scene_bounds
			data.texture = scene_viewport.get_texture()
			_viewports[index] = scene_viewport
		_slots[index] = data
		queue_redraw()
		return
	var animation: StringName = pose.rig_animation
	var idle: bool = pose == profile.idle and rig_scene == profile.idle_rig and rig_scene != null
	if idle:
		data.idle_rig = true
		animation = &"idle"
	if rig_scene != null and rig_scene == profile.idle_rig:
		data.canvas = profile.idle_rig_canvas_size
	else:
		data.canvas = pose.rig_canvas_size
	if rig_scene != null and data.canvas.x > 0.0 and data.canvas.y > 0.0:
		var instance := rig_scene.instantiate() as Node2D
		if instance != null:
			var viewport := SubViewport.new()
			viewport.disable_3d = true
			viewport.transparent_bg = true
			viewport.world_2d = World2D.new()
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			add_child(viewport)
			viewport.add_child(instance)
			var player := instance.get_node_or_null("AnimationPlayer") as AnimationPlayer
			var controller := instance as CombatRigController
			if controller != null:
				player = controller.player_for(animation)
			if player != null and player.has_animation(animation):
				player.play(animation)
			var bounds := profile.idle_render_frame() if rig_scene == profile.idle_rig else Rect2(Vector2.ZERO, data.canvas)
			data.bounds = bounds
			viewport.size = Vector2i(bounds.size)
			instance.position = -bounds.position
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
	for index in range(_slots.size()):
		var slot := SlotOverlay.preview_frame(size, index)
		var data: Dictionary = _slots[index]
		var artwork := Rect2()
		if not data.is_empty():
			artwork = _draw_figure(index, data, slot)
		SlotOverlay.draw_slot(self, Transform2D.IDENTITY, slot)
		SlotOverlay.draw_artwork(self, Transform2D.IDENTITY, artwork, slot)
		var canvas_display: Rect2 = data.get("canvas_display", Rect2())
		if canvas_display.has_area():
			SlotOverlay.draw_canvas(self, Transform2D.IDENTITY, canvas_display, artwork, (data.bounds as Rect2).size)
		if not data.is_empty():
			var label_point := Vector2(slot.position.x, slot.end.y + 16.0)
			SlotOverlay.label(self, label_point, data.label, SlotOverlay.FRAME)
			if artwork.has_area():
				SlotOverlay.label(self, label_point + Vector2(0, 16), SlotOverlay.artwork_label(artwork, slot), SlotOverlay.artwork_color(artwork, slot))


func _draw_figure(index: int, data: Dictionary, slot: Rect2) -> Rect2:
	var pose: CombatVisualPose = data.pose
	var profile: CombatVisualProfile = data.profile
	var texture: Texture2D = data.texture
	if texture == null:
		return Rect2()
	var bounds: Rect2 = data.bounds
	var idle_pose: bool = data.idle_rig or pose == profile.idle
	var actual := BattleRigCanvas.preview_size(profile, pose, slot.size.y, bounds, idle_pose)
	if actual.x <= 0.0 or actual.y <= 0.0:
		return Rect2()
	var anchor := profile.activity_center_anchor() if idle_pose and not pose.has_scene_layout() else pose.ground_anchor
	var source := Rect2(Vector2.ZERO, texture.get_size())
	var artwork: Rect2 = data.artwork
	if bounds.has_area():
		if not pose.has_scene_layout():
			anchor = (anchor * data.canvas - bounds.position) / bounds.size
		source = bounds
		if is_instance_valid(_viewports[index]) and _viewports[index].get_child_count() > 0:
			artwork = BattleRigCanvas.artwork_bounds(_viewports[index].get_child(0) as Node2D)
	var ground := slot.position + slot.size * BattleFigureLayout.GROUND_POINT
	var display := Rect2(ground - anchor * actual, actual)
	draw_texture_rect(texture, display, false, Color.WHITE if index == 0 else Color(0.53, 0.82, 1.0, 0.66))
	var mapped := SlotOverlay.map_artwork(artwork, source, display)
	if bounds.has_area() and not pose.has_scene_layout():
		data.canvas_display = display
	return mapped
