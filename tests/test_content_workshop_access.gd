extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(false))
	var app := preload("res://scenes/app.tscn").instantiate()
	root.add_child(app)
	var menu := app.get("_active_screen") as MainMenu
	assert(menu != null)
	await menu.transition_finished
	var workshop_button := menu.get_node("%ContentWorkshopButton") as Button
	assert(workshop_button != null and not workshop_button.visible)
	app.call("_open_content_workshop")
	assert(app.get("_active_screen") == menu)
	assert(DeveloperMode.set_enabled(true))
	app.call("_open_menu")
	menu = app.get("_active_screen") as MainMenu
	await menu.transition_finished
	workshop_button = menu.get_node("%ContentWorkshopButton") as Button
	assert(workshop_button.visible)
	workshop_button.pressed.emit()
	await process_frame
	var workshop := app.get("_active_screen") as ContentWorkshop
	assert(workshop != null)
	assert(workshop._list.item_count == ContentCatalog.list_ids(ContentCatalog.HERO).size())
	workshop.back_requested.emit()
	await process_frame
	assert(app.get("_active_screen") is MainMenu)
	app.queue_free()
	await process_frame
	assert(DeveloperMode.set_enabled(was_enabled))
	print("Content workshop: developer mode routing and menu visibility OK")
	quit()
