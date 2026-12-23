extends Node

@export var cycles := 100
@export var fixed_size := 8
@export var seed_value := 42
@export var difficulty_id := "quiet_descent"
@export var timeout_seconds := 600
@export var cancel_every := 10

var _report: FileAccess
var _phase := "idle"
var _frames: Array[float] = []
var _last_frame := 0
var _failed := false
var _folder: String
var _store: ProgressSaveStore


func _ready() -> void:
	call_deferred("_run")


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_frame > 0 and _phase != "idle":
		_frames.append((now - _last_frame) / 1000.0)
	_last_frame = now


func _options() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() % 2 != 0:
		return false
	for index in range(0, args.size(), 2):
		var value := args[index + 1]
		match args[index]:
			"--difficulty": difficulty_id = value
			"--cycles", "--size", "--seed", "--timeout", "--cancel-every":
				if not value.is_valid_int():
					return false
				match args[index]:
					"--cycles": cycles = int(value)
					"--size": fixed_size = int(value)
					"--seed": seed_value = int(value)
					"--timeout": timeout_seconds = int(value)
					"--cancel-every": cancel_every = int(value)
			_: return false
	return cycles > 0 and timeout_seconds > 0 and cancel_every >= 0 and (fixed_size == 0 or fixed_size >= 8 and fixed_size <= 64)


func _write(row: Dictionary) -> void:
	var line := JSON.stringify(row)
	print("STRESS ", line)
	if _report != null:
		_report.store_line(line)
		_report.flush()


func _fail(message: String) -> void:
	if not _failed:
		_failed = true
		_write({"type": "error", "phase": _phase, "message": message})
		get_tree().quit(1)


func _begin(phase: String) -> int:
	_phase = phase
	_frames.clear()
	_last_frame = Time.get_ticks_usec()
	return _last_frame


func _end(start: int) -> Dictionary:
	var elapsed := (Time.get_ticks_usec() - start) / 1000.0
	# Include the interval between the last frame and synchronous phase completion.
	if _last_frame > 0:
		_frames.append((Time.get_ticks_usec() - _last_frame) / 1000.0)
	_frames.sort()
	var result := {"elapsed_ms": elapsed, "frames": _frames.size(),
		"p95_frame_ms": _frames[mini(_frames.size() - 1, ceili(_frames.size() * 0.95) - 1)],
		"max_frame_ms": _frames.back(), "mean_fps": float(maxi(0, _frames.size() - 1)) * 1000.0 / maxf(elapsed, 0.001)}
	_phase = "idle"
	return result


func _until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_seconds * 1000
	while not predicate.call():
		if Time.get_ticks_msec() >= deadline:
			_fail("Timeout: " + _phase)
			return false
		await get_tree().process_frame
	return true


func _audio_count(node: Node) -> int:
	var count := int(node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D)
	for child in node.get_children():
		count += _audio_count(child)
	return count


func _memory() -> Dictionary:
	return {"static_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"static_peak_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"video_bytes": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"audio_players": _audio_count(get_tree().root)}


func _settle() -> void:
	for frame in range(4):
		await get_tree().process_frame


func _menu(session: GameSession) -> MainMenu:
	var menu: MainMenu = load("res://scenes/ui/menu/main_menu.tscn").instantiate()
	menu._save_store = _store
	menu._maps_directory = _folder.path_join("maps")
	add_child(menu)
	await menu.transition_finished
	menu._resume_session(session)
	return menu


func _release(node: Node) -> bool:
	var reference: WeakRef = weakref(node)
	node.queue_free()
	await _settle()
	return reference.get_ref() == null


