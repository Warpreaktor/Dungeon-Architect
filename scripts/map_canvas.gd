class_name DungeonCanvas
extends Control

## Рисование карты и обработка мыши/пальцев. Логика карты живёт в DungeonMap.

signal map_edited
signal hover_changed(cell: Vector2i)
signal move_selection_changed(description: String)
signal move_failed
signal placement_rejected(message: String)
signal player_step_finished
signal trap_playback_finished
signal edit_action_committed(before: Dictionary, after: Dictionary)
signal configurable_entity_tapped(kind: String, entity_id: String)
signal message_cell_tapped(cell: Vector2i)
signal ground_loot_tapped(container_id: String)
signal energy_source_tapped(entity_id: String)

const TILE_SIZE := 48.0
const ZOOM_STEP := 1.12
const MONSTER_NO_WANDER_TOOL := "monster_no_wander"
const MONSTER_WANDER_ERASE_TOOL := "monster_wander_erase"
const FOG_SHADER: Shader = preload("res://shaders/map_fog.gdshader")
const FOG_COLOR := Color("#05080c")
const SLIDING_PLATES_SOUND: AudioStream = preload("res://assets/audio/traps/sliding_plates.wav")
const SLIDING_PLATES_SECONDS := 0.72
const HIDDEN_MARKER: Texture2D = preload("res://assets/icons/traps/blind_shroud.png")
var _portal_texture: Texture2D = ImageAsset.texture("res://assets/icons/portals/portal_gateway.png")
var _stairs_up_texture: Texture2D = ImageAsset.texture("res://assets/icons/map_objects/stairs_up.png")
var _local_portal_textures: Dictionary = {}
var _monster_rig_viewports: Dictionary = {}
var _trap_icons: Dictionary = {}
var _door_trap_icons: Dictionary = {}
var _fog_layer: ColorRect
var _fog_material: ShaderMaterial
var _fog_texture: ImageTexture
var _fog_mask: PackedByteArray = PackedByteArray()
var _fog_mask_size := Vector2i.ZERO

const MERCHANT_TEXTURE: Texture2D = preload("res://assets/icons/map_objects/merchant.png")
const CHEST_TEXTURE: Texture2D = preload("res://assets/icons/map_objects/chest.png")
const STAIRS_DOWN_TEXTURE: Texture2D = preload("res://assets/icons/map_objects/stairs_down.png")
const DOUBLE_TAP_MS := 400
const TAP_MOVE_LIMIT := 16.0
const PLAY_START_ZOOM := 4.0
const PLAY_MIN_ZOOM := 3.25
const PLAY_VISION_MIN_ZOOM := 2.7
const PLAY_MAX_ZOOM := 4.0
const PLAYER_STEP_SECONDS := GameSession.PLAYER_STEP_SECONDS
const DAMAGE_FLASH_IN_SECONDS: float = 0.13
const DAMAGE_FLASH_OUT_SECONDS: float = 0.24
const DAMAGE_FLASH_COLOR: Color = Color(1.0, 0.26, 0.26, 1.0)
const LOST_SPIRIT_ID := "lost_spirit"
const LOST_SPIRIT_PRESENCE_DISTANCE := 10
const LOST_SPIRIT_SHADER: Shader = preload("res://shaders/lost_spirit_presence.gdshader")
var _spirit_layer: ColorRect
var _spirit_material: ShaderMaterial

var map_data: DungeonMap
var _perf_map_generation: int = 0
var _perf_map_started: int = 0
var _perf_first_map_draw_pending: bool = false
var _perf_fitted_draw_pending: bool = false
var _perf_fitted_frame_callback: Callable
var game_session: GameSession
var mode: String = "edit" # edit | play | preview
var _preview_overview: ImageTexture
var _preview_mouse_button: int = MOUSE_BUTTON_NONE
var reachability_result: Dictionary = {}
var selected_tool: String = "wall"
var _terrain_brush_styles: Dictionary = TerrainStyleCatalog.DEFAULT_IDS.duplicate()
var sliding_plates_scope_error: Callable
var _sliding_plates_marker: Texture2D
var developer_interaction_enabled: bool = false
var show_grid: bool = true
var camera_offset := Vector2.ZERO
var zoom: float = 1.0
var _player_visual_cell := Vector2.ZERO
var _deferred_chest_visuals: Array[String] = []
var _player_animation := HeroMapAnimation.new()
var _player_rig_scene: PackedScene
var _player_rig_viewport: SubViewport
var _player_rig: HeroMapRig
var _player_step_tween: Tween
var _model_player_step := false
var _player_flash_tween: Tween
var _player_flash_color: Color = Color.WHITE

var _queued_visuals: Array[Node2D] = []
var _trap_scene_visual: Node2D
var _trap_scene_center: Vector2
var _hovered_edge := Vector3i(-1, -1, -1)
var _trap_playback: Tween
var _collapse_cell := Vector2i.ZERO
var _collapse_progress: float = -1.0
var _collapse_axis := Vector2i.ZERO
var _spike_burst_cell := Vector2i.ZERO
var _spike_burst_progress: float = -1.0
var _crossbow_progress: float = -1.0
var _crossbow_source := Vector2i.ZERO
var _crossbow_target := Vector2i.ZERO
var _crossbow_avoided: bool = false
var _trap_playback_destination := Vector2i.ZERO
var _sliding_progress: float = -1.0
var _sliding_changes: Dictionary = {}
var _sliding_previous_terrain: Dictionary = {}
var _sliding_movements: Array = []
var _sliding_sound: AudioStreamPlayer

var _hovered := Vector2i(-1, -1)
var _painting: bool = false
var _erasing: bool = false
var _panning: bool = false
var _touch_positions: Dictionary = {}
var _touch_blocked: bool = false # После мультитача кисть ждёт отпускания всех пальцев.
var _touch_starts: Dictionary = {}
var _touch_invalid_tap: bool = false
var _mouse_down := Vector2.ZERO
var _mouse_dragged: bool = false
var _last_tap_time: int = -10000
var _last_tap_cell := Vector2i(-1, -1)
var _cancelled_tap_time: int = -10000
var _cancelled_tap_cell := Vector2i(-1, -1)
var _moving_kind: String = ""
var _moving_id: String = ""
var _moving_from := Vector2i(-1, -1)
var _stroke_before: Dictionary = {}
var _stroke_erased_plate_marks: Dictionary = {}
var _settings_tap_timer: Timer
var _pending_settings_id: String = ""
var _pending_settings_kind: String = ""
var _settings_tool_pressed_id: String = ""



func _ready() -> void:
	for trap_id in TrapCatalog.list_ids():
		var trap: TrapDefinition = TrapCatalog.get_trap(trap_id)
		_trap_icons[trap_id] = trap.icon
		if trap.can_attach_to("door"):
			_door_trap_icons[trap_id] = trap.icon
	for color_id in DungeonMap.PORTAL_COLORS:
		_local_portal_textures[color_id] = ImageAsset.texture("res://assets/icons/portals/portal_%s.png" % color_id)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = FOG_SHADER
	_fog_material.set_shader_parameter("fog_color", FOG_COLOR)
	_fog_layer = ColorRect.new()
	_fog_layer.name = "FogOfWar"
	_fog_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_layer.material = _fog_material
	_fog_layer.hide()
	add_child(_fog_layer)
	_spirit_material = ShaderMaterial.new()
	_spirit_material.shader = LOST_SPIRIT_SHADER
	_spirit_layer = ColorRect.new()
	_spirit_layer.name = "LostSpiritPresence"
	_spirit_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spirit_layer.material = _spirit_material
	_spirit_layer.hide()
	add_child(_spirit_layer)
	_spirit_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_on_canvas_resized)
	visibility_changed.connect(_on_canvas_visibility_changed)
	get_window().focus_exited.connect(_on_canvas_focus_lost)
	_settings_tap_timer = Timer.new()
	_settings_tap_timer.one_shot = true
	_settings_tap_timer.wait_time = float(DOUBLE_TAP_MS) / 1000.0
	_settings_tap_timer.timeout.connect(_on_settings_tap_timeout)
	add_child(_settings_tap_timer)


func _on_canvas_visibility_changed() -> void:
	if mode == "preview" and not is_visible_in_tree():
		_reset_pointer_state()


func _on_canvas_focus_lost() -> void:
	if mode == "preview":
		_reset_pointer_state()


func _on_canvas_resized() -> void:
	if mode == "preview":
		_reset_pointer_state()
		fit_to_view()
	elif mode == "play" and game_session != null:
		if _trap_playback != null or _model_player_step or game_session.has_pending_encounter():
			_update_player_visual_cell(_player_visual_cell)
		else:
			center_on_cell(game_session.player_pos)
	else:
		queue_redraw()


func _reset_map_perf() -> void:
	if not OS.is_debug_build():
		return
	_perf_map_generation += 1
	_perf_map_started = 0
	_perf_first_map_draw_pending = false
	_perf_fitted_draw_pending = false
	if _perf_fitted_frame_callback.is_valid() and RenderingServer.frame_post_draw.is_connected(_perf_fitted_frame_callback):
		RenderingServer.frame_post_draw.disconnect(_perf_fitted_frame_callback)
	_perf_fitted_frame_callback = Callable()


func set_map(value: DungeonMap) -> void:
	_reset_map_perf()
	if OS.is_debug_build() and value != null:
		_perf_map_started = Time.get_ticks_usec()
		_perf_first_map_draw_pending = true
	_disconnect_monster_presentation()
	_clear_monster_rigs()
	_clear_player_rig()
	_player_animation = HeroMapAnimation.new()
	var interrupted: bool = _cancel_trap_playback()
	_cancel_player_step()
	_cancel_player_flash()
	reachability_result.clear()
	_stroke_before.clear()
	map_data = value
	_preview_overview = null
	game_session = null
	mode = "edit"
	mouse_force_pass_scroll_events = true
	if _fog_layer != null:
		_fog_layer.hide()
	if _spirit_layer != null:
		_spirit_layer.hide()
	_hovered = Vector2i(-1, -1)
	cancel_move_selection()
	_reset_pointer_state()
	call_deferred("_fit_after_layout")
	queue_redraw()
	if interrupted:
		trap_playback_finished.emit()


func set_preview_map(value: DungeonMap) -> void:
	_reset_map_perf()
	set_map(value)
	mode = "preview"
	mouse_force_pass_scroll_events = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if value != null:
		_preview_overview = MapPreview.make_overview(value)
	else:
		zoom = 1.0
		camera_offset = Vector2.ZERO
	show_grid = false
	fit_to_view()


func terrain_brush_style(kind: String) -> String:
	return _terrain_brush_styles.get(kind, "")


func set_terrain_brush(kind: String, style_id: String) -> void:
	if not _terrain_brush_styles.has(kind) or TerrainStyleCatalog.resolve_id(kind, style_id) != style_id:
		return
	if terrain_brush_style(kind) != style_id:
		finish_edit_stroke()
		_terrain_brush_styles[kind] = style_id
	set_selected_tool(kind)


func set_selected_tool(kind: String) -> void:
	if selected_tool == kind:
		return
	finish_edit_stroke()
	cancel_move_selection()
	_cancel_pending_settings_tap()
	selected_tool = kind
	_last_tap_time = -10000
	_last_tap_cell = Vector2i(-1, -1)
	_painting = false
	_erasing = false
	_panning = false
	# Переключение инструмента во время касания не начинает новый штрих.
	_touch_blocked = not _touch_positions.is_empty()
	queue_redraw()


func _reset_pointer_state() -> void:
	_preview_mouse_button = MOUSE_BUTTON_NONE
	_cancel_pending_settings_tap()
	_settings_tool_pressed_id = ""
	_painting = false
	_erasing = false
	_panning = false
	_touch_positions.clear()
	_touch_starts.clear()
	_touch_invalid_tap = false
	_mouse_dragged = false
	_last_tap_time = -10000
	_last_tap_cell = Vector2i(-1, -1)
	_touch_blocked = false


func set_game_session(value: GameSession) -> void:
	_reset_map_perf()
	_disconnect_monster_presentation()
	_clear_monster_rigs()
	_clear_player_rig()
	_deferred_chest_visuals.clear()
	var interrupted: bool = _cancel_trap_playback()
	_cancel_player_step()
	_cancel_player_flash()
	reachability_result.clear()
	cancel_move_selection()
	_reset_pointer_state()
	game_session = value
	_player_animation = HeroMapAnimation.new()
	_sync_player_animation()
	if _fog_layer != null:
		_fog_layer.hide()
	if _spirit_layer != null:
		_spirit_layer.hide()
	if value != null:
		map_data = value.map_data
		_player_visual_cell = Vector2(value.player_pos)
		mode = "play"
		value.monster_map_presentation_changed.connect(_sync_monster_rigs)
		_sync_monster_rigs()
	else:
		mode = "edit"
	queue_redraw()
	if interrupted:
		trap_playback_finished.emit()


