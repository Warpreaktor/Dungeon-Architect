@tool
extends EditorPlugin

const SlotOverlay := preload("res://addons/combat_canvas_guides/slot_overlay.gd")
const PROFILE_DIR := "res://combat_visuals/"

const RigSpace := preload("res://addons/combat_canvas_guides/rig_space.gd")
const REFERENCE_HERO := "res://combat_visuals/heroes/greb/greb.tres"

var _space: Node
var _ghost: CheckButton
var _portrait: TextureRect
var _toggle: CheckButton
var _profile: CombatVisualProfile
var _guide: Dictionary = {}
var _scene_path := ""
var _enabled := true
var _panel: VBoxContainer
var _characters: OptionButton
var _poses: OptionButton
var _open_scene: Button
var _edit_canvas: Button
var _compare: OptionButton
var _preview: Control
var _catalog: Array[Dictionary] = []
var _entries: Array[Dictionary] = []
var _selected_character := 0
var _live_scene: PackedScene
var _refresh_pending := false


func _enter_tree() -> void:
	_toggle = CheckButton.new()
	_toggle.text = "Боевой слот / холст"
	_toggle.tooltip_text = "Границы боевого слота, линия земли и габариты иллюстрации"
	_toggle.button_pressed = _enabled
	_toggle.hide()
	_toggle.toggled.connect(_on_toggle)
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _toggle)
	_ghost = CheckButton.new()
	_ghost.text = "Силуэт Греба"
	_ghost.hide()
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _ghost)
	_ghost.toggled.connect(_toggle_ghost)
	scene_changed.connect(_on_scene_changed)
	scene_saved.connect(_on_scene_saved)
	get_undo_redo().version_changed.connect(_schedule_geometry_refresh)
	get_editor_interface().get_resource_filesystem().resources_reload.connect(_on_resources_reload)
	set_force_draw_over_forwarding_enabled()
	_create_preview_panel()
	_refresh_catalog()
	get_editor_interface().get_file_system_dock().selection_changed.connect(_on_files_selected)
	get_editor_interface().get_inspector().edited_object_changed.connect(_on_inspector_changed)
	get_editor_interface().get_inspector().property_edited.connect(_on_property_edited)
	_on_scene_changed(get_editor_interface().get_edited_scene_root())


func _exit_tree() -> void:
	_release_space()
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _ghost)
	_ghost.queue_free()
	scene_changed.disconnect(_on_scene_changed)
	scene_saved.disconnect(_on_scene_saved)
	get_undo_redo().version_changed.disconnect(_schedule_geometry_refresh)
	get_editor_interface().get_resource_filesystem().resources_reload.disconnect(_on_resources_reload)
	get_editor_interface().get_file_system_dock().selection_changed.disconnect(_on_files_selected)
	get_editor_interface().get_inspector().edited_object_changed.disconnect(_on_inspector_changed)
	get_editor_interface().get_inspector().property_edited.disconnect(_on_property_edited)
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
	_open_scene = Button.new()
	_open_scene.text = "Открыть сцену"
	_open_scene.disabled = true
	_open_scene.pressed.connect(_open_selected_scene)
	toolbar.add_child(_open_scene)
	_edit_canvas = Button.new()
	_edit_canvas.text = "Размеры холста"
	_edit_canvas.pressed.connect(_edit_selected_canvas)
	toolbar.add_child(_edit_canvas)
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
	for file in BattleRigCanvas.profile_paths(PROFILE_DIR):
		var profile := load(file) as CombatVisualProfile
		if profile == null or profile.idle == null:
			continue
		_catalog.append({"profile": profile, "name": file.get_file().get_basename(), "entries": BattleRigCanvas.pose_entries(profile)})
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
		_open_scene.disabled = true
		_preview.call("set_character", 0, null, {})