func _run() -> void:
	if not _options():
		_fail("Invalid options: --cycles N --size 0|8..64 --seed N --difficulty ID --timeout S --cancel-every N")
		return
	_folder = "user://adventure_stress/%d_%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
	if DirAccess.make_dir_recursive_absolute(_folder) != OK:
		_fail("Cannot create isolated test directory")
		return
	_report = FileAccess.open(_folder.path_join("report.jsonl"), FileAccess.WRITE)
	if _report == null:
		_fail("Cannot open report")
		return
	_store = ProgressSaveStore.new(_folder.path_join("saves"), _folder.path_join("campaigns"))
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	if fixed_size > 0:
		var bounds := AdventureSizeProfile.new()
		bounds.minimum_size = Vector2i(fixed_size, fixed_size)
		bounds.maximum_size = bounds.minimum_size
		profile.size_profile = bounds
	var session := GameSession.create_adventure(profile, seed_value, difficulty_id, "Stress")
	if session == null or not session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID):
		_fail("Cannot create expedition")
		return
	session.expedition.expedition_id = "expedition_" + ("stress:%d" % seed_value).sha256_text().left(32)
	if not _store.save_game(session, {}, 1):
		_fail(_store.last_error)
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_write({"type": "metadata", "cycles": cycles, "size": fixed_size, "seed": str(seed_value),
		"difficulty": difficulty_id, "godot": Engine.get_version_info().string, "os": OS.get_name(),
		"cpu": OS.get_processor_name(), "cpu_count": OS.get_processor_count(),
		"headless": DisplayServer.get_name() == "headless", "debug": OS.is_debug_build(),
		"viewport": str(get_viewport().get_visible_rect().size), "report": ProjectSettings.globalize_path(_folder.path_join("report.jsonl"))})
	var baseline := _memory()
	for index in range(cycles):
		var result: Dictionary = await _cycle(session, index + 1)
		if result.is_empty():
			return
		_write(result)
		if index == mini(4, cycles - 1):
			baseline = result.memory
		elif index >= 5:
			for key in ["nodes", "orphans", "audio_players"]:
				if result.memory[key] > baseline[key]:
					_fail("Retained " + key)
					return
	var final := _memory()
	var growth := {}
	for key in baseline:
		growth[key] = final[key] - baseline[key]
	_write({"type": "summary", "completed": session.expedition.completed_count, "baseline": baseline, "final": final, "growth": growth})
	_report = null
	get_tree().quit()


