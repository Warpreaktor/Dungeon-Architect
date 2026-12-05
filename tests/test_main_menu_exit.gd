extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var app: Control = load("res://scenes/app.tscn").instantiate()
	root.add_child(app)
	var menu: MainMenu = app.get("_active_screen") as MainMenu
	assert(menu != null)
	await menu.transition_finished
	print("Main menu: application exit requested")
	(menu.get_node("%ExitButton") as Button).pressed.emit()
	await create_timer(2.0).timeout
	quit(1)
