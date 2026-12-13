@tool
extends EditorPlugin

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
var _panel: VBoxContainer
var _characters: OptionButton
var _poses: OptionButton
var _compare: OptionButton
var _preview: Control
var _catalog: Array[Dictionary] = []
var _entries: Array[Dictionary] = []
var _selected_character := 0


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
	_create_preview_panel()
	_refresh_catalog()
	get_editor_interface().get_file_system_dock().selection_changed.connect(_on_files_selected)
	get_editor_interface().get_inspector().edited_object_changed.connect(_on_inspector_changed)
	_on_scene_changed(get_editor_interface().get_edited_scene_root())


func _exit_tree() -> void:
	scene_changed.disconnect(_on_scene_changed)
	get_editor_interface().get_resource_filesystem().resources_reload.disconnect(_on_resources_reload)
	get_editor_interface().get_file_system_dock().selection_changed.disconnect(_on_files_selected)
	get_editor_interface().get_inspector().edited_object_changed.disconnect(_on_inspector_changed)
	remove_control_from_bottom_panel(_panel)
	_panel.queue_free()
	_set_profile(null)
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _toggle)
	_toggle.queue_free()
	update_overlays()


func _create_preview_panel() -> void:
	_panel = VBoxContainer.new()
	_panel.name = "Боевой масштаб"
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var toolbar := HBoxContainer.new()
	_panel.add_child(toolbar)
	var title := Label.new()
	title.text = "Боец"
	toolbar.add_child(title)
	_characters = OptionButton.new()
	_characters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(_characters)
	var pose_title := Label.new()
	pose_title.text = "Поза"
	toolbar.add_child(pose_title)
	_poses = OptionButton.new()
	_poses.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(_poses)
	var compare_title := Label.new()
	compare_title.text = "Сравнить"
	toolbar.add_child(compare_title)
	_compare = OptionButton.new()
	_compare.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(_compare)
	_preview = preload("res://addons/combat_canvas_guides/pose_preview.gd").new() as Control
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(_preview)
	add_control_to_bottom_panel(_panel, "Боевой масштаб")
	_characters.item_selected.connect(_on_character_selected)
	_poses.item_selected.connect(_on_pose_selected)
	_compare.item_selected.connect(_on_compare_selected)


func _refresh_catalog() -> void:
	var previous_path := ""
	if _selected_character < _catalog.size():
		previous_path = (_catalog[_selected_character]["profile"] as Resource).resource_path
	_catalog.clear()
	var files := DirAccess.get_files_at(PROFILE_DIR)
	files.sort()
	for file in files:
		if not file.ends_with(".tres"):
			continue
		var profile := load(PROFILE_DIR.path_join(file)) as CombatVisualProfile
		if profile == null or profile.idle == null:
			continue
		_catalog.append({"profile": profile, "name": file.get_basename(), "entries": BattleRigCanvas.pose_entries(profile)})
	_characters.clear()
	_compare.clear()
	_compare.add_item("100% (эталон)")
	var chosen := 0
	for index in range(_catalog.size()):
		var item: Dictionary = _catalog[index]
		_characters.add_item(item["name"])
		_compare.add_item(item["name"])
		if (item["profile"] as Resource).resource_path == previous_path:
			chosen = index
	_compare.select(0)
	_on_character_selected(chosen)


func _on_character_selected(index: int) -> void:
	if index < 0 or index >= _catalog.size():
		return
	_selected_character = index
	_characters.select(index)
	_entries = _catalog[index]["entries"]
	_poses.clear()
	for entry in _entries:
		_poses.add_item(entry["label"])
	if not _entries.is_empty():
		_on_pose_selected(0)
	else:
		_preview.call("set_character", 0, null, {})


func _on_pose_selected(index: int) -> void:
	if index < 0 or index >= _entries.size():
		return
	_poses.select(index)
	_preview.call("set_character", 0, _catalog[_selected_character]["profile"], _entries[index])


func _on_compare_selected(index: int) -> void:
	if index <= 0 or index > _catalog.size():
		_compare.select(0)
		_preview.call("set_character", 1, null, {})
		return
	_compare.select(index)
	var item: Dictionary = _catalog[index - 1]
	var idle_entries: Array[Dictionary] = item["entries"]
	for entry in idle_entries:
		if entry["state"] == &"idle":
			_preview.call("set_character", 1, item["profile"], entry)
			return


func _on_files_selected() -> void:
	var selected := get_editor_interface().get_selected_paths()
	if not selected.is_empty():
		_select_for_path(selected[0])