func _on_pose_selected(index: int) -> void:
	if index < 0 or index >= _entries.size():
		return
	_poses.select(index)
	var profile: CombatVisualProfile = _catalog[_selected_character]["profile"]
	_open_scene.disabled = BattleRigCanvas.entry_scene(profile, _entries[index]) == null
	var scene := BattleRigCanvas.entry_scene(profile, _entries[index])
	var editable := BattleRigCanvas.editable_entry_scene(profile, _entries[index])
	var live := _live_scene if scene != null and (scene.resource_path == _scene_path or (editable != null and editable.resource_path == _scene_path)) else null
	_preview.call("set_character", 0, profile, _entries[index], live, BattleRigCanvas.scene_guide(profile, _scene_path, live).get("geometry", {}) if live != null else {})


func _edit_selected_canvas() -> void:
	if _selected_character >= _catalog.size() or _poses.selected < 0 or _poses.selected >= _entries.size():
		return
	var profile: CombatVisualProfile = _catalog[_selected_character]["profile"]
	var pose: CombatVisualPose = _entries[_poses.selected]["pose"]
	get_editor_interface().inspect_object(profile if BattleRigCanvas.entry_scene(profile, _entries[_poses.selected]) == profile.idle_rig else pose)


func _open_selected_scene() -> void:
	var index := _poses.selected
	if index < 0 or index >= _entries.size():
		return
	var profile: CombatVisualProfile = _catalog[_selected_character]["profile"]
	var scene := BattleRigCanvas.editable_entry_scene(profile, _entries[index])
	if scene != null and not scene.resource_path.is_empty():
		get_editor_interface().open_scene_from_path(scene.resource_path)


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
			var scene := BattleRigCanvas.entry_scene(item["profile"], entry)
			var live := _live_scene if scene != null and scene.resource_path == _scene_path else null
			_preview.call("set_character", 1, item["profile"], entry, live)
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


func _on_property_edited(_property: String) -> void:
	var object := get_editor_interface().get_inspector().get_edited_object()
	if object is CombatVisualProfile or object is CombatVisualPose or object is Animation or object is AnimationLibrary or (object is Node2D and _profile != null):
		_schedule_geometry_refresh()


func _schedule_geometry_refresh() -> void:
	if _refresh_pending:
		return
	var object := get_editor_interface().get_inspector().get_edited_object()
	if _profile == null and not (object is CombatVisualProfile or object is CombatVisualPose or object is Animation or object is AnimationLibrary):
		return
	_refresh_pending = true
	_refresh_edited_geometry.call_deferred()


func _refresh_edited_geometry() -> void:
	_refresh_pending = false
	if not is_inside_tree():
		return
	_live_scene = null
	var root := get_editor_interface().get_edited_scene_root() as Node2D
	if root != null and _profile != null:
		var snapshot := PackedScene.new()
		if snapshot.pack(root) == OK:
			_live_scene = snapshot
	_invalidate_geometry()
	_refresh_profile()
	_on_pose_selected(_poses.selected)
	_on_compare_selected(_compare.selected)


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
			var texture_path := pose.texture.resource_path if pose.texture != null and pose.fallback_pose == null else ""
			var scene := BattleRigCanvas.entry_scene(profile, entry)
			var rig_path := scene.resource_path if scene != null else ""
			var editable := BattleRigCanvas.editable_entry_scene(profile, entry)
			if texture_path == path or rig_path == path or (editable != null and editable.resource_path == path):
				_on_character_selected(index)
				_on_pose_selected(entry_index)
				return


func _on_toggle(value: bool) -> void:
	_enabled = value
	update_overlays()


func _toggle_ghost(enabled: bool) -> void:
	if not enabled:
		if is_instance_valid(_portrait):
			_portrait.queue_free()
			_portrait = null
		return
	var hero := load(REFERENCE_HERO) as CombatVisualProfile
	_portrait = TextureRect.new()
	_portrait.hide()
	_portrait.set_meta(&"combat_figure", true)
	_portrait.set_meta(&"combat_profile", hero)
	add_child(_portrait)
	BattleFigureLayout.set_idle_rig(_portrait, hero)
	BattleFigureLayout.set_idle_rig_playing(_portrait, true)


func _release_space() -> void:
	if is_instance_valid(_space):
		_space.free()
	_space = null