# Дожидаемся размеров контейнера: при первой загрузке прежний deferred fit
# иногда выполнялся до окончательной раскладки интерфейса.
func _fit_after_layout() -> void:
	var perf_generation := _perf_map_generation
	for frame in range(2):
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	if mode == "edit":
		var fit_started := Time.get_ticks_usec()
		fit_to_view()
		if _perf_map_started > 0 and perf_generation == _perf_map_generation:
			var map_started := _perf_map_started
			_perf_map_started = 0
			var fit_finished := Time.get_ticks_usec()
			_perf_fitted_draw_pending = true
			print("[EditorPerf] fit map CPU: %.2f ms" % (float(fit_finished - fit_started) / 1000.0))
			print("[EditorPerf] set map to layout fit: %.2f ms" % (float(fit_finished - map_started) / 1000.0))
			if DisplayServer.get_name() != "headless":
				_perf_fitted_frame_callback = _on_fitted_map_frame.bind(perf_generation, map_started, fit_finished)
				RenderingServer.frame_post_draw.connect(_perf_fitted_frame_callback, CONNECT_ONE_SHOT)


func _on_fitted_map_frame(generation: int, map_started: int, fit_finished: int) -> void:
	if generation != _perf_map_generation or mode != "edit" or not is_inside_tree():
		return
	var drawn_at := Time.get_ticks_usec()
	print("[EditorPerf] set map to fitted frame: %.2f ms" % (float(drawn_at - map_started) / 1000.0))
	print("[EditorPerf] layout fit to rendered frame: %.2f ms" % (float(drawn_at - fit_finished) / 1000.0))


## Во время шага и воспроизведения ловушки новые команды перемещения не принимаются.
func is_player_moving() -> bool:
	return _model_player_step or (_player_step_tween != null and _player_step_tween.is_running()) or _trap_playback != null


func set_deferred_chest_visuals(chest_ids: Array[String]) -> void:
	_deferred_chest_visuals = chest_ids.duplicate()
	queue_redraw()


func animate_player_step(from_cell: Vector2i, to_cell: Vector2i) -> void:
	if mode != "play" or game_session == null or from_cell == to_cell:
		return
	_cancel_player_step()
	if game_session.has_pending_arrival():
		_model_player_step = true
		_update_player_visual_cell(game_session.player_step_visual_cell())
		_start_player_walk(Vector2(to_cell - from_cell))
		return
	if absi(to_cell.x - from_cell.x) + absi(to_cell.y - from_cell.y) > 1:
		_player_visual_cell = Vector2(to_cell)
		center_on_cell(to_cell)
		_player_step_tween = create_tween()
		_player_step_tween.tween_interval(0.01)
		_player_step_tween.finished.connect(_finish_player_step.bind(Vector2(to_cell)))
		return
	_player_visual_cell = Vector2(from_cell)
	_start_player_walk(Vector2(to_cell - from_cell))
	_player_step_tween = create_tween()
	_player_step_tween.set_trans(Tween.TRANS_LINEAR)
	_player_step_tween.tween_method(_update_player_visual_cell, Vector2(from_cell), Vector2(to_cell), PLAYER_STEP_SECONDS)
	_player_step_tween.finished.connect(_finish_player_step.bind(Vector2(to_cell)))


func sync_model_player_step() -> bool:
	if not _model_player_step or game_session == null:
		return false
	var cell := game_session.player_step_visual_cell()
	if game_session.has_pending_encounter() or game_session.player_step_ready():
		_model_player_step = false
		_finish_player_step(cell)
		return true
	_update_player_visual_cell(cell)
	return false


func _update_player_visual_cell(cell: Vector2) -> void:
	_player_visual_cell = cell
	var world_center := (_player_visual_cell + Vector2.ONE * 0.5) * TILE_SIZE
	camera_offset = size * 0.5 - world_center * zoom
	queue_redraw()


func _finish_player_step(cell: Vector2) -> void:
	_player_step_tween = null
	_stop_player_walk()
	_update_player_visual_cell(cell)
	player_step_finished.emit()


func _cancel_player_step() -> void:
	_model_player_step = false
	_stop_player_walk()
	if _player_step_tween != null:
		_player_step_tween.kill()
		_player_step_tween = null


func _sync_player_animation() -> bool:
	var definition: HeroDefinition = null
	if game_session != null:
		var representative := game_session.map_party_representative()
		definition = representative.definition if representative != null else null
	var scene: PackedScene = definition.map_rig_scene if definition != null else null
	var changed := scene != _player_rig_scene
	if changed:
		_clear_player_rig()
		_player_rig_scene = scene
		if scene != null:
			var instance := scene.instantiate()
			if instance is HeroMapRig:
				_player_rig = instance as HeroMapRig
				_player_rig_viewport = MapCharacterRig.create_viewport(_player_rig)
				_player_rig_viewport.name = "HeroRigViewport"
				add_child(_player_rig_viewport)
				_player_rig_viewport.add_child(_player_rig)
			else:
				instance.free()
	var frames: SpriteFrames = definition.map_sprite_frames if definition != null and not is_instance_valid(_player_rig) else null
	return _player_animation.configure(frames) or changed


func _disconnect_monster_presentation() -> void:
	if game_session != null and game_session.monster_map_presentation_changed.is_connected(_sync_monster_rigs):
		game_session.monster_map_presentation_changed.disconnect(_sync_monster_rigs)


func _monster_map_definition(entity: Dictionary) -> MonsterDefinition:
	if mode == "play" and game_session != null:
		return game_session.monster_map_representative(entity)
	return MonsterCatalog.map_representative(entity)


func _sync_monster_rigs() -> void:
	if game_session == null or map_data == null:
		return
	var retained := {}
	for entity in game_session.monster_entities():
		var definition := _monster_map_definition(entity)
		var scene := definition.map_rig_scene if definition != null else null
		var instance_id := str(entity["id"])
		var previous: SubViewport = _monster_rig_viewports.get(instance_id)
		if scene == null:
			continue
		if is_instance_valid(previous) and previous.get_meta(&"rig_scene", null) == scene:
			_configure_monster_rig_badge(previous.get_child(0) as MapCharacterRig, definition)
			retained[instance_id] = true
			continue
		_remove_monster_rig(instance_id)
		var instance := scene.instantiate()
		if not instance is MapCharacterRig:
			instance.free()
			continue
		var rig := instance as MapCharacterRig
		var viewport := MapCharacterRig.create_viewport(rig)
		viewport.set_meta(&"rig_scene", scene)
		add_child(viewport)
		viewport.add_child(rig)
		_configure_monster_rig_badge(rig, definition)
		_monster_rig_viewports[instance_id] = viewport
		retained[instance_id] = true
	for instance_id in _monster_rig_viewports.keys():
		if not retained.has(instance_id):
			_remove_monster_rig(instance_id)
	queue_redraw()


func _configure_monster_rig_badge(rig: MapCharacterRig, definition: MonsterDefinition) -> void:
	rig.set_tier_badge(MonsterTierIcon.overlay(definition.tier, true) if definition.rank == MonsterDefinition.Rank.BOSS else null)


func _remove_monster_rig(instance_id: String) -> void:
	var viewport: SubViewport = _monster_rig_viewports.get(instance_id)
	_monster_rig_viewports.erase(instance_id)
	if is_instance_valid(viewport):
		remove_child(viewport)
		viewport.queue_free()


func _clear_monster_rigs() -> void:
	for instance_id in _monster_rig_viewports.keys():
		_remove_monster_rig(instance_id)


func _monster_map_texture(entity: Dictionary, definition: MonsterDefinition = null) -> Texture2D:
	if definition == null:
		definition = _monster_map_definition(entity)
	if definition == null:
		return null
	if mode == "play" and definition.map_rig_scene != null:
		var viewport: SubViewport = _monster_rig_viewports.get(str(entity.get("id", "")))
		if is_instance_valid(viewport) and viewport.get_meta(&"rig_scene", null) == definition.map_rig_scene:
			return viewport.get_texture()
	return definition.icon


func _draw_monster_icon(entity: Dictionary, rect: Rect2) -> void:
	var definition := _monster_map_definition(entity)
	if definition == null:
		return
	var icon := _monster_map_texture(entity, definition)
	if icon == null:
		return
	var draw_rect_for_icon := rect
	if mode == "play":
		var viewport: SubViewport = _monster_rig_viewports.get(str(entity.get("id", "")))
		if is_instance_valid(viewport) and icon == viewport.get_texture():
			var rig := viewport.get_child(0) as MapCharacterRig
			draw_rect_for_icon = rig.map_draw_rect(rect)
			if definition.rank == MonsterDefinition.Rank.BOSS:
				draw_texture_rect(icon, draw_rect_for_icon, false)
				return
	draw_texture_rect(icon, draw_rect_for_icon, false)
	MonsterTierIcon.draw_badges(self, rect, definition.tier, definition.rank == MonsterDefinition.Rank.BOSS)


func _draw_live_monsters() -> void:
	for entity in game_session.monster_entities():
		var state := game_session.monster_movement_state(str(entity["id"]))
		if state == null or game_session.is_entity_hidden_from_hero(entity):
			continue
		if not game_session.debug_open_map and not game_session.is_visible(state.current_cell.x, state.current_cell.y):
			continue
		_draw_monster_icon(entity, Rect2(state.visual_cell() * TILE_SIZE, Vector2.ONE * TILE_SIZE))


func _clear_player_rig() -> void:
	if is_instance_valid(_player_rig_viewport):
		remove_child(_player_rig_viewport)
		_player_rig_viewport.queue_free()
	_player_rig_viewport = null
	_player_rig = null
	_player_rig_scene = null


func _start_player_walk(direction: Vector2, duration: float = PLAYER_STEP_SECONDS) -> void:
	_sync_player_animation()
	_player_animation.start_walk(direction)
	if is_instance_valid(_player_rig):
		_player_rig.start_walk(direction, duration)
	queue_redraw()


func _stop_player_walk() -> void:
	_player_animation.stop_walk()
	if is_instance_valid(_player_rig):
		_player_rig.stop_walk()
	queue_redraw()


func _process(delta: float) -> void:
	if mode != "play" or game_session == null:
		return
	var changed := _sync_player_animation()
	for entity in game_session.monster_entities():
		var state := game_session.monster_movement_state(str(entity["id"]))
		var viewport: SubViewport = _monster_rig_viewports.get(str(entity["id"]))
		if state == null or not is_instance_valid(viewport):
			continue
		var rig := viewport.get_child(0) as MapCharacterRig
		if state.is_moving() and rig.animation_player.has_animation(&"walk"):
			if rig.animation_player.assigned_animation != &"walk":
				rig.start_walk(Vector2(state.target_cell - state.current_cell), state.step_duration)
			# Pause advancement with the model during menus and battles.
			rig.animation_player.seek((1.0 - state.step_remaining / state.step_duration) * rig.animation_player.get_animation(&"walk").length, true)
			rig.animation_player.pause()
		else:
			if rig.animation_player.current_animation == &"walk" or rig.animation_player.assigned_animation == &"walk":
				rig.stop_walk()
	_update_lost_spirit_presence()
	if _player_animation.advance(delta) or changed:
		queue_redraw()


func _append_trap_walk(from_cell: Vector2, to_cell: Vector2) -> void:
	_trap_playback.tween_callback(_start_player_walk.bind(to_cell - from_cell, PLAYER_STEP_SECONDS * 0.65))
	_trap_playback.tween_method(_update_player_visual_cell, from_cell, to_cell, PLAYER_STEP_SECONDS * 0.65)
	_trap_playback.tween_callback(_stop_player_walk)


