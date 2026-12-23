extends SceneTree

const KIND := EnergySourceCatalog.ENTITY_TYPE


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_model()
	await _test_editor()
	print("Energy fountain: model, serialization, placement, editor, undo/redo and test isolation OK")
	quit()


func _test_model() -> void:
	var data := DungeonMap.create_blank(8, 8)
	var defaults := EnergySourceCatalog.settings({})
	var profile := EnergySourceCatalog.definition(EnergySourceCatalog.DEFAULT_PROFILE_ID)
	assert(profile.icon != null and defaults["uses"] == profile.uses)
	assert(not data.place_entity(KIND, 0, 0))
	assert(not data.place_entity(KIND, -1, 1))
	assert(not data.place_entity(KIND, 2, 2, {"uses": -1}))
	assert(data.place_entity("player_spawn", 1, 2))
	assert(data.place_entity(KIND, 2, 2))
	assert(data.place_entity(KIND, 4, 4))
	var entity: Dictionary = data.entities_at(2, 2)[0]
	var id: String = entity["id"]
	assert(EnergySourceCatalog.settings(entity["properties"]) == defaults)
	for other in ["door", "chest", "monster", "trap", "stairs_down", "portal", "player_spawn", KIND]:
		assert(not data.place_entity(other, 2, 2))
	assert(data.place_entity("chest", 3, 3))
	assert(not data.place_entity(KIND, 3, 3))
	assert(not data.move_existing(KIND, id, Vector2i(2, 2), Vector2i(3, 3)))
	assert(not data.move_existing(KIND, id, Vector2i(2, 2), Vector2i(0, 0)))
	assert(not data.set_energy_source_configuration(id, {"recipient": "invalid"}))
	assert(not data.set_energy_source_configuration(id, {"energy_amount": 2.5}))
	assert(not data.set_energy_source_configuration(id, {"profile_id": "missing"}))
	var settings := {"profile_id": defaults["profile_id"], "energy_amount": 7, "uses": 3, "recipient": "party", "initially_depleted": true}
	assert(data.set_energy_source_configuration(id, settings))
	assert(not data.set_energy_source_configuration(id, settings))
	assert(EnergySourceCatalog.settings(data.entities_at(4, 4)[0]["properties"]) == defaults)
	assert(data.move_existing(KIND, id, Vector2i(2, 2), Vector2i(2, 3)))
	assert(data.entities_at(2, 3)[0]["id"] == id)
	var restored := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data.to_dict())))
	assert(restored != null)
	assert(EnergySourceCatalog.settings(restored.entities_at(2, 3)[0]["properties"]) == settings)
	assert(EnergySourceCatalog.settings({}) == defaults)
	var broken := data.to_dict().duplicate(true)
	for item in broken["entities"]:
		if item["id"] == id:
			item["properties"]["uses"] = -1
	assert(DungeonMap.from_dict(broken) == null)
	broken = data.to_dict().duplicate(true)
	for item in broken["entities"]:
		if item["id"] == id:
			item["x"] = 3
			item["y"] = 3
	assert(DungeonMap.from_dict(broken) == null)
	assert(data.move_existing(KIND, id, Vector2i(2, 3), Vector2i(2, 2)))
	var before := JSON.stringify(data.to_dict())
	var session := GameSession.start_for(data)
	var hero: HeroState = session.party_members()[0]
	hero.energy = 0
	assert(session.move_by(1, 0))
	assert(hero.energy == 0 and JSON.stringify(data.to_dict()) == before)
	assert(data.erase_at(2, 2))
	assert(data.entities_at(2, 2).is_empty())


func _test_editor() -> void:
	root.size = Vector2i(800, 520)
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var data := DungeonMap.create_blank(8, 8)
	editor.call("_set_map", data)
	var canvas: DungeonCanvas = editor.get("_canvas")
	var button: Button = editor.get("_palette_buttons")[KIND]
	assert(button.icon != null)
	button.pressed.emit()
	assert(canvas.selected_tool == KIND)
	canvas.camera_offset = Vector2.ZERO
	canvas.zoom = 1.0
	var point := Vector2(120, 120)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point
	mouse.pressed = true
	canvas._gui_input(mouse)
	mouse.pressed = false
	canvas._gui_input(mouse)
	var entity: Dictionary = data.entities_at(2, 2)[0]
	var id: String = entity["id"]
	var defaults := EnergySourceCatalog.settings(entity["properties"])
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = point
	touch.pressed = true
	canvas._gui_input(touch)
	touch.pressed = false
	canvas._gui_input(touch)
	var popup: EnergySourcePropertiesPopup = editor.get("_energy_source_popup")
	assert(popup.visible)
	await process_frame
	assert(popup.size.x <= root.size.x and popup.size.y <= root.size.y)
	popup._amount.get_line_edit().text = "9"
	popup._uses.get_line_edit().text = "4"
	popup._recipient.select(1)
	popup._depleted.button_pressed = true
	popup._save()
	assert(EnergySourceCatalog.settings(data.entities_at(2, 2)[0]["properties"])["energy_amount"] == 9)
	editor.call("_undo_edit")
	assert(EnergySourceCatalog.settings(data.entities_at(2, 2)[0]["properties"]) == defaults)
	editor.call("_redo_edit")
	var values := EnergySourceCatalog.settings(data.entities_at(2, 2)[0]["properties"])
	assert(values["uses"] == 4 and values["recipient"] == "party" and values["initially_depleted"])
	assert(data.entities_at(2, 2)[0]["id"] == id)
	var path: String = storage.directory.path_join(data.map_id + ".json")
	assert(FileAccess.file_exists(path))
	var reopened := DungeonMap.from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))
	assert(reopened != null and EnergySourceCatalog.settings(reopened.entities_at(2, 2)[0]["properties"]) == values)
	editor.call("_on_energy_source_tapped", id)
	await process_frame
	popup._amount.value = 11
	popup.hide()
	assert(EnergySourceCatalog.settings(data.entities_at(2, 2)[0]["properties"]) == values)
	editor.call("_set_tool", "erase")
	canvas.call("_edit_at", canvas.camera_offset + Vector2(120, 120) * canvas.zoom, true)
	canvas.finish_edit_stroke()
	assert(data.entities_at(2, 2).is_empty())
	editor.call("_undo_edit")
	assert(data.entities_at(2, 2)[0]["id"] == id)
	editor.queue_free()
	await process_frame
	storage.cleanup()
