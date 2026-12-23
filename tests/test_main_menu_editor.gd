extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var app := preload("res://scenes/app.tscn").instantiate()
	root.add_child(app)
	var menu: MainMenu = app.get("_active_screen") as MainMenu
	assert(menu != null)
	await menu.transition_finished
	(menu.get_node("%EditorButton") as Button).pressed.emit()
	await process_frame
	var editor: Control = app.get("_active_screen") as Control
	assert(editor != null and editor.scene_file_path == "res://scenes/ui/editor/editor.tscn")
	assert(editor.is_node_ready())
	var palette: Dictionary = editor.get("_palette_buttons")
	assert(palette.has("monster:skeleton"))
	for hero_id in HeroCatalog.list_ids():
		assert(HeroCatalog.has(hero_id))
		assert(HeroCatalog.get_hero(hero_id).hero_id == hero_id)
	app.queue_free()
	await process_frame
	print("Main menu to editor: OK")
	quit()