func play_trap_visuals(events: Array[Dictionary], destination: Vector2i) -> bool:
	if mode != "play" or game_session == null or _trap_playback != null:
		return false
	var playback_events: Array[Dictionary] = []
	for event in events:
		var effect: String = str(event.get("effect", ""))
		if effect in ["falling_slab", "spike_burst"] and event.get("cell") is Vector2i:
			playback_events.append({"effect": effect, "cell": event["cell"]})
		elif effect.begins_with("scene/") and event.get("cell") is Vector2i and TrapCatalog.has(effect.trim_prefix("scene/")):
			playback_events.append(event)
		elif effect == "sliding_plates" and event.get("cell") is Vector2i and event.get("changes") is Dictionary and event.get("movements") is Array:
			playback_events.append(event)
		elif effect == "crossbow_shot" and event.get("cell") is Vector2i and event.get("opener_cell") is Vector2i and event["cell"] != event["opener_cell"]:
			playback_events.append(event)
	if playback_events.is_empty():
		return false
	_cancel_player_step()
	_trap_playback_destination = destination
	_trap_playback = create_tween()
	for event in playback_events:
		if event["effect"] == "sliding_plates":
			_sliding_changes = event["changes"].duplicate()
			for cell in _sliding_changes:
				_sliding_previous_terrain[cell] = "floor" if _sliding_changes[cell] == "wall" else "wall"
			_sliding_movements = event["movements"].duplicate(true)
			_update_sliding_plates(0.0)
			break
	var visual_cell: Vector2 = _player_visual_cell
	for event in playback_events:
		var cell: Vector2i = event.get("opener_cell", event["cell"])
		if visual_cell != Vector2(cell):
			_append_trap_walk(visual_cell, Vector2(cell))
		match str(event["effect"]):
			"falling_slab":
				_trap_playback.tween_callback(_begin_collapse.bind(cell))
				_trap_playback.tween_method(_update_collapse, 0.0, 1.0, 0.65)
				_trap_playback.tween_callback(_clear_collapse)
			"crossbow_shot":
				_trap_playback.tween_callback(_begin_crossbow_shot.bind(event["cell"], cell, bool(event.get("avoided", false))))
				_trap_playback.tween_method(_update_crossbow_shot, 0.0, 1.0, 0.46)
				_trap_playback.tween_callback(_clear_crossbow_shot)
			"sliding_plates":
				_trap_playback.tween_callback(_play_sliding_plates_sound)
				_trap_playback.tween_method(_update_sliding_plates, 0.0, 1.0, SLIDING_PLATES_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				_trap_playback.tween_callback(_clear_sliding_plates)
			"spike_burst":
				_trap_playback.tween_callback(_begin_spike_burst.bind(cell))
				_trap_playback.tween_method(_update_spike_burst, 0.0, 1.0, 0.58)
				_trap_playback.tween_callback(_clear_spike_burst)
			_:
				var resource := TrapCatalog.definition(str(event.effect).trim_prefix("scene/"))
				if resource != null and resource.activation_scene != null:
					var scene := resource.activation_scene.instantiate() as Node2D
					if scene != null:
						var animation := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
						if animation != null and animation.has_animation("activate"):
							add_child(scene)
							scene.hide()
							_queued_visuals.append(scene)
							_trap_playback.tween_callback(_begin_trap_scene.bind(event.get("edge_origin", event.cell), event.cell, scene, event))
							_trap_playback.tween_interval(animation.get_animation("activate").length)
							_trap_playback.tween_callback(_clear_trap_scene)
						else:
							scene.free()
		visual_cell = Vector2(cell)
	if visual_cell != Vector2(destination):
		_append_trap_walk(visual_cell, Vector2(destination))
	_trap_playback.finished.connect(_finish_trap_playback)
	return true


func _begin_trap_scene(origin: Vector2i, destination: Vector2i, scene: Node2D, event: Dictionary) -> void:
	_clear_trap_scene()
	_trap_scene_center = (Vector2(origin + destination) * 0.5 + Vector2.ONE * 0.5) * TILE_SIZE
	_queued_visuals.erase(scene)
	_trap_scene_visual = scene
	_trap_scene_visual.show()
	if scene.has_method("configure"):
		scene.call("configure", event)
	_trap_scene_visual.rotation = PI * 0.5 if origin != destination and origin.y == destination.y else 0.0
	_update_trap_scene_transform()
	_trap_scene_visual.get_node("AnimationPlayer").play("activate")
	if _trap_scene_visual.has_node("Audio") and _trap_scene_visual.get_node("Audio").stream != null:
		_trap_scene_visual.get_node("Audio").play()


func _update_trap_scene_transform() -> void:
	if is_instance_valid(_trap_scene_visual):
		_trap_scene_visual.position = camera_offset + _trap_scene_center * zoom
		_trap_scene_visual.scale = Vector2.ONE * zoom


func _clear_trap_scene() -> void:
	if is_instance_valid(_trap_scene_visual):
		_trap_scene_visual.hide()
		_trap_scene_visual.queue_free()
	_trap_scene_visual = null


func _begin_collapse(cell: Vector2i) -> void:
	_collapse_cell = cell
	_collapse_axis = map_data.narrow_passage_axis(cell)
	_update_collapse(0.0)


func _update_collapse(progress: float) -> void:
	_collapse_progress = progress
	queue_redraw()


func _clear_collapse() -> void:
	_collapse_progress = -1.0
	queue_redraw()


func _begin_spike_burst(cell: Vector2i) -> void:
	_spike_burst_cell = cell
	_update_spike_burst(0.0)


func _update_spike_burst(progress: float) -> void:
	_spike_burst_progress = progress
	queue_redraw()


func _clear_spike_burst() -> void:
	_spike_burst_progress = -1.0
	queue_redraw()


func _begin_crossbow_shot(source: Vector2i, target: Vector2i, avoided: bool) -> void:
	_crossbow_source = source
	_crossbow_target = target
	_crossbow_avoided = avoided
	_update_crossbow_shot(0.0)


func _update_crossbow_shot(progress: float) -> void:
	_crossbow_progress = progress
	queue_redraw()


func _clear_crossbow_shot() -> void:
	_crossbow_progress = -1.0
	queue_redraw()


func _play_sliding_plates_sound() -> void:
	if _sliding_sound == null:
		_sliding_sound = AudioStreamPlayer.new()
		_sliding_sound.bus = &"SFX"
		_sliding_sound.stream = SLIDING_PLATES_SOUND
		add_child(_sliding_sound)
	_sliding_sound.play()


func _update_sliding_plates(progress: float) -> void:
	_sliding_progress = progress
	queue_redraw()


func _clear_sliding_plates() -> void:
	_sliding_progress = -1.0
	_sliding_changes.clear()
	_sliding_previous_terrain.clear()
	_sliding_movements.clear()
	if _sliding_sound != null:
		_sliding_sound.stop()
	queue_redraw()


func skip_trap_playback() -> void:
	if _trap_playback != null:
		_trap_playback.kill()
		_finish_trap_playback()


func _finish_trap_playback() -> void:
	_trap_playback = null
	_stop_player_walk()
	_clear_collapse()
	for queued in _queued_visuals:
		queued.queue_free()
	_queued_visuals.clear()
	_clear_spike_burst()
	_clear_crossbow_shot()
	_clear_sliding_plates()
	_clear_trap_scene()
	_update_player_visual_cell(Vector2(_trap_playback_destination))
	trap_playback_finished.emit()


func _cancel_trap_playback() -> bool:
	_stop_player_walk()
	var interrupted: bool = _trap_playback != null
	if interrupted:
		_trap_playback.kill()
		_trap_playback = null
	_clear_collapse()
	for queued in _queued_visuals:
		queued.queue_free()
	_queued_visuals.clear()
	_clear_spike_burst()
	_clear_crossbow_shot()
	_clear_sliding_plates()
	_clear_trap_scene()
	return interrupted


func flash_player_damage() -> void:
	if mode != "play" or game_session == null:
		return
	_cancel_player_flash()
	_player_flash_tween = create_tween()
	_player_flash_tween.tween_method(_set_player_flash_color, Color.WHITE, DAMAGE_FLASH_COLOR, DAMAGE_FLASH_IN_SECONDS)
	_player_flash_tween.tween_method(_set_player_flash_color, DAMAGE_FLASH_COLOR, Color.WHITE, DAMAGE_FLASH_OUT_SECONDS)
	_player_flash_tween.tween_method(_set_player_flash_color, Color.WHITE, DAMAGE_FLASH_COLOR, DAMAGE_FLASH_IN_SECONDS)
	_player_flash_tween.tween_method(_set_player_flash_color, DAMAGE_FLASH_COLOR, Color.WHITE, DAMAGE_FLASH_OUT_SECONDS)


func _set_player_flash_color(value: Color) -> void:
	_player_flash_color = value
	queue_redraw()


func _cancel_player_flash() -> void:
	if _player_flash_tween != null and _player_flash_tween.is_valid():
		_player_flash_tween.kill()
	_player_flash_tween = null
	_player_flash_color = Color.WHITE


func fit_to_view() -> void:
	if map_data == null or size.x <= 0 or size.y <= 0:
		return
	var map_size := Vector2(map_data.width, map_data.height) * TILE_SIZE
	var padding := 16.0 if mode == "preview" else 72.0
	zoom = clampf(minf((size.x - padding) / map_size.x, (size.y - padding) / map_size.y), _minimum_edit_zoom(), 2.5)
	camera_offset = (size - map_size * zoom) / 2.0
	queue_redraw()


func _minimum_edit_zoom() -> float:
	if mode != "preview" or map_data == null:
		return 0.2
	var extent := Vector2(map_data.width, map_data.height) * TILE_SIZE
	return clampf(minf((size.x - 16.0) / extent.x, (size.y - 16.0) / extent.y), 0.001, 0.2)


func center_on_cell(cell: Vector2i) -> void:
	if map_data == null:
		return
	var world_center := (Vector2(cell) + Vector2.ONE * 0.5) * TILE_SIZE
	camera_offset = size * 0.5 - world_center * zoom
	queue_redraw()


func zoom_at(screen_point: Vector2, factor: float) -> void:
	if not is_finite(factor) or factor <= 0.0:
		return
	var min_play_zoom := PLAY_MIN_ZOOM
	if game_session != null and game_session.hero != null and game_session.hero.has_vision_effect():
		min_play_zoom = PLAY_VISION_MIN_ZOOM
	var new_zoom := clampf(zoom * factor, min_play_zoom if mode == "play" else _minimum_edit_zoom(), PLAY_MAX_ZOOM if mode == "play" else 3.5)
	if mode == "play" and game_session != null:
		zoom = new_zoom
		center_on_cell(game_session.player_pos)
	else:
		camera_offset = screen_point - (screen_point - camera_offset) * (new_zoom / zoom)
		zoom = new_zoom
		queue_redraw()


func _draw_monster_wander_marks(bounds: Rect2i) -> void:
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			if not map_data.is_monster_wander_forbidden(Vector2i(x, y)):
				continue
			var rect := Rect2(Vector2(x, y) * TILE_SIZE, Vector2.ONE * TILE_SIZE).grow(-2.0)
			draw_rect(rect, Color(0.73, 0.30, 0.88, 0.22))
			draw_rect(rect, Color(0.85, 0.52, 0.95, 0.9), false, 2.0 / zoom)
			draw_line(rect.position, rect.end, Color(0.85, 0.52, 0.95, 0.9), 2.0 / zoom)


func _draw() -> void:
	var profile_draw := (_perf_first_map_draw_pending or _perf_fitted_draw_pending) and mode == "edit"
	var draw_started := Time.get_ticks_usec() if profile_draw else 0
	var fog_enabled: bool = mode == "play" and game_session != null and not game_session.debug_open_map
	draw_rect(Rect2(Vector2.ZERO, size), FOG_COLOR if fog_enabled else Color("#131a22"))
	if map_data == null:
		_fog_layer.hide()
		return
	if mode == "preview" and _preview_overview != null and TILE_SIZE * zoom < 10.0:
		_draw_preview_overview()
		return
	var min_x := clampi(floori(-camera_offset.x / (TILE_SIZE * zoom)) - 1, 0, map_data.width)
	var min_y := clampi(floori(-camera_offset.y / (TILE_SIZE * zoom)) - 1, 0, map_data.height)
	var max_x := clampi(ceili((size.x - camera_offset.x) / (TILE_SIZE * zoom)) + 1, 0, map_data.width)
	var max_y := clampi(ceili((size.y - camera_offset.y) / (TILE_SIZE * zoom)) + 1, 0, map_data.height)
	if min_x >= max_x or min_y >= max_y:
		_fog_layer.hide()
		return
	_update_fog(Rect2i(min_x, min_y, max_x - min_x, max_y - min_y))

	var stairs_up_cell := Vector2i(-1, -1)
	if mode == "play" and game_session != null and game_session.has_stairs_up():
		stairs_up_cell = map_data.find_entity_position("player_spawn")
	draw_set_transform(camera_offset, 0.0, Vector2.ONE * zoom)
	for y in range(min_y, max_y):
		for x in range(min_x, max_x):
			_draw_cell(x, y, stairs_up_cell)
	_draw_edge_traps(Rect2i(min_x, min_y, max_x - min_x, max_y - min_y))
	_update_trap_scene_transform()
	if mode == "play" and game_session != null:
		_draw_live_monsters()
	if _sliding_progress >= 0.0:
		_draw_sliding_plates_transition()
	if mode == "edit":
		_draw_sliding_plates_marks(Rect2i(min_x, min_y, max_x - min_x, max_y - min_y))
		_draw_monster_wander_marks(Rect2i(min_x, min_y, max_x - min_x, max_y - min_y))

	if mode == "play" and game_session != null and map_data.contains(game_session.player_pos.x, game_session.player_pos.y):
		_draw_player(_player_visual_cell * TILE_SIZE)
		if _player_visual_cell.distance_to(Vector2(game_session.player_pos)) < 0.01:
			for entity in map_data.entities_at(game_session.player_pos.x, game_session.player_pos.y):
				if TrapCatalog.is_floor_entity(entity) and game_session.is_trap_revealed(entity):
					_draw_triggered_trap_marker(_player_visual_cell * TILE_SIZE, entity)

	if _collapse_progress >= 0.0:
		_draw_collapse()
	if _spike_burst_progress >= 0.0:
		_draw_spike_burst()
	if _crossbow_progress >= 0.0:
		_draw_crossbow_shot()

	if show_grid:
		var grid_color := Color(0.82, 0.84, 0.91, 0.20)
		for x in range(min_x, max_x + 1):
			var pos_x := float(x) * TILE_SIZE
			draw_line(Vector2(pos_x, float(min_y) * TILE_SIZE), Vector2(pos_x, float(max_y) * TILE_SIZE), grid_color, 1.0 / zoom)
		for y in range(min_y, max_y + 1):
			var pos_y := float(y) * TILE_SIZE
			draw_line(Vector2(float(min_x) * TILE_SIZE, pos_y), Vector2(float(max_x) * TILE_SIZE, pos_y), grid_color, 1.0 / zoom)

	if mode == "edit" and not _moving_kind.is_empty() and map_data.contains(_moving_from.x, _moving_from.y):
		var chosen := Rect2(Vector2(_moving_from) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
		draw_rect(chosen, Color(1.0, 0.78, 0.24, 0.20))
		draw_rect(chosen.grow(-2), Color("#ffd26c"), false, 3.0 / zoom)
	if mode == "edit" and selected_tool != "hand" and map_data.contains(_hovered.x, _hovered.y):
		var hovered_rect := Rect2(Vector2(_hovered) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
		draw_rect(hovered_rect, Color(0.34, 0.80, 1.0, 0.22))
		draw_rect(hovered_rect, Color("#82d3fd"), false, 2.0 / zoom)
	if not fog_enabled:
		draw_rect(Rect2(0, 0, map_data.width * TILE_SIZE, map_data.height * TILE_SIZE), Color("#9da5ab"), false, 2.0 / zoom)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if profile_draw:
		var stage := "first and fitted" if _perf_first_map_draw_pending and _perf_fitted_draw_pending else ("first" if _perf_first_map_draw_pending else "fitted")
		_perf_first_map_draw_pending = false
		_perf_fitted_draw_pending = false
		print("[EditorPerf] %s map draw CPU (%d visible cells): %.2f ms" % [stage, (max_x - min_x) * (max_y - min_y), float(Time.get_ticks_usec() - draw_started) / 1000.0])


func _draw_preview_overview() -> void:
	var extent := Vector2(map_data.width, map_data.height) * TILE_SIZE * zoom
	draw_texture_rect(_preview_overview, Rect2(camera_offset, extent), false)
	for entity in map_data.entities:
		var kind := str(entity["type"])
		if kind not in ["player_spawn", "stairs_down"]:
			continue
		var center := camera_offset + (Vector2(entity["x"], entity["y"]) + Vector2.ONE * 0.5) * TILE_SIZE * zoom
		draw_circle(center, 4, Color("#131a22"))
		draw_circle(center, 3, MapPreview.PREVIEW_COLORS[kind])


func _lost_spirit_presence() -> Dictionary:
	if mode != "play" or game_session == null or map_data == null:
		return {}
	var player_cell: Vector2i = game_session.player_pos
	if not map_data.contains(player_cell.x, player_cell.y):
		return {}
	var best_distance: int = LOST_SPIRIT_PRESENCE_DISTANCE + 1
	var best_screen := Vector2.ZERO
	var found := false
	for entity in game_session.monster_entities():
		if DungeonMap.is_entity_hidden(entity):
			continue
		if not DungeonMap.monster_party_ids(entity).has(LOST_SPIRIT_ID):
			continue
		var state := game_session.monster_movement_state(str(entity["id"]))
		if state == null:
			continue
		var distance: int = absi(state.current_cell.x - player_cell.x) + absi(state.current_cell.y - player_cell.y)
		if distance > LOST_SPIRIT_PRESENCE_DISTANCE or distance >= best_distance:
			continue
		best_distance = distance
		best_screen = camera_offset + (state.visual_cell() + Vector2.ONE * 0.5) * TILE_SIZE * zoom
		found = true
	if not found:
		return {}
	var intensity: float = clampf(1.0 - float(best_distance - 1) / float(maxi(1, LOST_SPIRIT_PRESENCE_DISTANCE - 1)), 0.0, 1.0)
	return {
		"distance": best_distance,
		"intensity": intensity,
		"screen": best_screen
	}


func _update_lost_spirit_presence() -> void:
	if _spirit_layer == null:
		return
	var presence := _lost_spirit_presence()
	var intensity := float(presence.get("intensity", 0.0))
	_spirit_layer.visible = intensity > 0.0
	if not _spirit_layer.visible:
		return
	var hero_screen := camera_offset + (_player_visual_cell + Vector2.ONE * 0.5) * TILE_SIZE * zoom
	var direction: Vector2 = presence["screen"] - hero_screen
	_spirit_material.set_shader_parameter("direction", direction.normalized() if not direction.is_zero_approx() else Vector2.UP)
	_spirit_material.set_shader_parameter("viewport_size", size)
	_spirit_material.set_shader_parameter("intensity", intensity)


func _draw_sliding_plates_transition() -> void:
	for movement in _sliding_movements:
		var origin: Vector2i = movement["from"]
		var target: Vector2i = movement["to"]
		var from_revealed: bool = game_session.is_revealed(origin.x, origin.y)
		var to_revealed: bool = game_session.is_revealed(target.x, target.y)
		if not from_revealed and not to_revealed:
			continue
		var position: Vector2 = Vector2(origin).lerp(Vector2(target), _sliding_progress)
		var scale_factor: float = 1.0
		if origin == target:
			scale_factor = _sliding_progress if movement["appearing"] else 1.0 - _sliding_progress
		elif not from_revealed or not to_revealed:
			position = Vector2(origin if from_revealed else target)
			scale_factor = 1.0 - _sliding_progress if from_revealed else _sliding_progress
		if scale_factor <= 0.0:
			continue
		var extent: Vector2 = Vector2.ONE * TILE_SIZE * scale_factor
		var rect := Rect2(position * TILE_SIZE + (Vector2.ONE * TILE_SIZE - extent) * 0.5, extent)
		var atlas := WallTiles.atlas_for_cell(map_data, target)
		var texture: Texture2D = atlas.texture
		var destination_region: Rect2i = WallTiles.texture_region(map_data, target, {}, atlas)
		if origin == target and movement["appearing"]:
			draw_texture_rect_region(texture, rect, Rect2(destination_region))
		else:
			var source_region: Rect2i = WallTiles.texture_region(map_data, origin, _sliding_previous_terrain, atlas)
			draw_texture_rect_region(texture, rect, Rect2(source_region))
			if origin != target and source_region != destination_region:
				var blend: float = smoothstep(0.65, 1.0, _sliding_progress)
				draw_texture_rect_region(texture, rect, Rect2(destination_region), Color(1.0, 1.0, 1.0, blend))


func _draw_sliding_plates_marks(visible_cells: Rect2i) -> void:
	for mark in map_data.sliding_plates_marks():
		var cell: Vector2i = SlidingPlates.mark_cell(mark)
		if not visible_cells.has_point(cell):
			continue
		var operation: String = mark["operation"]
		var center: Vector2 = (Vector2(cell) + Vector2.ONE * 0.5) * TILE_SIZE
		var arrow: Texture2D = SlidingPlates.FOUR_ARROWS_ART if operation == SlidingPlates.TOGGLE else SlidingPlates.DIRECTION_ARROW_ART
		var direction: Vector2i = SlidingPlates.DIRECTIONS.get(operation, Vector2i.RIGHT)
		var angle: float = Vector2(direction).angle()
		draw_set_transform(camera_offset + center * zoom, angle, Vector2.ONE * zoom)
		var extent: Vector2 = Vector2.ONE * TILE_SIZE
		draw_texture_rect(arrow, Rect2(-extent * 0.5, extent), false)
	draw_set_transform(camera_offset, 0.0, Vector2.ONE * zoom)


func _draw_collapse() -> void:
	var center: Vector2 = (Vector2(_collapse_cell) + Vector2.ONE * 0.5) * TILE_SIZE
	var angle: float = PI * 0.5 if _collapse_axis == Vector2i.RIGHT else 0.0
	draw_set_transform(camera_offset + center * zoom, angle, Vector2.ONE * zoom)
	var progress: float = _collapse_progress
	var fall: float = clampf(progress / 0.42, 0.0, 1.0)
	var impact: float = clampf((progress - 0.42) / 0.58, 0.0, 1.0)
	var opacity: float = 1.0 - smoothstep(0.55, 1.0, progress)
	var height: float = lerpf(-28.0, 0.0, fall * fall)
	var fall_offset: Vector2 = Vector2(0.0, height).rotated(-angle)
	var shadow := Rect2(-21.0, -12.0, 42.0, 24.0)
	draw_rect(shadow, Color(0.03, 0.04, 0.06, lerpf(0.18, 0.65, fall) * opacity))
	var top := PackedVector2Array([Vector2(-22, -14), Vector2(15, -14), Vector2(22, -8), Vector2(-16, -8)])
	var face := PackedVector2Array([Vector2(-22, -14), Vector2(-16, -8), Vector2(22, -8), Vector2(22, 12), Vector2(-16, 12), Vector2(-22, 6)])
	for index in face.size():
		face[index] = face[index] + fall_offset
	for index in top.size():
		top[index] = top[index] + fall_offset
	draw_colored_polygon(face, Color(0.32, 0.36, 0.43, opacity))
	draw_colored_polygon(top, Color(0.76, 0.79, 0.83, opacity))
	draw_polyline(PackedVector2Array([Vector2(-5, -8) + fall_offset, Vector2(-10, 1) + fall_offset, Vector2(0, 5) + fall_offset, Vector2(-3, 12) + fall_offset]), Color(0.13, 0.17, 0.23, opacity), 2.0, true)
	if progress >= 0.42:
		for index in range(12):
			var direction := Vector2.from_angle(TAU * float(index) / 12.0)
			var dust_pos: Vector2 = direction * lerpf(8.0, 30.0, impact)
			draw_circle(dust_pos, lerpf(2.0, 5.5, impact), Color(0.69, 0.64, 0.54, (1.0 - impact) * 0.64))
		var ring_alpha: float = (1.0 - impact) * 0.75
		draw_arc(Vector2.ZERO, lerpf(12.0, 29.0, impact), 0.0, TAU, 32, Color(1.0, 0.84, 0.61, ring_alpha), 1.5, true)
	draw_set_transform(camera_offset, 0.0, Vector2.ONE * zoom)


func _draw_spike_burst() -> void:
	var center: Vector2 = (Vector2(_spike_burst_cell) + Vector2.ONE * 0.5) * TILE_SIZE
	draw_set_transform(camera_offset + center * zoom, 0.0, Vector2.ONE * zoom)
	var progress: float = _spike_burst_progress
	var rise: float = smoothstep(0.08, 0.34, progress)
	var retract: float = 1.0 - smoothstep(0.62, 1.0, progress)
	var spike_phase: float = clampf(rise * retract, 0.0, 1.0)
	var impact: float = clampf((progress - 0.26) / 0.74, 0.0, 1.0)
	var glow_alpha: float = (1.0 - smoothstep(0.58, 1.0, progress)) * 0.56
	draw_circle(Vector2.ZERO, lerpf(7.0, 18.0, impact), Color(0.98, 0.24, 0.18, glow_alpha))
	draw_arc(Vector2.ZERO, lerpf(10.0, 28.0, impact), 0.0, TAU, 32, Color(1.0, 0.84, 0.56, (1.0 - impact) * 0.62), 1.7, true)
	var crack_alpha: float = 0.26 + spike_phase * 0.5
	for points in [PackedVector2Array([Vector2(-18, 4), Vector2(-8, 0), Vector2(0, 1), Vector2(9, -4), Vector2(18, -1)]), PackedVector2Array([Vector2(-12, 14), Vector2(-5, 9), Vector2(2, 6), Vector2(8, 10), Vector2(14, 7)]), PackedVector2Array([Vector2(-15, -10), Vector2(-5, -7), Vector2(3, -12), Vector2(12, -9)])]:
		draw_polyline(points, Color(0.18, 0.06, 0.04, crack_alpha), 2.0, true)
	var positions := [-16.0, -8.0, 0.0, 8.0, 16.0]
	for index in positions.size():
		var offset_x: float = positions[index]
		var height: float = lerpf(0.0, 18.0 + float(index % 2) * 5.0 + (6.0 if index == 2 else 0.0), spike_phase)
		var width: float = 5.0 if index == 2 else 4.0
		var base_y: float = 14.0 - height * 0.15
		var spike := PackedVector2Array([Vector2(offset_x - width, 14), Vector2(offset_x, base_y - height), Vector2(offset_x + width, 14)])
		draw_colored_polygon(spike, Color(0.85, 0.87, 0.90, 0.96))
		draw_polyline(PackedVector2Array([Vector2(offset_x - width, 14), Vector2(offset_x, base_y - height), Vector2(offset_x + width, 14)]), Color(0.39, 0.43, 0.46, 0.9), 1.3, true)
		draw_line(Vector2(offset_x, base_y - height), Vector2(offset_x, 13), Color(0.63, 0.66, 0.71, 0.72), 1.0)
	if progress >= 0.22:
		for index in range(10):
			var direction := Vector2.from_angle(TAU * float(index) / 10.0)
			var particle_distance: float = lerpf(5.0, 26.0, impact)
			var particle_radius: float = lerpf(1.0, 3.5, 1.0 - impact * 0.55)
			var tint: Color = Color(0.76, 0.68, 0.53, (1.0 - impact) * 0.72) if index % 2 == 0 else Color(0.93, 0.30, 0.18, (1.0 - impact) * 0.48)
			draw_circle(direction * particle_distance, particle_radius, tint)
	draw_set_transform(camera_offset, 0.0, Vector2.ONE * zoom)


func _draw_crossbow_shot() -> void:
	var source: Vector2 = (Vector2(_crossbow_source) + Vector2.ONE * 0.5) * TILE_SIZE
	var target: Vector2 = (Vector2(_crossbow_target) + Vector2.ONE * 0.5) * TILE_SIZE
	var direction: Vector2 = (target - source).normalized()
	var side: Vector2 = direction.orthogonal()
	var start: Vector2 = source + direction * TILE_SIZE * 0.14
	var finish: Vector2 = target
	if _crossbow_avoided:
		finish += direction * TILE_SIZE * 0.23 + side * TILE_SIZE * 0.38
	var flight: Vector2 = (finish - start).normalized()
	var wing: Vector2 = flight.orthogonal()
	var progress: float = _crossbow_progress
	var launch_alpha: float = 1.0 - smoothstep(0.0, 0.24, progress)
	if launch_alpha > 0.0:
		draw_circle(start, 5.5, Color(1.0, 0.76, 0.38, launch_alpha * 0.48))
		for index in range(5):
			var ray: Vector2 = direction.rotated((float(index) - 2.0) * 0.45)
			draw_line(start + ray * 3.0, start + ray * 11.0, Color(1.0, 0.88, 0.58, launch_alpha), 1.4, true)
	if progress < 0.56:
		var tip: Vector2 = start.lerp(finish, clampf(progress / 0.56, 0.0, 1.0))
		var tail: Vector2 = tip - flight * 16.0
		draw_line(tail - flight * 12.0, tip, Color(0.83, 0.92, 1.0, 0.24), 4.0, true)
		draw_line(tail, tip - flight * 4.0, Color(0.65, 0.46, 0.25), 2.0, true)
		draw_line(tail + wing * 3.0, tail + flight * 5.0, Color(0.85, 0.87, 0.9), 1.5, true)
		draw_line(tail - wing * 3.0, tail + flight * 5.0, Color(0.85, 0.87, 0.9), 1.5, true)
		draw_colored_polygon(PackedVector2Array([tip, tip - flight * 6.0 + wing * 3.0, tip - flight * 6.0 - wing * 3.0]), Color(0.90, 0.94, 0.98))
	else:
		var impact: float = clampf((progress - 0.56) / 0.44, 0.0, 1.0)
		var alpha: float = 1.0 - impact
		if not _crossbow_avoided:
			draw_circle(finish, lerpf(5.0, 12.0, impact), Color(0.98, 0.62, 0.25, alpha * 0.38))
			for index in range(8):
				var ray: Vector2 = Vector2.from_angle(TAU * float(index) / 8.0)
				draw_line(finish + ray * lerpf(3.0, 15.0, impact), finish + ray * lerpf(8.0, 20.0, impact), Color(1.0, 0.84, 0.57, alpha), 1.3, true)
		else:
			draw_line(finish - flight * 17.0, finish + flight * 3.0, Color(0.79, 0.89, 1.0, alpha * 0.7), 1.5, true)


func _update_fog(cells: Rect2i) -> void:
	if mode != "play" or game_session == null or game_session.debug_open_map or not cells.has_area():
		_fog_layer.hide()
		return
	var bounds: Rect2i = cells.grow(1)
	var mask := PackedByteArray()
	mask.resize(bounds.size.x * bounds.size.y * 2)
	var index: int = 0
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			mask[index] = 255 if game_session.is_revealed(x, y) else 0
			mask[index + 1] = 255 if game_session.is_visible(x, y) else 0
			index += 2
	if _fog_texture == null or _fog_mask_size != bounds.size or _fog_mask != mask:
		var image: Image = Image.create_from_data(bounds.size.x, bounds.size.y, false, Image.FORMAT_RG8, mask)
		if _fog_texture == null or _fog_mask_size != bounds.size:
			_fog_texture = ImageTexture.create_from_image(image)
			_fog_material.set_shader_parameter("fog_mask", _fog_texture)
			_fog_material.set_shader_parameter("mask_size", Vector2(bounds.size))
		else:
			_fog_texture.update(image)
		_fog_mask = mask
		_fog_mask_size = bounds.size
	_fog_layer.position = camera_offset + Vector2(cells.position) * TILE_SIZE * zoom
	_fog_layer.size = Vector2(cells.size) * TILE_SIZE * zoom
	_fog_layer.show()


func _draw_cell(x: int, y: int, stairs_up_cell: Vector2i) -> void:
	var rect := Rect2(float(x) * TILE_SIZE, float(y) * TILE_SIZE, TILE_SIZE, TILE_SIZE)
	var has_seen := mode != "play" or game_session == null or game_session.is_revealed(x, y)
	if not has_seen:
		draw_rect(rect, FOG_COLOR)
		return
	var is_wall := (game_session.visible_terrain(Vector2i(x, y)) if mode == "play" and game_session != null else map_data.get_terrain(x, y)) == "wall"
	var floor_atlas := FloorTiles.atlas_for_cell(map_data, Vector2i(x, y))
	var floor_region: Rect2i = FloorTiles.texture_region(map_data, Vector2i(x, y), floor_atlas)
	draw_texture_rect_region(floor_atlas.texture, rect, Rect2(floor_region))
	if is_wall and not _sliding_changes.has(Vector2i(x, y)):
		var overrides: Dictionary = {}
		if mode == "play" and game_session != null:
			for direction in WallTiles.SIDES:
				var neighbor: Vector2i = Vector2i(x, y) + direction
				if game_session.is_concealed_wall(neighbor):
					overrides[neighbor] = "wall"
		var wall_atlas := WallTiles.atlas_for_cell(map_data, Vector2i(x, y))
		var source: Rect2i = WallTiles.texture_region(map_data, Vector2i(x, y), overrides, wall_atlas)
		draw_texture_rect_region(wall_atlas.texture, rect, Rect2(source))
	# Полупрозрачный слой анализа виден только автору, не игроку.
	if mode == "edit" and not reachability_result.is_empty() and not is_wall:
		var position := Vector2i(x, y)
		var certain: Dictionary = reachability_result.get("reachable", {})
		var possible: Dictionary = reachability_result.get("possible", {})
		if certain.has(position):
			draw_rect(rect, Color(0.22, 0.78, 0.41, 0.27))
		elif possible.has(position):
			draw_rect(rect, Color(0.24, 0.65, 0.95, 0.30))
		else:
			draw_rect(rect, Color(0.85, 0.25, 0.35, 0.24))
	if mode == "play" and game_session != null and game_session.is_concealed_wall(Vector2i(x, y)):
		return
	var entities_here: Array = game_session.entities_at(x, y) if mode == "play" and game_session != null else map_data.entities_at(x, y)
	var has_hidden_entity := false
	var visible_floor_trap: Dictionary = {}
	var drawable_entities: int = 0
	var fallen: Array[Dictionary] = []
	for entity in entities_here:
		if mode == "play" and game_session != null and game_session.is_entity_removed(entity):
			continue
		var kind := str(entity["type"])
		if mode == "play" and (game_session.is_entity_hidden_from_hero(entity) if game_session != null else DungeonMap.is_entity_hidden(entity)):
			continue
		if mode == "play" and kind in ["player_spawn", "trigger", "message"]:
			continue
		drawable_entities += 1
		var origin := Vector2(x, y) * TILE_SIZE
		if kind == "ground_loot" and entity.has("hero_id"):
			fallen.append(entity)
			continue
		if kind == "chest" and ((mode == "play" and game_session != null and game_session.is_chest_open(entity) and not _deferred_chest_visuals.has(str(entity["id"]))) or (not DungeonMap.chest_is_random(entity) and DungeonMap.chest_contents(entity).is_empty())):
			_draw_open_chest(origin, entity)
		elif kind == "monster":
			if mode == "play":
				continue
			_draw_monster_icon(entity, Rect2(origin, Vector2.ONE * TILE_SIZE))
		elif kind == "trap" or (mode == "play" and kind == SlidingPlates.TRIGGER):
			_draw_trap(origin, entity, mode == "play" and game_session != null and game_session.is_trap_disarmed(entity))
			if mode == "play" and game_session != null and not game_session.is_trap_disarmed(entity):
				visible_floor_trap = entity
		elif kind == "portal_local":
			var portal_color: String = str(entity.get("properties", {}).get("color", ""))
			var portal_texture: Texture2D = _local_portal_textures.get(portal_color)
			if portal_texture != null:
				draw_texture_rect(portal_texture, Rect2(origin, Vector2.ONE * TILE_SIZE), false)
		else:
			_draw_entity(kind, origin, entity)
			if kind == "door":
				if LockCatalog.required_key(entity) != LockCatalog.UNLOCKED:
					_draw_door_lock(origin, LockCatalog.required_key(entity))
				if mode in ["edit", "preview"] or (game_session != null and game_session.is_door_trap_visible(entity)):
					_draw_door_trap_marker(origin, entity)
		if mode in ["edit", "preview"] and DungeonMap.is_entity_hidden(entity):
			has_hidden_entity = true
	if drawable_entities > 1 and not visible_floor_trap.is_empty():
		_draw_triggered_trap_marker(rect.position, visible_floor_trap)
	if Vector2i(x, y) == stairs_up_cell:
		if _stairs_up_texture != null:
			draw_texture_rect(_stairs_up_texture, rect, false)
	if has_hidden_entity:
		_draw_hidden_marker(rect.position)
	if not fallen.is_empty():
		var extent: float = TILE_SIZE * (0.72 if drawable_entities > fallen.size() or Vector2i(x, y) == stairs_up_cell else 1.0)
		var columns := ceili(sqrt(float(fallen.size())))
		var icon_size := extent / columns
		var start := rect.end - Vector2.ONE * extent
		for index in range(fallen.size()):
			var offset := Vector2(index % columns, floori(float(index) / columns)) * icon_size
			_draw_fallen_icon(Rect2(start + offset, Vector2.ONE * icon_size), fallen[index])


func _draw_fallen_icon(rect: Rect2, entity: Dictionary) -> void:
	var definition := HeroCatalog.get_hero(str(entity["hero_id"]))
	var icon := definition.map_icon if definition.map_icon != null else definition.portrait
	if icon != null:
		draw_texture_rect(icon, rect, false, Color(0.48, 0.48, 0.48))
	var cross := rect.grow(-rect.size.x * 0.12)
	var width := maxf(1.0, rect.size.x * 0.052)
	draw_line(cross.position, cross.end, Color("#a44b43"), width, true)
	draw_line(Vector2(cross.position.x, cross.end.y), Vector2(cross.end.x, cross.position.y), Color("#a44b43"), width, true)


func _chest_texture(entity: Dictionary = {}) -> Texture2D:
	var source := DungeonRewardSourceCatalog.definition(DungeonMap.chest_variant(entity))
	return source.icon if source != null and source.icon != null else CHEST_TEXTURE


func _draw_hidden_marker(origin: Vector2) -> void:
	var marker := Rect2(origin + Vector2(2, 2), Vector2.ONE * 18.0)
	draw_rect(marker, Color("#20202b"))
	draw_texture_rect(HIDDEN_MARKER, marker, false)


## Цветной знак замка виден при редактировании и при прохождении.
func _draw_door_lock(origin: Vector2, lock_id: String) -> void:
	var tint: Color = LockCatalog.color(lock_id)
	draw_rect(Rect2(origin + Vector2(19, 21), Vector2(11, 14)), Color("#1a1b22"))
	draw_arc(origin + Vector2(24.5, 22.5), 4.0, PI, TAU, 10, tint, 2.8)
	draw_rect(Rect2(origin + Vector2(20.5, 25), Vector2(8, 8)), tint)
	draw_circle(origin + Vector2(24.5, 28), 1.3, Color("#24202b"))


func _draw_door_trap_marker(origin: Vector2, door: Dictionary) -> void:
	var attachment: Variant = door.get("properties", {}).get("trap", {})
	if not attachment is Dictionary:
		return
	var icon: Texture2D = _door_trap_icons.get(str(attachment.get("trap_id", "")))
	if icon == null:
		return
	var rect := Rect2(origin + Vector2(1, 1), Vector2(22, 22))
	draw_rect(rect.grow(1), Color("#111b28"))
	var inactive: bool = mode == "play" and game_session != null and game_session.is_trap_disarmed(door)
	draw_texture_rect(icon, rect, false, Color(0.58, 0.63, 0.70, 0.72) if inactive else Color.WHITE)


func _draw_player(origin: Vector2) -> void:
	if is_instance_valid(_player_rig_viewport):
		draw_texture_rect(_player_rig_viewport.get_texture(), Rect2(origin, Vector2.ONE * TILE_SIZE), false, _player_flash_color)
		return
	var frame: Texture2D = _player_animation.texture()
	if frame != null:
		if _player_animation.mirrored:
			draw_set_transform(camera_offset + (origin + Vector2(TILE_SIZE, 0.0)) * zoom, 0.0, Vector2(-zoom, zoom))
			draw_texture_rect(frame, Rect2(Vector2.ZERO, Vector2.ONE * TILE_SIZE), false, _player_flash_color)
			draw_set_transform(camera_offset, 0.0, Vector2.ONE * zoom)
		else:
			draw_texture_rect(frame, Rect2(origin, Vector2.ONE * TILE_SIZE), false, _player_flash_color)
		return
	var representative := game_session.map_party_representative() if game_session != null else null
	var icon: Texture2D = representative.definition.map_icon if representative != null and representative.definition != null else null
	if icon != null:
		draw_texture_rect(icon, Rect2(origin, Vector2.ONE * TILE_SIZE), false, _player_flash_color)
		return
	var center := origin + Vector2.ONE * (TILE_SIZE / 2.0)
	draw_circle(center + Vector2(0, -9), 8.0, Color("#f9fff4") * _player_flash_color)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-14, 17), center + Vector2(-10, 0), center + Vector2(0, -1), center + Vector2(10, 0), center + Vector2(14, 17)]), Color("#8af0c1") * _player_flash_color)
	draw_rect(Rect2(center + Vector2(-5, 3), Vector2(10, 10)), Color("#1e7463") * _player_flash_color)
	draw_circle(center + Vector2(14, -12), 4.0, Color("#e8c58a"))


