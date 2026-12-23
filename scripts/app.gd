extends Control

## Маршрутизатор стартового меню, редактора и обычного прохождения.
## Оба вида прохождения используют одну GameSession и один игровой экран.
const MENU_SCENE: PackedScene = preload("res://scenes/ui/menu/main_menu.tscn")
const EDITOR_SCENE: PackedScene = preload("res://scenes/ui/editor/editor.tscn")
const CONTENT_WORKSHOP_SCENE: PackedScene = preload("res://scenes/ui/workshop/content_workshop.tscn")

var _active_screen: Control
var _perf_first_frame_callback: Callable


func _ready() -> void:
	get_tree().auto_accept_quit = false
	_open_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_quit_application()


func _show_screen(screen: Control) -> void:
	if _perf_first_frame_callback.is_valid() and RenderingServer.frame_post_draw.is_connected(_perf_first_frame_callback):
		RenderingServer.frame_post_draw.disconnect(_perf_first_frame_callback)
	_perf_first_frame_callback = Callable()
	if _active_screen != null:
		remove_child(_active_screen)
		_active_screen.queue_free()
	_active_screen = screen
	add_child(screen)


func _open_menu(credited_session: GameSession = null) -> void:
	var audio: GameAudioManager = GameAudioManager.instance(get_tree())
	if audio != null:
		audio.stop_ambience()
	var screen := MENU_SCENE.instantiate() as MainMenu
	screen.editor_requested.connect(_open_editor)
	screen.content_workshop_requested.connect(_open_content_workshop)
	screen.exit_requested.connect(_quit_application)
	screen.game_requested.connect(_open_game)
	screen.continue_game_requested.connect(_open_resumed_game)
	_show_screen(screen)
	if credited_session != null:
		screen.resume_credited_adventure(credited_session)


func _open_content_workshop() -> void:
	if not DeveloperMode.is_enabled():
		return
	var screen := CONTENT_WORKSHOP_SCENE.instantiate() as ContentWorkshop
	screen.back_requested.connect(_open_menu)
	_show_screen(screen)


func _open_editor() -> void:
	var started := Time.get_ticks_usec()
	var audio: GameAudioManager = GameAudioManager.instance(get_tree())
	if audio != null:
		audio.stop_music()
		audio.stop_ambience()
	var editor := EDITOR_SCENE.instantiate() as Control
	editor.connect("menu_requested", _open_menu)
	_show_screen(editor)
	if OS.is_debug_build():
		var ready_at := Time.get_ticks_usec()
		print("[EditorPerf] open editor total: %.2f ms" % (float(ready_at - started) / 1000.0))
		if DisplayServer.get_name() != "headless":
			_perf_first_frame_callback = _on_editor_first_frame.bind(editor.get_instance_id(), started, ready_at)
			RenderingServer.frame_post_draw.connect(_perf_first_frame_callback, CONNECT_ONE_SHOT)


func _on_editor_first_frame(screen_id: int, started: int, ready_at: int) -> void:
	if not is_instance_valid(_active_screen) or _active_screen.get_instance_id() != screen_id:
		return
	var drawn_at := Time.get_ticks_usec()
	print("[EditorPerf] open editor first rendered frame: %.2f ms" % (float(drawn_at - started) / 1000.0))
	print("[EditorPerf] editor ready to first rendered frame: %.2f ms" % (float(drawn_at - ready_at) / 1000.0))


func _open_game(data: DungeonMap, hero_ids: Array[String], campaign: CampaignDefinition) -> void:
	var game := EDITOR_SCENE.instantiate() as Control
	game.call("configure_for_game", data, hero_ids, campaign)
	game.connect("menu_requested", _open_menu)
	_show_screen(game)


func _open_resumed_game(session: GameSession) -> void:
	if session == null or not session.can_open_game_screen():
		return
	var game := EDITOR_SCENE.instantiate() as Control
	if not game.call("configure_for_resume", session):
		game.free()
		return
	game.connect("menu_requested", _open_menu)
	if session.playthrough_category() == PlaythroughCategory.ADVENTURE:
		game.connect("adventure_left", _return_from_adventure)
		game.connect("adventure_raid_finished", _open_menu)
	_show_screen(game)


func _return_from_adventure(_session: GameSession) -> void:
	_open_menu()


func _quit_application() -> void:
	if is_instance_valid(_active_screen) and _active_screen.has_method("save_before_exit") and not _active_screen.call("save_before_exit"):
		return
	var audio: GameAudioManager = GameAudioManager.instance(get_tree())
	if audio != null:
		audio.stop_music(0.0)
		audio.stop_ambience(0.0)
	get_tree().quit()
