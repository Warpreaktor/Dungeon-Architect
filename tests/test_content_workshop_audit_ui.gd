extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var previous := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var workshop := preload("res://scenes/ui/workshop/content_workshop.tscn").instantiate() as ContentWorkshop
	workshop.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	workshop.size = Vector2(940, 720)
	root.add_child(workshop)
	await process_frame
	assert(workshop.find_child("AuditButton", true, false) != null)
	assert(workshop.find_child("ExportButton", true, false) != null)
	workshop._show_audit()
	assert(workshop._tools_status.text.contains("Ошибок"))
	workshop.size = Vector2(420, 780)
	workshop._update_layout()
	assert(workshop._tools_bar.vertical)
	workshop._set_category(ContentCatalog.HERO)
	assert(workshop._list.item_count == ContentCatalog.list_ids(ContentCatalog.HERO).size())
	workshop._export_csv()
	assert(workshop._tools_status.text.begins_with("CSV: "))
	var exported_path := workshop._tools_status.text.trim_prefix("CSV: ").get_slice(" · строк:", 0)
	assert(FileAccess.file_exists(exported_path))
	DirAccess.remove_absolute(exported_path)
	workshop.queue_free()
	await process_frame
	assert(DeveloperMode.set_enabled(previous))
	print("Content audit UI: controls, results and narrow layout OK")
	quit()
