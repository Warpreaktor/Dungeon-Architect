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
	assert(tabs.get_tab_count() == 4)
	var campaign_tab: ScrollContainer = editor.get("_campaign_tab")
	var party_panel: EditorPartyRulesPanel = editor.get("_party_rules_panel")
	assert(tabs.get_tab_title(tabs.get_tab_idx_from_control(campaign_tab)) == "Кампания")
	assert(campaign_tab.is_ancestor_of(party_panel))
	assert(campaign_tab.is_ancestor_of(editor.get("_campaign_manager")))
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
		tabs.current_tab = tabs.get_tab_idx_from_control(campaign_tab)
		await process_frame
		assert(party_panel.is_visible_in_tree())
		campaign_tab.ensure_control_visible(party_panel._apply_button)
		await process_frame
		assert(campaign_tab.get_global_rect().grow(1).encloses(party_panel._apply_button.get_global_rect()))
		assert(not (editor.get("_legacy_campaign_dialog") as GameConfirmationDialog).visible)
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
