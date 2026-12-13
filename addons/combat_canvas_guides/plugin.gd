@tool
extends EditorPlugin

const CHARACTER_DIR := "res://scenes/characters/"
const PROFILE_DIR := "res://combat_visuals/"
const CANVAS_COLOR := Color(0.9, 0.9, 0.9, 0.85)
const EXTENT_COLOR := Color(0.32, 0.65, 1.0, 0.9)
const FLOOR_COLOR := Color(0.3, 0.95, 0.48, 0.95)
const HEIGHT_COLOR := Color(1.0, 0.76, 0.28, 0.95)
const OUTSIDE_COLOR := Color(1.0, 0.35, 0.35, 0.95)

var _toggle: CheckButton
var _profile: CombatVisualProfile
var _guide: Dictionary = {}
var _scene_path := ""
var _enabled := true


func _enter_tree() -> void:
	_toggle = CheckButton.new()
	_toggle.text = "Боевой холст"
	_toggle.tooltip_text = "Габариты бойца, видимая область рига и единая шкала высоты"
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
	var profile: CombatVisualProfile
	var guide: Dictionary = {}
	if _scene_path.begins_with(CHARACTER_DIR) and not _scene_path.get_file().ends_with("_map_rig.tscn"):
		var relative := _scene_path.trim_prefix(CHARACTER_DIR)
		var character := relative.get_slice("/", 0)
		var path := PROFILE_DIR.path_join(character + ".tres")
		if ResourceLoader.exists(path):
			profile = ResourceLoader.load(path) as CombatVisualProfile
			guide = BattleRigCanvas.scene_guide(profile, _scene_path)
	_set_profile(profile if not guide.is_empty() else null)
	_guide = guide
	_toggle.visible = _profile != null
	update_overlays()


func _set_profile(profile: CombatVisualProfile) -> void:
	if _profile != null and _profile.changed.is_connected(_refresh_profile):
		_profile.changed.disconnect(_refresh_profile)
	_profile = profile
	if _profile != null:
		_profile.changed.connect(_refresh_profile)


func _forward_canvas_force_draw_over_viewport(overlay: Control) -> void:
	if not _enabled or _profile == null or _guide.is_empty():
		return
	var scene := get_editor_interface().get_edited_scene_root() as Node2D
	if scene == null:
		return
	var canvas: Vector2 = _guide["canvas"]
	var ground: Vector2 = _guide["ground"]
	var unit_height: float = _guide["standard_height"]
	var padding: float = _guide["padding"]
	if canvas.y <= 0.0 or unit_height <= 0.0:
		return
	var transform := get_editor_interface().get_editor_viewport_2d().global_canvas_transform * scene.global_transform
	var frame := Rect2(Vector2.ZERO, canvas)
	var render := BattleRigCanvas.render_bounds(scene, canvas, padding)
	_outline(overlay, transform, render, EXTENT_COLOR, true)
	_outline(overlay, transform, frame, CANVAS_COLOR, false)
	_label(overlay, transform * Vector2.ZERO + Vector2(5, -8), "%d × %d | масштаб %.0f%%" % [canvas.x, canvas.y, _profile.display_scale * 100.0], CANVAS_COLOR)
	for step in range(1, 7):
		var fraction := float(step) / 4.0
		var y := ground.y - unit_height * fraction
		var color := HEIGHT_COLOR if step == 4 else Color(HEIGHT_COLOR, 0.45)
		_dashed(overlay, transform * Vector2(render.position.x, y), transform * Vector2(render.end.x, y), color)
		_label(overlay, transform * Vector2(render.position.x, y) + Vector2(5, -5), "%d%%" % (step * 25), color)
	var artwork := BattleRigCanvas.artwork_bounds(scene)
	if artwork.has_area():
		var body_ratio := artwork.size.y / unit_height * 100.0
		var color := OUTSIDE_COLOR if not frame.encloses(artwork) or body_ratio > 100.0 else CANVAS_COLOR
		_outline(overlay, transform, artwork, Color(color, 0.5), true)
		_label(overlay, transform * artwork.position + Vector2(5, -9), "Габариты: %.0f%%" % body_ratio, color)
	_dashed(overlay, transform * Vector2(ground.x, render.position.y), transform * Vector2(ground.x, render.end.y), FLOOR_COLOR)
	overlay.draw_line(transform * Vector2(render.position.x, ground.y), transform * Vector2(render.end.x, ground.y), FLOOR_COLOR, 2.0, true)
	var marker := BattleFigureLayout.marker_size_for_body_height(unit_height * _profile.display_scale, _profile.stance_width_fraction)
	var ellipse := PackedVector2Array()
	for index in range(65):
		var angle := TAU * float(index) / 64.0
		ellipse.append(transform * (ground + Vector2(cos(angle), sin(angle)) * marker * 0.5))
	overlay.draw_polyline(ellipse, FLOOR_COLOR, 1.5, true)
	var foot := transform * ground
	overlay.draw_line(foot - Vector2(8, 0), foot + Vector2(8, 0), FLOOR_COLOR, 2.0, true)
	overlay.draw_line(foot - Vector2(0, 8), foot + Vector2(0, 8), FLOOR_COLOR, 2.0, true)
	_label(overlay, foot + Vector2(10, 17), "Линия земли (%.1f; %.1f)" % [ground.x, ground.y], FLOOR_COLOR)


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
