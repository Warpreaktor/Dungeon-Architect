extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var previous_size: Vector2i = root.size
	root.size = Vector2i(800, 520)
	var monster_popup: ChestContentsPopup = load("res://scenes/ui/editor/popups/chest_contents_popup.tscn").instantiate()
	root.add_child(monster_popup)
	var monster_ids: Array[String] = ["skeleton", "hunter", "lobar", "skeleton"]
	var loot: Array[String] = []
	monster_popup.configure("monster", loot, 0, true, true, false, {}, monster_ids)
	monster_popup.popup_centered_clamped(Vector2i(470, 630), 0.9)
	await process_frame
	await _check_monster_loot_controls(monster_popup)
	monster_popup.hide()
	monster_popup.configure("chest", loot, 0)
	assert(monster_popup._loot_preview.visible)
	monster_popup.popup_centered_clamped(Vector2i(470, 530), 0.9)
	await process_frame
	await process_frame
	monster_popup.hide()
	monster_popup.configure_exit({"id": "exit", "type": "stairs_down", "properties": {"loot_mode": "random", "loot_level": 3}})
	assert(monster_popup._loot_preview.visible and monster_popup.reward_level() == 3)
	monster_popup.queue_free()

	root.size = previous_size
	print("Editor popups: monster reward configuration OK")
	quit()


func _check_monster_loot_controls(popup: ChestContentsPopup) -> void:
	var saved: Array[Dictionary] = []
	popup.monster_configuration_changed.connect(func(_id: String, _party: Array[String], contents: Array[String], _gold: int, random_mode: bool, _hidden: bool, quantities: Dictionary, level: int) -> void:
		saved.append({"contents": contents, "random": random_mode, "quantities": quantities, "level": level}))
	popup._reward_level.select(2)
	assert(popup._reward_level.visible and popup.reward_level() == 3)
	assert(not popup._loot_preview.visible)
	popup._toggle_group("Ключи")
	await process_frame
	var check: CheckBox = popup._item_checks["key_red"]
	var amount: SpinBox = popup._item_amounts["key_red"]
	check.button_pressed = true
	assert(amount.editable)
	amount.get_line_edit().text = "3"
	amount.apply()
	popup._random_check.button_pressed = false
	assert(not popup._loot_preview.visible and check.button_pressed and amount.editable and popup._reward_level.disabled)
	popup._random_check.button_pressed = true
	assert(not popup._loot_preview.visible and amount.value == 3 and not popup._reward_level.disabled)
	popup.get_node("%SaveButton").pressed.emit()
	assert(saved == [{"contents": ["key_red"], "random": true, "quantities": {"key_red": 3}, "level": 3}])
	var reward: Dictionary = saved[0]
	popup.configure("monster", reward["contents"], 0, true, reward["random"], false, reward["quantities"], ["skeleton"], {"type": "monster", "properties": {"monster_id": "skeleton", "loot_level": reward["level"]}})
	popup.popup_centered_clamped(Vector2i(470, 630), 0.9)
	await process_frame
	await process_frame
	assert(not popup._loot_preview.visible and popup.reward_level() == 3)
	assert(popup._random_check.button_pressed and check.button_pressed and amount.value == 3)
	popup._toggle_group("Ключи")
	await process_frame
	popup._random_check.button_pressed = false
	assert(not popup._loot_preview.visible and amount.editable)
	amount.get_line_edit().text = "4"
	amount.apply()
	popup.get_node("%SaveButton").pressed.emit()
	assert(saved.size() == 2)
	assert(saved[1] == {"contents": ["key_red"], "random": false, "quantities": {"key_red": 4}, "level": 3})
