extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor := load("res://scenes/editor.tscn").instantiate() as Control
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var button: Button = editor.get("_settings_menu")
	var dialog: AcceptDialog = editor.get("_settings_dialog")
	var tabs: TabContainer = editor.get("_settings_tabs")
	assert(not button is MenuButton)
	assert(tabs.get_tab_count() == 5)
	for dimensions in [Vector2i(1280, 800), Vector2i(800, 600)]:
		root.size = dimensions
		await process_frame
		button.pressed.emit()
		await process_frame
		assert(dialog.visible and tabs.current_tab == 0)
		for index in range(tabs.get_tab_count()):
			tabs.current_tab = index
			await process_frame
			assert(dialog.visible and tabs.get_tab_control(index).visible)
			assert(dialog.size.x <= root.size.x and dialog.size.y <= root.size.y)
		assert(not (editor.get("_legacy_campaign_dialog") as ConfirmationDialog).visible)
		var console: CheckBox = editor.get("_console_check")
		var old: bool = editor.get("_log_open")
		console.button_pressed = not old
		assert(editor.get("_log_open") == not old)
		editor.call("_set_console_from_game_menu", old)
		assert(console.button_pressed == old)
		dialog.hide()
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Editor settings: direct opening, tabs, adaptive layout and console OK")
	quit()
