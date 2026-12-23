extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var source := "res://abilities/heroes/greb/greb_peck_while_hot.tres"
	var fixture := "res://abilities/.content_workshop_ui_test.tres"
	assert(not FileAccess.file_exists(fixture))
	var file := FileAccess.open(fixture, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source))
	file.close()
	var ability := ResourceLoader.load(fixture, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
	var workshop := preload("res://scenes/ui/workshop/content_workshop.tscn").instantiate() as ContentWorkshop
	workshop.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	workshop.size = Vector2(1080, 760)
	root.add_child(workshop)
	await process_frame
	workshop._show_subresource("Проверка", ability.effects[0])
	assert(workshop._editing_resource == ability.effects[0])
	assert(workshop._save_button != null and workshop._save_button.disabled)
	workshop._on_edit_changed("target_health_below_percent", 33, 50)
	assert(workshop._pending_edits.size() == 1)
	workshop._prepare_changes()
	assert(workshop._prepared_edit.get("ok", false))
	assert(not workshop._save_button.disabled)
	assert(workshop._edit_preview.text.contains("50 → 33"))
	workshop._save_changes()
	assert(workshop._pending_edits.is_empty())
	assert(ability.effects[0].target_health_below_percent == 33)
	assert(workshop._edit_preview.text.contains("Сохранено"))
	workshop._on_edit_changed("target_health_below_percent", 44, 33)
	assert(workshop._pending_edits.size() == 1)
	var selected_id := workshop._selected_id
	workshop._on_entry_selected(1)
	assert(workshop._selected_id == selected_id)
	assert(workshop._discard_dialog.visible)
	workshop._discard_dialog.confirmed.emit()
	assert(workshop._pending_edits.is_empty())
	assert(workshop._selected_id != selected_id)
	workshop.size = Vector2(520, 760)
	workshop._update_layout()
	assert(workshop._split.vertical)
	assert(workshop._property_rows.all(func(row: BoxContainer) -> bool: return row.vertical))
	workshop.queue_free()
	await process_frame
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture)) == OK)
	assert(DeveloperMode.set_enabled(was_enabled))
	print("Content workshop editing UI: preview, save, discard confirmation and narrow layout OK")
	quit()