func _draw_edge_traps(bounds: Rect2i) -> void:
	for entity: Dictionary in map_data.edge_traps():
		var a := Vector2i(entity.x, entity.y)
		var b := DungeonMap.edge_other(entity)
		if not bounds.has_point(a) and not bounds.has_point(b):
			continue
		var inactive := false
		if mode == "play" and game_session != null:
			if game_session.is_entity_hidden_from_hero(entity) or (not game_session.is_revealed(a.x, a.y) and not game_session.is_revealed(b.x, b.y)):
				continue
			inactive = game_session.is_trap_disarmed(entity)
		var tint := Color("#87919b") if inactive else Color("#e9b46b")
		if mode == "edit" and not map_data.edge_trap_error(a, b, str(entity.id)).is_empty():
			tint = Color("#e65d73")
		_draw_edge_marker(DungeonMap.edge_key(a, b), tint, _trap_icon(entity), inactive)
	if mode == "edit" and _settings_tool_kind() == "edge_trap" and _hovered_edge.z >= 0:
		var a := Vector2i(_hovered_edge.x, _hovered_edge.y)
		var b := a + DungeonMap.edge_direction(DungeonMap.edge_axis(_hovered_edge))
		if map_data.contains(a.x, a.y) and map_data.contains(b.x, b.y):
			_draw_edge_marker(_hovered_edge, Color("#79deae") if map_data.edge_trap_error(a, b).is_empty() else Color("#e65d73"), null, false)