func _on_inspector_changed() -> void:
	var object := get_editor_interface().get_inspector().get_edited_object()
	if object is CombatVisualPose:
		for index in range(_catalog.size()):
			var entries: Array[Dictionary] = _catalog[index]["entries"]
			for entry_index in range(entries.size()):
				if entries[entry_index]["pose"] == object:
					_on_character_selected(index)
					_on_pose_selected(entry_index)
					return
	if object is Resource:
		_select_for_path((object as Resource).resource_path)


func _select_for_path(path: String) -> void:
	if path.is_empty():
		return
	for index in range(_catalog.size()):
		var item: Dictionary = _catalog[index]
		var profile: CombatVisualProfile = item["profile"]
		if profile.resource_path == path:
			_on_character_selected(index)
			return
		var entries: Array[Dictionary] = item["entries"]
		for entry_index in range(entries.size()):
			var entry: Dictionary = entries[entry_index]
			var pose: CombatVisualPose = entry["pose"]
			var texture_path := pose.texture.resource_path if pose.texture != null else ""
			var rig_path := pose.rig_scene.resource_path if pose.rig_scene != null else ""
			if entry["state"] == &"idle" and profile.idle_rig != null:
				rig_path = profile.idle_rig.resource_path
			if texture_path == path or rig_path == path:
				_on_character_selected(index)
				_on_pose_selected(entry_index)
				return


func _on_toggle(value: bool) -> void:
	_enabled = value
	update_overlays()


func _on_scene_changed(root: Node) -> void:
	_scene_path = root.scene_file_path if root != null else ""
	_refresh_profile()
	_select_for_path(_scene_path)


func _on_resources_reload(_paths: PackedStringArray) -> void:
	_refresh_catalog()
	_refresh_profile()


func _refresh_profile() -> void:
	var profile: CombatVisualProfile
	var guide: Dictionary = {}
	if not _scene_path.is_empty():
		for item in _catalog:
			var candidate: CombatVisualProfile = item["profile"]
			var match := BattleRigCanvas.scene_guide(candidate, _scene_path)
			if not match.is_empty():
				profile = candidate
				guide = match
				break
	_set_profile(profile)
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
	var side := BattleRigCanvas.slot_side(_guide["body_height"])
	var padding: float = _guide["padding"]
	if canvas.y <= 0.0 or side <= 0.0:
		return
	var transform := get_editor_interface().get_editor_viewport_2d().global_canvas_transform * scene.global_transform
	var source_frame := Rect2(Vector2.ZERO, canvas)
	var slot := BattleRigCanvas.slot_frame(ground, side)
	var render := BattleRigCanvas.render_bounds(scene, canvas, padding)
	_outline(overlay, transform, source_frame, Color(CANVAS_COLOR, 0.3), true)
	_outline(overlay, transform, render, EXTENT_COLOR, true)
	_outline(overlay, transform, slot, CANVAS_COLOR, false)
	_label(overlay, transform * slot.position + Vector2(5, -8), "Боевой слот | холст %d × %d" % [canvas.x, canvas.y], CANVAS_COLOR)
	for step in range(1, 7):
		var fraction := float(step) / 4.0
		var y := ground.y - slot.size.y * BattleFigureLayout.GROUND_POINT.y * fraction
		var color := HEIGHT_COLOR if step == 4 else Color(HEIGHT_COLOR, 0.45)
		_dashed(overlay, transform * Vector2(render.position.x, y), transform * Vector2(render.end.x, y), color)
		_label(overlay, transform * Vector2(render.position.x, y) + Vector2(5, -5), "%d%%" % (step * 25), color)
	var artwork := BattleRigCanvas.artwork_bounds(scene)
	if artwork.has_area():
		var body_ratio := artwork.size.y / side * 100.0
		var color := OUTSIDE_COLOR if not slot.encloses(artwork) else CANVAS_COLOR
		_outline(overlay, transform, artwork, Color(color, 0.5), true)
		_label(overlay, transform * artwork.position + Vector2(5, -9), "Габариты: %.0f%% слота" % body_ratio, color)
	_dashed(overlay, transform * Vector2(ground.x, render.position.y), transform * Vector2(ground.x, render.end.y), FLOOR_COLOR)
	overlay.draw_line(transform * Vector2(render.position.x, ground.y), transform * Vector2(render.end.x, ground.y), FLOOR_COLOR, 2.0, true)
	var marker := BattleFigureLayout.marker_size_for_body_height(side * BattleFigureLayout.FIGURE_HEIGHT_FRACTION * _profile.display_scale, _profile.stance_width_fraction)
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