func _on_scene_changed(root: Node) -> void:
	_live_scene = null
	_release_space()
	_scene_path = root.scene_file_path if root != null else ""
	_refresh_profile()
	_select_for_path(_scene_path)


func _invalidate_geometry() -> void:
	for item in _catalog:
		(item["profile"] as CombatVisualProfile).invalidate_geometry()


func _on_scene_saved(path: String) -> void:
	if _profile == null:
		return
	_live_scene = null
	ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	_invalidate_geometry()
	_refresh_profile()
	_on_pose_selected(_poses.selected)
	_on_compare_selected(_compare.selected)


func _on_resources_reload(_paths: PackedStringArray) -> void:
	_invalidate_geometry()
	_refresh_catalog()
	_refresh_profile()


func _refresh_profile() -> void:
	var profile: CombatVisualProfile
	var guide: Dictionary = {}
	if not _scene_path.is_empty():
		for item in _catalog:
			var candidate: CombatVisualProfile = item["profile"]
			var match := BattleRigCanvas.scene_guide(candidate, _scene_path, _live_scene)
			if not match.is_empty():
				profile = candidate
				guide = match
				break
	_set_profile(profile)
	_guide = guide
	_toggle.visible = _profile != null
	_ghost.visible = _toggle.visible
	var root := get_editor_interface().get_edited_scene_root() as Node2D
	if _profile == null or root == null or _guide.body_height <= 0.0:
		_release_space()
	else:
		if not is_instance_valid(_space):
			_space = RigSpace.new()
			_space.attach(root)
		_space.configure(_guide.ground, _guide.body_height)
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
	var ground: Vector2 = _guide["ground"]
	if scene is CombatPoseScene:
		ground = (scene as CombatPoseScene).marker_position(&"Ground", ground)
	var side := BattleRigCanvas.slot_side(_guide["body_height"])
	if side <= 0.0:
		return
	var transform := get_editor_interface().get_editor_viewport_2d().global_canvas_transform * scene.global_transform
	var slot := BattleRigCanvas.slot_frame(ground, side)
	if is_instance_valid(_portrait) and _portrait.texture != null:
		var size := BattleFigureLayout.portrait_size(_portrait, side)
		var rect := BattleFigureLayout.visual_rect(_portrait, size)
		rect.position += ground - BattleFigureLayout.ground_point(_portrait, size)
		overlay.draw_texture_rect(_portrait.texture, transform * rect, false, Color(0.08, 0.12, 0.18, 0.38))
	SlotOverlay.draw_slot(overlay, transform, slot)
	var artwork := BattleRigCanvas.artwork_bounds(scene)
	SlotOverlay.draw_artwork(overlay, transform, artwork, slot)
	var frame: Rect2 = _guide["render_frame"]
	SlotOverlay.draw_canvas(overlay, transform, frame, artwork, frame.size)
	if artwork.has_area():
		SlotOverlay.label(overlay, transform * artwork.position + Vector2(5, -9), "Габариты: " + SlotOverlay.artwork_label(artwork, slot), SlotOverlay.artwork_color(artwork, slot))
	var marker := BattleFigureLayout.slot_marker_rect(side)
	var ellipse := PackedVector2Array()
	for index in range(65):
		var angle := TAU * float(index) / 64.0
		ellipse.append(transform * (slot.position + marker.get_center() + Vector2(cos(angle), sin(angle)) * marker.size * 0.5))
	overlay.draw_polyline(ellipse, SlotOverlay.FLOOR, 1.5, true)
	var foot := transform * ground
	overlay.draw_line(foot - Vector2(8, 0), foot + Vector2(8, 0), SlotOverlay.FLOOR, 2.0, true)
	overlay.draw_line(foot - Vector2(0, 8), foot + Vector2(0, 8), SlotOverlay.FLOOR, 2.0, true)
	SlotOverlay.label(overlay, foot + Vector2(10, 17), "Линия земли", SlotOverlay.FLOOR)


func _process(_delta: float) -> void:
	if _enabled and _profile != null:
		update_overlays()