func _cycle(session: GameSession, number: int) -> Dictionary:
	var menu := await _menu(session)
	var cancel := cancel_every > 0 and number % cancel_every == 0
	var measurements := {"type": "cycle", "cycle": number}
	var start := _begin("geometry")
	if not session.adventure_finish_hiring(session.expedition.revision):
		_fail("Cannot finish hiring")
		return {}
	menu._show_adventure_stage()
	if cancel:
		menu._leave_adventure_stage()
		if not await _until(func() -> bool: return menu._offer_thread == null):
			return {}
		if session.expedition.has_offers() or not menu._offer_job.is_empty():
			_fail("Cancelled geometry retained results")
			return {}
		measurements["geometry_cancel"] = _end(start)
		start = _begin("geometry")
		if session.expedition.stage != ExpeditionState.OFFERS or menu._adventure_stage_session != null:
			_fail("Cancelled geometry changed confirmed roster")
			return {}
		menu._resume_session(session)
	if not await _until(func() -> bool: return session.expedition.stage == ExpeditionState.SELECTION):
		return {}
	measurements["geometry"] = _end(start)
	var offers := session.expedition.offer_passports()
	if offers.size() != session.adventure_profile.offer_count:
		_fail("Incorrect offer count")
		return {}
	start = _begin("shop_open")
	menu._adventure_offer_selection._select(offers[0].id)
	menu._confirm_adventure_choice()
	if session.expedition.stage != ExpeditionState.PREPARATION or not menu._shop_view.visible:
		_fail("Cannot open shop")
		return {}
	measurements["shop_open"] = _end(start)
	start = _begin("content")
	if cancel:
		var selected_id := session.expedition.selected_map_id
		menu._leave_adventure_stage()
		if not await _until(func() -> bool: return not menu._content_worker.is_running()):
			return {}
		if session.expedition.stage != ExpeditionState.PREPARATION or session.expedition.selected_map_id != selected_id:
			_fail("Cancelled content changed selected map")
			return {}
		measurements["content_cancel"] = _end(start)
		start = _begin("shop_reopen")
		menu._resume_session(session)
		measurements["shop_reopen"] = _end(start)
		start = _begin("content")
	# Exercise the real shop controls while the worker is active.
	var shelf := menu._shop_view._shop_shelf
	var interactions := 0
	while menu._content_worker.is_running():
		var interaction_start := Time.get_ticks_usec()
		shelf._filter.select(interactions % shelf._filter.item_count)
		shelf._filter.item_selected.emit(shelf._filter.selected)
		interactions += 1
		measurements["shop_filter_max_ms"] = maxf(measurements.get("shop_filter_max_ms", 0.0), (Time.get_ticks_usec() - interaction_start) / 1000.0)
		for frame in range(8):
			await get_tree().process_frame
		if Time.get_ticks_usec() - start > timeout_seconds * 1000000:
			_fail("Timeout: content")
			return {}
	if session.expedition._generation.get("status") != ExpeditionPreparation.READY or not menu._shop_view.visible:
		_fail("Content not ready")
		return {}
	measurements["content"] = _end(start)
	measurements["shop_interactions"] = interactions
	start = _begin("launch")
	menu._start_adventure_from_shop()
	if not await _until(func() -> bool: return session.expedition.stage == ExpeditionState.EXPLORATION):
		return {}
	if session.expedition.offers().size() != 1 or not session.expedition._generation.is_empty() or menu._offer_thread != null or menu._content_worker.is_running():
		_fail("Unused offers or worker retained")
		return {}
	var map_ref: WeakRef = weakref(session.map_data)
	measurements["width"] = session.map_data.width
	measurements["height"] = session.map_data.height
	if not await _release(menu):
		_fail("Menu retained")
		return {}
	var game: Control = load("res://scenes/ui/editor/editor.tscn").instantiate()
	if not game.configure_for_resume(session):
		game.free()
		_fail("Cannot open game scene")
		return {}
	add_child(game)
	await _settle()
	measurements["launch"] = _end(start)
	start = _begin("exploration")
	for frame in range(30):
		await get_tree().process_frame
	measurements["exploration"] = _end(start)
	start = _begin("credit")
	# Controlled exit isolates map and scene lifetime from combat strategy.
	if not session.expedition._active_progression.get("boss_id", "").is_empty():
		var boss := AdventureBossEncounter.entity_id(GameSession._floor_generation_seed(session._population_run_seed, session.map_data.map_id, "boss"))
		session.removed_entities[boss] = true
	session.player_pos = session.map_data.find_entity_position("stairs_down")
	session.is_completed = true
	if not session.adventure_credit_exit(session.expedition.revision) or not session.flush_autosave():
		_fail("Cannot credit expedition: " + session._autosave.last_error)
		return {}
	if not await _release(game):
		_fail("Game scene retained")
		return {}
	var audio := GameAudioManager.instance(get_tree())
	if audio != null:
		audio.stop_ambience(0.0)
		audio.stop_music(0.0)
	if not session.expedition.is_compact_credit() or session.map_data != null or map_ref.get_ref() != null:
		_fail("Completed map retained")
		return {}
	if not session.adventure_next_raid(session.expedition.revision) or not session.flush_autosave():
		_fail("Cannot start next raid")
		return {}
	await _settle()
	if session._autosave.has_pending_write() or ProgressSaveStore._writer_owner(_store.slot_path(PlaythroughCategory.ADVENTURE, 1, ProgressSaveStore.TEMP_FILE)) != 0:
		_fail("Save worker retained")
		return {}
	measurements["credit"] = _end(start)
	measurements["history_bytes"] = JSON.stringify(session.expedition._history).to_utf8_buffer().size()
	measurements["memory"] = _memory()
	return measurements