func _draw_edge_marker(key: Vector3i, tint: Color, icon: Texture2D, inactive: bool) -> void:
	var direction := Vector2(DungeonMap.edge_direction(DungeonMap.edge_axis(key)))
	var center := (Vector2(key.x, key.y) + Vector2.ONE * 0.5 + direction * 0.5) * TILE_SIZE
	var tangent := Vector2(-direction.y, direction.x) * TILE_SIZE * 0.42
	draw_line(center - tangent, center + tangent, Color("#15171a"), 7.0, true)
	draw_line(center - tangent, center + tangent, tint, 3.0, true)
	if icon != null:
		var extent: float = TILE_SIZE * 0.48
		draw_texture_rect(icon, Rect2(center - Vector2.ONE * extent * 0.5, Vector2.ONE * extent), false, Color(0.65, 0.65, 0.65, 0.8) if inactive else Color.WHITE)


func _trap_icon(entity: Dictionary) -> Texture2D:
	var trap_id := DungeonMap.trap_id(entity)
	return _trap_icons.get(trap_id, _trap_icons.get(TrapCatalog.DEFAULT_TRAP_ID))


func _draw_triggered_trap_marker(origin: Vector2, entity: Dictionary) -> void:
	var icon := _trap_icon(entity)
	if icon == null:
		return
	var badge := Rect2(origin + Vector2(28, -3), Vector2(23, 23))
	draw_rect(badge.grow(1.0), Color("#eeb978"))
	draw_texture_rect(icon, badge, false)


