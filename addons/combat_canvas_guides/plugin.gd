@tool
extends EditorPlugin

const CHARACTER_DIR := "res://scenes/characters/"
const PROFILE_DIR := "res://combat_visuals/"
const CANVAS_COLOR := Color(0.9, 0.9, 0.9, 0.85)
const EXTENT_COLOR := Color(0.32, 0.65, 1.0, 0.9)
const FLOOR_COLOR := Color(0.3, 0.95, 0.48, 0.95)
const HEIGHT_COLOR := Color(1.0, 0.76, 0.28, 0.95)

var _toggle: CheckButton
var _profile: Resource
var _scene_path := ""
var _enabled := true


func _enter_tree() -> void:
	_toggle = CheckButton.new()
	_toggle.text = "Боевой холст"
	_toggle.tooltip_text = "Границы рендера, пол, точка опоры и шкала высоты"
	_toggle.button_pressed = _enabled
	_toggle.hide()
	_toggle.toggled.connect(_on_toggle)
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _toggle)
	scene_changed.connect(_on_scene_changed)
	get_editor_interface().get_resource_filesystem().resources_reload.connect(_on_resources_reload)
	set_force_draw_over_forwarding_enabled()
	_on_scene_changed(get_editor_interface().get_edited_scene_root())


func _exit_tree() -> void:
	scene_changed.disconnect(_on_scene_changed)
	get_editor_interface().get_resource_filesystem().resources_reload.disconnect(_on_resources_reload)
	_set_profile(null)
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _toggle)
	_toggle.queue_free()
	update_overlays()


func _on_toggle(value: bool) -> void:
	_enabled = value
	update_overlays()


func _on_scene_changed(root: Node) -> void:
	_scene_path = root.scene_file_path if root != null else ""
	_refresh_profile()


func _on_resources_reload(_paths: PackedStringArray) -> void:
	_refresh_profile()


func _refresh_profile() -> void:
	var profile: Resource
	if _scene_path.begins_with(CHARACTER_DIR) and not _scene_path.get_file().ends_with("_map_rig.tscn"):
		var relative := _scene_path.trim_prefix(CHARACTER_DIR)
		var character := relative.get_slice("/", 0)
		var path := PROFILE_DIR.path_join(character + ".tres")
		if ResourceLoader.exists(path):
			var candidate := ResourceLoader.load(path)
			if candidate != null and candidate.get("idle_rig_canvas_size") is Vector2:
				if candidate.get("idle_rig_enabled") and candidate.get("idle_rig") != null:
					profile = candidate
	_set_profile(profile)
	_toggle.visible = _profile != null
	update_overlays()


func _set_profile(profile: Resource) -> void:
	if _profile != null and _profile.changed.is_connected(update_overlays):
		_profile.changed.disconnect(update_overlays)
	_profile = profile
	if _profile != null:
		_profile.changed.connect(update_overlays)


func _forward_canvas_force_draw_over_viewport(overlay: Control) -> void:
	if not _enabled or _profile == null:
		return
	var canvas: Vector2 = _profile.get("idle_rig_canvas_size")
	if canvas.x <= 0.0 or canvas.y <= 0.0:
		return
	var idle: Resource = _profile.get("idle")
	var anchor: Vector2 = _profile.get("idle_rig_ground_anchor")
	if anchor.x < 0.0:
		if idle == null:
			return
		anchor = idle.get("ground_anchor")
	var ground := CombatVisualProfile.centered_ground_anchor(anchor).clamp(Vector2.ZERO, Vector2.ONE) * canvas
	var padding: float = _profile.get("rig_horizontal_padding")
	var body_height: float = canvas.y * float(_profile.get("idle_body_height_fraction"))
	var display_scale: float = _profile.get("display_scale")
	var standard_height := body_height / maxf(display_scale, 0.01)
	var left := -padding
	var right := canvas.x + padding
	var transform := get_editor_interface().get_editor_viewport_2d().global_canvas_transform
	var full := Rect2(Vector2(left, 0.0), Vector2(canvas.x + 2.0 * padding, canvas.y))
	_outline(overlay, transform, full, EXTENT_COLOR, true)
	_outline(overlay, transform, Rect2(Vector2.ZERO, canvas), CANVAS_COLOR, false)
	_label(overlay, transform * Vector2(0, 0) + Vector2(5, -8), "%s × %s | запас %s" % [roundi(canvas.x), roundi(canvas.y), roundi(padding)], CANVAS_COLOR)
	for step in range(1, 5):
		var fraction := float(step) / 4.0
		var y := ground.y - standard_height * fraction
		var color := HEIGHT_COLOR if step == 4 else Color(HEIGHT_COLOR, 0.42)
		_dashed(overlay, transform * Vector2(left, y), transform * Vector2(right, y), color)
		_label(overlay, transform * Vector2(left, y) + Vector2(5, -5), "%d%%" % (step * 25), color)
	if not is_equal_approx(display_scale, 1.0):
		var own_y := ground.y - body_height
		overlay.draw_line(transform * Vector2(0, own_y), transform * Vector2(canvas.x, own_y), HEIGHT_COLOR, 2.0, true)
		_label(overlay, transform * Vector2(0, own_y) + Vector2(5, -5), "Высота персонажа: %d%%" % roundi(display_scale * 100.0), HEIGHT_COLOR)
	_dashed(overlay, transform * Vector2(ground.x, 0), transform * Vector2(ground.x, canvas.y), FLOOR_COLOR)
	overlay.draw_line(transform * Vector2(left, ground.y), transform * Vector2(right, ground.y), FLOOR_COLOR, 2.0, true)
	var marker := BattleFigureLayout.marker_size_for_body_height(body_height, float(_profile.get("stance_width_fraction")))
	var ellipse := PackedVector2Array()
	for index in range(65):
		var angle := TAU * float(index) / 64.0
		ellipse.append(transform * (ground + Vector2(cos(angle), sin(angle)) * marker * 0.5))
	overlay.draw_polyline(ellipse, FLOOR_COLOR, 1.5, true)
	var foot := transform * ground
	overlay.draw_line(foot - Vector2(8, 0), foot + Vector2(8, 0), FLOOR_COLOR, 2.0, true)
	overlay.draw_line(foot - Vector2(0, 8), foot + Vector2(0, 8), FLOOR_COLOR, 2.0, true)
	_label(overlay, foot + Vector2(10, 17), "Пол / центр активности (%.1f; %.1f)" % [ground.x, ground.y], FLOOR_COLOR)


func _outline(overlay: Control, transform: Transform2D, rect: Rect2, color: Color, dashed: bool) -> void:
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), rect.position])
	for index in range(4):
		var start := transform * corners[index]
		var finish := transform * corners[index + 1]
		if dashed:
			_dashed(overlay, start, finish, color)
		else:
			overlay.draw_line(start, finish, color, 1.5, true)


func _dashed(overlay: Control, start: Vector2, finish: Vector2, color: Color) -> void:
	overlay.draw_dashed_line(start, finish, color, 1.0, 8.0, true, true)


func _label(overlay: Control, position: Vector2, value: String, color: Color) -> void:
	var font := ThemeDB.fallback_font
	overlay.draw_string_outline(font, position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.06, 0.06, 0.06, 0.9))
	overlay.draw_string(font, position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
