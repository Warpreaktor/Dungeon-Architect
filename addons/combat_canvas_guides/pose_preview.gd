@tool
extends Control

const RULER := Color(0.94, 0.75, 0.35, 0.78)
const FRAME := Color(0.62, 0.75, 0.86, 0.75)
const FLOOR := Color(0.34, 0.86, 0.57, 0.9)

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
		"canvas": Vector2.ZERO, "bounds": Rect2(), "anchor": pose.ground_anchor, "idle_rig": false}
	var rig_scene: PackedScene = pose.rig_scene
	var animation: StringName = pose.rig_animation
	var idle: bool = entry.get("state", &"") == &"idle" and profile.idle_rig_enabled and profile.idle_rig != null
	if idle:
		data.idle_rig = true
		rig_scene = profile.idle_rig
		animation = &"idle"
		data.canvas = profile.idle_rig_canvas_size
		data.anchor = profile.activity_center_anchor()
	else:
		data.canvas = pose.rig_canvas_size
		if rig_scene == null and not animation.is_empty() and profile.idle_rig_enabled and profile.idle_rig != null:
			rig_scene = profile.idle_rig
			data.canvas = profile.idle_rig_canvas_size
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
			var bounds := BattleRigCanvas.animated_render_bounds(instance, data.canvas, player, animation)
			data.bounds = bounds
			viewport.size = Vector2i(bounds.size)
			instance.position = -bounds.position
			data.texture = viewport.get_texture()
			_viewports[index] = viewport
	_slots[index] = data
	queue_redraw()


func _clear_viewport(index: int) -> void:
	if is_instance_valid(_viewports[index]):
		_viewports[index].queue_free()
	_viewports[index] = null


func _exit_tree() -> void:
	for index in range(_viewports.size()):
		_clear_viewport(index)


func _draw() -> void:
	var ground_y := size.y * 0.81
	var slot_side := maxf(1.0, minf(size.y * 0.46, ground_y / (BattleFigureLayout.GROUND_POINT.y * 1.65)))
	var axis_start := size.x * 0.08
	var axis_end := size.x * 0.98
	for step in range(7):
		var level := float(step) / 4.0
		var y := ground_y - slot_side * BattleFigureLayout.GROUND_POINT.y * level
		if y < 0.0:
			continue
		var color := FLOOR if step == 0 else RULER
		draw_line(Vector2(axis_start, y), Vector2(axis_end, y), Color(color, 0.6 if step != 4 else 0.95), 1.0, true)
		_draw_label(Vector2(5, y - 5), "%d%%" % (step * 25), color)
	var centers := [size.x * 0.33, size.x * 0.73]
	for index in range(_slots.size()):
		var data: Dictionary = _slots[index]
		if data.is_empty():
			continue
		var pose: CombatVisualPose = data.pose
		var profile: CombatVisualProfile = data.profile
		var texture: Texture2D = data.texture
		if texture == null:
			continue
		var bounds: Rect2 = data.bounds
		var actual: Vector2 = BattleRigCanvas.preview_size(profile, pose, slot_side, bounds, data.idle_rig)
		if actual.x <= 0.0 or actual.y <= 0.0:
			continue
		var anchor: Vector2 = data.anchor
		if bounds.has_area():
			anchor = (anchor * data.canvas - bounds.position) / bounds.size
		var origin := Vector2(centers[index], ground_y) - anchor * actual
		var source_frame := Rect2(origin, actual)
		var slot := BattleRigCanvas.slot_frame(Vector2(centers[index], ground_y), slot_side)
		draw_texture_rect(texture, source_frame, false, Color.WHITE if index == 0 else Color(0.53, 0.82, 1.0, 0.66))
		draw_rect(source_frame, Color(FRAME, 0.45), false, 1.0)
		draw_rect(slot, FRAME, false, 1.5)
		draw_circle(Vector2(centers[index], ground_y), 3.0, FLOOR)
		_draw_label(Vector2(centers[index] - size.x * 0.13, size.y - 7), "%s · %.0f%% слота" % [data.label, actual.y / slot_side * 100.0], FRAME)


func _draw_label(point: Vector2, value: String, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