func _draw_trap(origin: Vector2, entity: Dictionary, disarmed: bool) -> void:
	var icon := _trap_icon(entity)
	if icon == null:
		_draw_entity("trigger", origin)
		return
	var modulate := Color(1, 1, 1, 1)
	if disarmed:
		modulate = Color(0.58, 0.63, 0.70, 0.72)
	draw_texture_rect(icon, Rect2(origin, Vector2.ONE * TILE_SIZE), false, modulate)
	if disarmed:
		var overlay := Rect2(origin + Vector2(4, 4), Vector2(40, 40))
		draw_rect(overlay, Color(0.05, 0.08, 0.12, 0.22))
		draw_line(overlay.position + Vector2(6, 34), overlay.position + Vector2(34, 6), Color("#9fb2c8"), 2.2)
		draw_line(overlay.position + Vector2(8, 36), overlay.position + Vector2(36, 8), Color("#1d2631"), 1.0)
		if entity.get("type") == SlidingPlates.TRIGGER and game_session != null and game_session.trap_state(entity) == "controlled":
			draw_rect(overlay, Color("#62e0aa"), false, 2.0)


func _draw_open_chest(origin: Vector2, entity: Dictionary = {}) -> void:
	draw_texture_rect(_chest_texture(entity), Rect2(origin, Vector2.ONE * TILE_SIZE), false, Color(0.48, 0.48, 0.48, 0.8))


func _draw_entity(kind: String, origin: Vector2, entity: Dictionary = {}) -> void:
	var center := origin + Vector2.ONE * (TILE_SIZE / 2.0)
	match kind:
		"door":
			draw_rect(Rect2(origin + Vector2(11, 5), Vector2(26, 38)), Color("#42291d"))
			draw_rect(Rect2(origin + Vector2(14, 7), Vector2(20, 34)), Color("#b77a3c"))
			draw_line(origin + Vector2(24, 8), origin + Vector2(24, 40), Color("#714222"), 2.0)
			draw_circle(origin + Vector2(30, 26), 2.6, Color("#f3d380"))
		"ground_loot":
			_draw_entity("chest", origin)
			draw_circle(origin + Vector2(37, 12), 5, Color("#e8c58a"))
		"merchant":
			draw_texture_rect(MERCHANT_TEXTURE, Rect2(origin, Vector2.ONE * TILE_SIZE), false)
		"chest":
			draw_texture_rect(_chest_texture(entity), Rect2(origin, Vector2.ONE * TILE_SIZE), false)
		"portal":
			if _portal_texture != null:
				draw_texture_rect(_portal_texture, Rect2(origin, Vector2.ONE * TILE_SIZE), false)
		EnergySourceCatalog.ENTITY_TYPE:
			var settings := EnergySourceCatalog.settings(entity.get("properties", {}))
			if not settings.is_empty():
				var profile := EnergySourceCatalog.definition(settings["profile_id"])
				var depleted: bool = game_session.energy_source_remaining(entity) == 0 if mode == "play" and game_session != null else settings["initially_depleted"]
				var tint := Color(0.55, 0.55, 0.55) if depleted else Color.WHITE
				if profile.icon != null:
					draw_texture_rect(profile.icon, Rect2(origin, Vector2.ONE * TILE_SIZE), false, tint)
		"stairs_down":
			draw_texture_rect(STAIRS_DOWN_TEXTURE, Rect2(origin, Vector2.ONE * TILE_SIZE), false)
		"key":
			draw_circle(origin + Vector2(18, 15), 7.0, Color("#ffe096"), false, 4.0)
			draw_line(origin + Vector2(22, 20), origin + Vector2(35, 35), Color("#f3ca68"), 5.0)
			draw_line(origin + Vector2(30, 30), origin + Vector2(35, 26), Color("#f3ca68"), 4.0)
		"gold":
			# Монеты рисуются прямо на карте без рамки кнопки палитры.
			draw_circle(origin + Vector2(17, 29), 10.0, Color("#b97e32"))
			draw_circle(origin + Vector2(17, 26), 10.0, Color("#f0c15f"))
			draw_circle(origin + Vector2(28, 29), 10.0, Color("#a66c27"))
			draw_circle(origin + Vector2(28, 26), 10.0, Color("#efb94f"))
			draw_circle(origin + Vector2(24, 18), 11.0, Color("#df9d39"))
			draw_circle(origin + Vector2(24, 16), 11.0, Color("#ffd578"))
			draw_circle(origin + Vector2(24, 16), 7.0, Color("#dba246"), false, 2.0)
		"potion":
			draw_rect(Rect2(origin + Vector2(20, 7), Vector2(8, 10)), Color("#c7b7a2"))
			draw_rect(Rect2(origin + Vector2(13, 18), Vector2(22, 22)), Color("#94c9cc"))
			draw_rect(Rect2(origin + Vector2(15, 24), Vector2(18, 14)), Color("#8a64d1"))
			draw_rect(Rect2(origin + Vector2(18, 10), Vector2(12, 4)), Color("#d8bf89"))
		"message":
			# Маркер заметен в редакторе, но не перекрывает дверь и предметы.
			draw_rect(Rect2(origin + Vector2(29, 3), Vector2(16, 13)), Color("#ffdd93"))
			draw_rect(Rect2(origin + Vector2(31, 5), Vector2(12, 9)), Color("#47352b"))
			draw_colored_polygon(PackedVector2Array([origin + Vector2(32, 16), origin + Vector2(36, 16), origin + Vector2(32, 20)]), Color("#ffdd93"))
		SlidingPlates.TRIGGER:
			if _sliding_plates_marker == null:
				_sliding_plates_marker = FramedIcon.compose(SlidingPlates.TRIGGER_PLATE_ART)
			draw_texture_rect(_sliding_plates_marker, Rect2(origin, Vector2.ONE * TILE_SIZE), false)
		"trigger":
			draw_circle(center, 16.0, Color("#c8a4f2"), false, 2.5)
			draw_circle(center, 7.0, Color("#a47acf"), false, 2.0)
			draw_line(center + Vector2(-21, 0), center + Vector2(21, 0), Color("#b08cda"), 1.5)
			draw_line(center + Vector2(0, -21), center + Vector2(0, 21), Color("#b08cda"), 1.5)
		"player_spawn":
			draw_circle(center + Vector2(0, -9), 8.0, Color("#d5f5d4"))
			draw_colored_polygon(PackedVector2Array([center + Vector2(-14, 17), center + Vector2(-10, 0), center + Vector2(0, -1), center + Vector2(10, 0), center + Vector2(14, 17)]), Color("#62e0aa"))
			draw_rect(Rect2(center + Vector2(-5, 3), Vector2(10, 10)), Color("#1e7463"))


