extends SceneTree

const RANDOM_ICON := preload("res://assets/icons/commands/random_action.png")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var generator: MenuButton = editor.get("_generator_menu")
	assert(generator.icon == RANDOM_ICON)
	var menu := generator.get_popup()
	for index in range(menu.item_count):
		assert(menu.get_item_icon(index) == RANDOM_ICON)
	var settings := editor.get_node("MapSettingsDialog/SettingsTabs/Свойства карты/MapPropertiesScroll/MapProperties")
	assert(settings.get_node("MapNameRow/RandomMapName").icon == RANDOM_ICON)
	for panel in [EditorPopulationPanel.new(), EditorTreasurePanel.new(), EditorTrapPanel.new()]:
		root.add_child(panel)
		assert(panel._enabled.icon == RANDOM_ICON)
		panel.free()
	var chest := (load("res://scenes/chest_contents_popup.tscn") as PackedScene).instantiate()
	root.add_child(chest)
	assert(chest.get_node("%RandomCheck").icon == RANDOM_ICON)
	chest.free()
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Random action icons OK")
	quit()