func _screen_to_cell(point: Vector2) -> Vector2i:
	var world := (point - camera_offset) / zoom
	return Vector2i(floori(world.x / TILE_SIZE), floori(world.y / TILE_SIZE))


func _screen_to_edge(point: Vector2, max_distance: float = 0.5) -> Vector3i:
	var world := (point - camera_offset) / (zoom * TILE_SIZE)
	var cell := Vector2i(floori(world.x), floori(world.y))
	var local := world - Vector2(cell)
	var dx := minf(local.x, 1.0 - local.x)
	var dy := minf(local.y, 1.0 - local.y)
	if minf(dx, dy) > max_distance:
		return Vector3i(-1, -1, -1)
	var direction := (Vector2i.LEFT if local.x < 0.5 else Vector2i.RIGHT) if dx <= dy else (Vector2i.UP if local.y < 0.5 else Vector2i.DOWN)
	return DungeonMap.edge_key(cell, cell + direction)


func _edge_at_point(point: Vector2, max_distance: float = 0.25) -> Dictionary:
	var key := _screen_to_edge(point, max_distance)
	if key.z < 0:
		return {}
	var a := Vector2i(key.x, key.y)
	return map_data.edge_trap_between(a, a + DungeonMap.edge_direction(DungeonMap.edge_axis(key)))


func _update_hover(point: Vector2) -> void:
	if mode == "edit" and selected_tool.begins_with("trap:") and _settings_tool_kind() == "edge_trap":
		var edge := _screen_to_edge(point)
		if edge != _hovered_edge:
			_hovered_edge = edge
			queue_redraw()
	var cell := _screen_to_cell(point)
	if map_data == null or not map_data.contains(cell.x, cell.y):
		cell = Vector2i(-1, -1)
	if cell != _hovered:
		_hovered = cell
		hover_changed.emit(cell)
		if mode == "edit" and selected_tool != "hand":
			queue_redraw()


## Краткая история операций: запоминаем только содержимое карты, не камеру.
func capture_edit_state() -> Dictionary:
	return {"terrain": map_data.terrain.duplicate(true), "entities": map_data.entities.duplicate(true), "monster_no_wander_cells": map_data.monster_no_wander_cells(), "terrain_styles": map_data.terrain_styles()}


func restore_edit_state(state: Dictionary) -> void:
	if mode != "edit" or map_data == null:
		return
	_stroke_before.clear()
	cancel_move_selection()
	map_data.terrain = state["terrain"].duplicate(true)
	map_data.entities = state["entities"].duplicate(true)
	map_data.restore_monster_no_wander_cells(state.get("monster_no_wander_cells", []))
	map_data.restore_terrain_styles(state.get("terrain_styles", []))
	queue_redraw()


func _begin_edit_stroke() -> void:
	if mode == "edit" and selected_tool != "hand" and map_data != null and _stroke_before.is_empty():
		_stroke_before = capture_edit_state()
		_stroke_erased_plate_marks.clear()


func has_edit_stroke() -> bool:
	return not _stroke_before.is_empty()


func finish_edit_stroke() -> void:
	if _stroke_before.is_empty():
		return
	var before := _stroke_before
	_stroke_before = {}
	var after := capture_edit_state()
	if before != after:
		edit_action_committed.emit(before, after)


func has_move_selection() -> bool:
	return not _moving_kind.is_empty()


func cancel_move_selection() -> void:
	if _moving_kind.is_empty():
		return
	_moving_kind = ""
	_moving_id = ""
	_moving_from = Vector2i(-1, -1)
	move_selection_changed.emit("")
	queue_redraw()


func _select_at(cell: Vector2i) -> void:
	var entities := map_data.entities_at(cell.x, cell.y)
	_moving_from = cell
	if not entities.is_empty():
		# Двойной тап по двери с посланием должен переносить дверь, а не маркер.
		var selected: Dictionary = entities.back()
		for i in range(entities.size() - 1, -1, -1):
			if str(entities[i].get("type", "")) != "message":
				selected = entities[i]
				break
		_moving_kind = str(selected["type"])
		_moving_id = str(selected["id"])
	elif map_data.get_terrain(cell.x, cell.y) == "wall":
		_moving_kind = "wall"
		_moving_id = ""
	else:
		return
	move_selection_changed.emit(_moving_kind)
	queue_redraw()


func _hand_tap(point: Vector2, is_double: bool) -> void:
	if mode != "edit" or selected_tool != "hand" or map_data == null:
		return
	var cell := _screen_to_cell(point)
	if not map_data.contains(cell.x, cell.y):
		return
	var now := Time.get_ticks_msec()
	if has_move_selection():
		if cell == _moving_from:
			_cancelled_tap_time = now
			_cancelled_tap_cell = cell
			cancel_move_selection()
			return
		if _moving_kind == "trap":
			for entity in map_data.entities_at(_moving_from.x, _moving_from.y):
				if str(entity.get("id", "")) != _moving_id:
					continue
				var trap: TrapDefinition = TrapCatalog.from_entity(entity)
				if trap != null:
					var error: String = map_data.trap_placement_error(trap, cell)
					if not error.is_empty():
						placement_rejected.emit(error)
						return
		var before := capture_edit_state()
		if map_data.move_existing(_moving_kind, _moving_id, _moving_from, cell):
			_cancelled_tap_time = now
			_cancelled_tap_cell = cell
			cancel_move_selection()
			map_edited.emit()
			edit_action_committed.emit(before, capture_edit_state())
			queue_redraw()
		else:
			move_failed.emit()
		return
	if is_double and not (cell == _cancelled_tap_cell and now - _cancelled_tap_time <= DOUBLE_TAP_MS):
		_select_at(cell)


## В режиме «Рука» выбираем верхний на клетке редактируемый объект.
func _configurable_at_point(point: Vector2) -> Dictionary:
	if map_data != null and (selected_tool == "hand" or _settings_tool_kind() == "edge_trap"):
		var entity := _edge_at_point(point, 0.5 if _settings_tool_kind() == "edge_trap" else 0.25)
		if not entity.is_empty():
			return entity
	return _configurable_at(_screen_to_cell(point))


func _configurable_at(cell: Vector2i) -> Dictionary:
	if map_data == null or not map_data.contains(cell.x, cell.y):
		return {}
	var entities := map_data.entities_at(cell.x, cell.y)
	var message_entity: Dictionary = {}
	for i in range(entities.size() - 1, -1, -1):
		var entity: Dictionary = entities[i]
		var kind := str(entity.get("type", ""))
		if kind == "message" and selected_tool == "hand":
			message_entity = entity
			continue
		if kind == "player_spawn" and developer_interaction_enabled and selected_tool == "hand":
			return entity
		if kind in ["chest", "trigger", "message", "monster", "door", "stairs_down", "portal", "trap", EnergySourceCatalog.ENTITY_TYPE] and (selected_tool == "hand" or kind == _settings_tool_kind()):
			return entity
	return message_entity


func _selected_tool_has_properties() -> bool:
	return _settings_tool_kind() in ["chest", "trigger", "door", "stairs_down", "portal", "monster", "trap", "edge_trap", EnergySourceCatalog.ENTITY_TYPE]


func _settings_tool_kind() -> String:
	if selected_tool.begins_with("monster:"):
		return "monster"
	if selected_tool.begins_with("chest:"):
		return "chest"
	if selected_tool.begins_with("trap:"):
		var definition: TrapDefinition = TrapCatalog.get_trap(selected_tool.trim_prefix("trap:"))
		return "edge_trap" if definition.can_attach_to("edge") else ("trap" if definition.can_attach_to("floor") else "")
	return selected_tool


func _cancel_pending_settings_tap() -> void:
	_pending_settings_id = ""
	_pending_settings_kind = ""
	if _settings_tap_timer != null:
		_settings_tap_timer.stop()


func _on_settings_tap_timeout() -> void:
	if mode == "edit" and selected_tool == "hand" and not _pending_settings_id.is_empty() and not has_move_selection():
		configurable_entity_tapped.emit(_pending_settings_kind, _pending_settings_id)
	_pending_settings_id = ""
	_pending_settings_kind = ""


func _remember_touch_tap(point: Vector2) -> void:
	var now := Time.get_ticks_msec()
	var cell := _screen_to_cell(point)
	var double_tap: bool = cell == _last_tap_cell and now - _last_tap_time <= DOUBLE_TAP_MS
	_cancel_pending_settings_tap()
	if not double_tap and not has_move_selection():
		var editable := _configurable_at_point(point)
		if not editable.is_empty():
			_pending_settings_id = str(editable["id"])
			_pending_settings_kind = str(editable["type"])
			_settings_tap_timer.start()
		else:
			_hand_tap(point, false)
	else:
		_hand_tap(point, double_tap)
	_last_tap_time = now
	_last_tap_cell = cell


func _request_message_at(point: Vector2) -> void:
	if mode != "edit" or selected_tool != "message" or map_data == null:
		return
	var cell := _screen_to_cell(point)
	if map_data.contains(cell.x, cell.y) and map_data.get_terrain(cell.x, cell.y) == "floor":
		message_cell_tapped.emit(cell)


func _edit_at(point: Vector2, erase: bool) -> void:
	if mode != "edit" or selected_tool in ["hand", "message"] or map_data == null:
		return
	var cell := _screen_to_cell(point)
	if not map_data.contains(cell.x, cell.y):
		return
	_begin_edit_stroke()
	var modified := false
	var edge_tool := _settings_tool_kind() == "edge_trap"
	if edge_tool or erase or selected_tool == "erase":
		var key := _screen_to_edge(point, 0.5 if edge_tool else 0.25)
		if key.z >= 0:
			var a := Vector2i(key.x, key.y)
			var b := a + DungeonMap.edge_direction(DungeonMap.edge_axis(key))
			if erase or selected_tool == "erase":
				modified = map_data.erase_edge_trap(a, b)
			elif map_data.edge_trap_between(a, b).is_empty():
				var error := map_data.edge_trap_error(a, b)
				if not error.is_empty():
					placement_rejected.emit(error)
				else:
					modified = map_data.place_edge_trap(selected_tool.trim_prefix("trap:"), a, b)
		if modified or edge_tool:
			if modified:
				queue_redraw()
				map_edited.emit()
			return
	if selected_tool in [MONSTER_NO_WANDER_TOOL, MONSTER_WANDER_ERASE_TOOL]:
		modified = map_data.set_monster_wander_forbidden(cell, selected_tool == MONSTER_NO_WANDER_TOOL and not erase)
	elif erase or selected_tool == "erase":
		if _stroke_erased_plate_marks.has(cell):
			return
		if map_data.erase_sliding_plates_mark(cell):
			_stroke_erased_plate_marks[cell] = true
			modified = true
		else:
			modified = map_data.erase_at(cell.x, cell.y)
	elif selected_tool == SlidingPlates.TRIGGER:
		var error: String = map_data.sliding_plates_trigger_error(cell)
		if error.is_empty() and sliding_plates_scope_error.is_valid():
			error = str(sliding_plates_scope_error.call())
		if not error.is_empty():
			placement_rejected.emit(error)
			return
		modified = map_data.place_entity(SlidingPlates.TRIGGER, cell.x, cell.y)
	elif selected_tool == SlidingPlates.WALLS_TOOL:
		var error: String = map_data.cycle_sliding_plates_mark(cell)
		if not error.is_empty():
			placement_rejected.emit(error)
			return
		modified = true
	elif map_data.sliding_plates_reserves(cell):
		placement_rejected.emit(SlidingPlates.MARK_RESERVED_ERROR)
		return
	elif selected_tool in ["floor", "wall"]:
		modified = map_data.set_terrain(cell.x, cell.y, selected_tool, terrain_brush_style(selected_tool))
	elif selected_tool == "merchant":
		if map_data.find_entity_position("merchant") != Vector2i(-1, -1):
			placement_rejected.emit("На карте уже есть торговец")
			return
		modified = map_data.place_entity("merchant", cell.x, cell.y)
	elif selected_tool == "chest":
		modified = map_data.place_entity("chest", cell.x, cell.y)
	elif selected_tool.begins_with("chest:"):
		modified = map_data.place_entity("chest", cell.x, cell.y, {"variant": selected_tool.trim_prefix("chest:")})
	elif selected_tool.begins_with("monster:"):
		var monster_id: String = selected_tool.trim_prefix("monster:")
		if MonsterCatalog.has(monster_id):
			modified = map_data.place_entity("monster", cell.x, cell.y, {"monster_id": monster_id})
	elif selected_tool.begins_with("portal_local:"):
		var color_id: String = selected_tool.trim_prefix("portal_local:")
		modified = map_data.place_entity("portal_local", cell.x, cell.y, {"color": color_id})
	elif selected_tool.begins_with("trap:"):
		var trap_id: String = selected_tool.trim_prefix("trap:")
		if TrapCatalog.has(trap_id):
			var trap: TrapDefinition = TrapCatalog.get_trap(trap_id)
			if trap.can_attach_to("door"):
				for entity in map_data.entities_at(cell.x, cell.y):
					if str(entity.get("type", "")) == "door":
						modified = map_data.attach_door_trap(str(entity["id"]), trap_id)
						break
			elif trap.can_attach_to("floor"):
				var error: String = map_data.trap_placement_error(trap, cell)
				if not error.is_empty():
					placement_rejected.emit(error)
					return
				modified = map_data.place_entity("trap", cell.x, cell.y, {"trap_id": trap_id})
	elif selected_tool not in ["key", "potion", "gold"]:
		# Подбираемые вещи появляются только через источники добычи (пока сундуки).
		modified = map_data.place_entity(selected_tool, cell.x, cell.y)
	if modified:
		queue_redraw()
		map_edited.emit()


func _request_play_object_at(point: Vector2) -> void:
	if mode != "play" or game_session == null:
		return
	var cell: Vector2i = _screen_to_cell(point)
	if not game_session.is_visible(cell.x, cell.y):
		return
	var container: Dictionary = game_session.ground_container_at(cell)
	if not container.is_empty():
		ground_loot_tapped.emit(str(container["id"]))
		return
	for entity in game_session.entities_at(cell.x, cell.y):
		if entity.get("type") == EnergySourceCatalog.ENTITY_TYPE:
			energy_source_tapped.emit(str(entity["id"]))
			return


func _preview_gui_input(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		accept_event()
	else:
		return
	if map_data == null or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton:
		if not _touch_positions.is_empty():
			return
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(event.position, ZOOM_STEP)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(event.position, 1.0 / ZOOM_STEP)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed and not event.canceled:
				_preview_mouse_button = event.button_index
			elif event.button_index == _preview_mouse_button:
				_preview_mouse_button = MOUSE_BUTTON_NONE
	elif event is InputEventMouseMotion:
		if _preview_mouse_button != MOUSE_BUTTON_NONE and _touch_positions.is_empty():
			camera_offset += event.relative
			queue_redraw()
	elif event is InputEventScreenTouch:
		_preview_mouse_button = MOUSE_BUTTON_NONE
		if event.pressed and not event.canceled:
			_touch_positions[event.index] = event.position
		else:
			_touch_positions.erase(event.index)
	elif event is InputEventScreenDrag and _touch_positions.has(event.index):
		var old_point: Vector2 = _touch_positions[event.index]
		var old_positions := _touch_positions.values()
		_touch_positions[event.index] = event.position
		if _touch_positions.size() == 1:
			camera_offset += event.position - old_point
		elif _touch_positions.size() >= 2:
			var new_positions := _touch_positions.values()
			var old_a: Vector2 = old_positions[0]
			var old_b: Vector2 = old_positions[1]
			var new_a: Vector2 = new_positions[0]
			var new_b: Vector2 = new_positions[1]
			var old_center := (old_a + old_b) * 0.5
			var new_center := (new_a + new_b) * 0.5
			var old_distance := old_a.distance_to(old_b)
			if old_distance > 20.0:
				zoom_at(old_center, new_a.distance_to(new_b) / old_distance)
			camera_offset += new_center - old_center
		queue_redraw()


func _can_zoom_without_interrupting_pointer() -> bool:
	return not has_edit_stroke() and not _panning and _touch_positions.is_empty() and _preview_mouse_button == MOUSE_BUTTON_NONE


func handle_zoom_shortcut(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.alt_pressed or map_data == null or mode not in ["edit", "preview"]:
		return false
	var factor: float = 1.0
	if event.is_action_pressed(&"editor_zoom_in", true):
		factor = ZOOM_STEP
	elif event.is_action_pressed(&"editor_zoom_out", true):
		factor = 1.0 / ZOOM_STEP
	else:
		return false
	if _can_zoom_without_interrupting_pointer():
		zoom_at(size * 0.5, factor)
	return true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture and mode in ["edit", "preview"]:
		if map_data != null and _can_zoom_without_interrupting_pointer() and event.device != InputEvent.DEVICE_ID_EMULATION:
			zoom_at(event.position, event.factor)
		accept_event()
		return
	if mode == "preview":
		if handle_zoom_shortcut(event):
			accept_event()
			return
		_preview_gui_input(event)
		return
	if _trap_playback != null:
		accept_event()
		return
	if event is InputEventMouseButton:
		# На Android тач-событие дополнительно эмулирует мышь.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_update_hover(event.position)
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(event.position, ZOOM_STEP)
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(event.position, 1.0 / ZOOM_STEP)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = event.pressed if mode == "edit" else false
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if mode == "edit" and selected_tool == "message":
				if event.pressed:
					_mouse_down = event.position
				elif event.position.distance_to(_mouse_down) < TAP_MOVE_LIMIT:
					_request_message_at(event.position)
				accept_event()
			elif mode == "edit" and selected_tool == "hand":
				if event.pressed:
					_mouse_down = event.position
					_mouse_dragged = false
					_panning = true
				else:
					_panning = false
					if not _mouse_dragged:
						_remember_touch_tap(event.position)
				accept_event()
			elif mode == "edit" and (_panning or Input.is_key_pressed(KEY_SPACE)):
				_panning = event.pressed
				_painting = false
				accept_event()
			elif mode == "edit":
				_painting = event.pressed
				if event.pressed:
					_mouse_down = event.position
					_settings_tool_pressed_id = str(_configurable_at_point(event.position).get("id", "")) if _selected_tool_has_properties() else ""
					_begin_edit_stroke()
					_edit_at(event.position, false)
				else:
					finish_edit_stroke()
					if _selected_tool_has_properties() and not _settings_tool_pressed_id.is_empty() and event.position.distance_to(_mouse_down) < TAP_MOVE_LIMIT:
						configurable_entity_tapped.emit(_settings_tool_kind(), _settings_tool_pressed_id)
					_settings_tool_pressed_id = ""
				accept_event()
			elif mode == "play":
				if event.pressed:
					_mouse_down = event.position
					grab_focus()
				elif event.position.distance_to(_mouse_down) < TAP_MOVE_LIMIT:
					_request_play_object_at(event.position)
				accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if mode == "play":
				# В игре камера следует за героем; свободный обзор — в экране карты.
				_panning = false
			elif mode == "edit" and selected_tool != "hand":
				_erasing = event.pressed
				if event.pressed:
					_begin_edit_stroke()
					_edit_at(event.position, true)
				else:
					finish_edit_stroke()
			accept_event()
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _panning:
			if selected_tool == "hand" and mode == "edit":
				if event.position.distance_to(_mouse_down) > TAP_MOVE_LIMIT:
					_mouse_dragged = true
					_cancel_pending_settings_tap()
			camera_offset += event.relative
			queue_redraw()
		elif mode == "edit" and selected_tool != "hand" and (_erasing or (_painting and selected_tool not in [SlidingPlates.TRIGGER, SlidingPlates.WALLS_TOOL])):
			_edit_at(event.position, _erasing)
		_update_hover(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_positions[event.index] = event.position
			_touch_starts[event.index] = event.position
			if mode == "edit" and _selected_tool_has_properties() and _touch_positions.size() == 1:
				_settings_tool_pressed_id = str(_configurable_at_point(event.position).get("id", ""))
			if _touch_positions.size() >= 2:
				_touch_invalid_tap = true
				_settings_tool_pressed_id = ""
				_cancel_pending_settings_tap()
			if mode == "edit" and selected_tool not in ["hand", "message", SlidingPlates.WALLS_TOOL]:
				if _touch_positions.size() == 1 and not _touch_blocked:
					_begin_edit_stroke()
					_edit_at(event.position, false)
				else:
					_touch_blocked = true
		else:
			if not _touch_positions.has(event.index):
				accept_event()
				return
			var start_point: Vector2 = _touch_starts.get(event.index, event.position)
			var tap_valid: bool = not _touch_invalid_tap and event.position.distance_to(start_point) < TAP_MOVE_LIMIT
			_touch_positions.erase(event.index)
			_touch_starts.erase(event.index)
			if mode == "play" and tap_valid and _touch_positions.is_empty():
				_request_play_object_at(event.position)
			if mode == "edit" and selected_tool == "hand" and tap_valid:
				_remember_touch_tap(event.position)
			if mode == "edit" and selected_tool == "message" and tap_valid and _touch_positions.is_empty():
				_request_message_at(event.position)
			if mode == "edit" and selected_tool == SlidingPlates.WALLS_TOOL and tap_valid and not _touch_blocked and _touch_positions.is_empty():
				_edit_at(event.position, false)
			if mode == "edit" and _selected_tool_has_properties() and tap_valid and not _settings_tool_pressed_id.is_empty() and _touch_positions.is_empty():
				configurable_entity_tapped.emit(_settings_tool_kind(), _settings_tool_pressed_id)
			if _touch_positions.is_empty():
				_settings_tool_pressed_id = ""
				finish_edit_stroke()
				_touch_blocked = false
				_touch_invalid_tap = false
		_update_hover(event.position)
		accept_event()
	elif event is InputEventScreenDrag:
		if _touch_positions.has(event.index):
			var old_point: Vector2 = _touch_positions[event.index]
			var old_positions := _touch_positions.values()
			_touch_positions[event.index] = event.position
			if mode == "play":
				# Одним пальцем карту не сдвигаем. Два пальца меняют только масштаб.
				if _touch_positions.size() >= 2:
					var new_positions := _touch_positions.values()
					var old_a: Vector2 = old_positions[0]
					var old_b: Vector2 = old_positions[1]
					var new_a: Vector2 = new_positions[0]
					var new_b: Vector2 = new_positions[1]
					var old_distance := old_a.distance_to(old_b)
					if old_distance > 20.0:
						zoom_at(size * 0.5, new_a.distance_to(new_b) / old_distance)
			elif mode == "edit" and selected_tool == "hand":
				if _touch_positions.size() == 1:
					var touch_origin: Vector2 = _touch_starts.get(event.index, event.position)
					if event.position.distance_to(touch_origin) > TAP_MOVE_LIMIT:
						_cancel_pending_settings_tap()
					camera_offset += event.position - old_point
					queue_redraw()
				elif _touch_positions.size() >= 2:
					var new_positions := _touch_positions.values()
					var old_a: Vector2 = old_positions[0]
					var old_b: Vector2 = old_positions[1]
					var new_a: Vector2 = new_positions[0]
					var new_b: Vector2 = new_positions[1]
					var old_center := (old_a + old_b) * 0.5
					var new_center := (new_a + new_b) * 0.5
					var old_distance := old_a.distance_to(old_b)
					if old_distance > 20.0:
						zoom_at(old_center, new_a.distance_to(new_b) / old_distance)
					camera_offset += new_center - old_center
					queue_redraw()
			elif mode == "edit" and selected_tool not in ["message", SlidingPlates.TRIGGER, SlidingPlates.WALLS_TOOL] and not _touch_blocked and _touch_positions.size() == 1:
				_edit_at(event.position, false)
		_update_hover(event.position)
		accept_event()
