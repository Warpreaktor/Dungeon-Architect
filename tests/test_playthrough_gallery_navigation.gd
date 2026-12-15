extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(1280, 800)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = Vector2i(1280, 800)
	var gallery := PlaythroughSlots.new()
	root.add_child(gallery)
	gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	assert(root.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED)
	var entries: Array[Dictionary] = []
	for slot_id in range(1, 13):
		entries.append({"slot_id": slot_id, "token": str(slot_id), "available": slot_id != 2,
			"order": 13 - slot_id, "expedition_name": "Оченьдлинноеназваниеотряда".repeat(3),
			"map_name": "Очень длинное название лабиринта ".repeat(4),
			"hero_ids": ["varg", "varg", "varg", "varg"]})
	var category := PlaythroughCategory.ADVENTURE
	var chosen: Array[int] = []
	var created: Array[String] = []
	var backs: Array[bool] = []
	var deleted: Array[int] = []
	gallery.slot_chosen.connect(func(slot_id: int, _token: String) -> void: chosen.append(slot_id))
	gallery.create_requested.connect(func(value: String) -> void: created.append(value))
	gallery.back_requested.connect(func() -> void: backs.append(true))
	gallery.slot_deleted.connect(func(_category: String, slot_id: int, _token: String) -> void: deleted.append(slot_id))
	gallery.configure(category, entries, true)
	await _settle()
	assert(gallery._card_frame != null and gallery._new_emblem != null)
	assert(gallery.find_child("HeaderOrnament", true, false) != null)
	assert(gallery._list.columns > 1)
	assert(gallery._cards[0].has_focus() and gallery._selected_slot == 0)
	await _key(KEY_RIGHT)
	assert(gallery._cards[1].has_focus())
	await _key(KEY_ENTER)
	assert(gallery._selected_slot == 2 and chosen.is_empty())
	await _key(KEY_TAB)
	assert(gallery._menus[2].has_focus())
	await _key(KEY_TAB)
	assert(gallery._cards[2].has_focus())
	await _key(KEY_LEFT)
	assert(gallery._cards[1].has_focus())
	await _key(KEY_LEFT)
	assert(gallery._cards[0].has_focus())
	await _joy(JOY_BUTTON_A)
	assert(gallery._selected_slot == 1 and chosen.is_empty())
	await _joy(JOY_BUTTON_DPAD_DOWN)
	assert(gallery._continue_buttons[1].has_focus())
	await _joy(JOY_BUTTON_A)
	assert(chosen == [1])
	await _joy(JOY_BUTTON_DPAD_UP)
	await _joy(JOY_BUTTON_DPAD_UP)
	assert(gallery._menus[1].has_focus())
	await _joy(JOY_BUTTON_A)
	assert(gallery._menus[1].get_popup().visible)
	await _key(KEY_ESCAPE)
	assert(not gallery._menus[1].get_popup().visible and backs.is_empty())
	assert(gallery._menus[1].has_focus())
	await _key(KEY_ENTER)
	assert(gallery._menus[1].get_popup().visible)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	assert(gallery._confirm.visible and gallery._pending.slot_id == 1)
	assert(gallery._confirm.get_cancel_button().has_focus())
	await _joy(JOY_BUTTON_B)
	assert(not gallery._confirm.visible and gallery._menus[1].has_focus() and deleted.is_empty())
	root.size = Vector2i(360, 640)
	await _settle()
	assert(gallery._list.columns == 1)
	assert(gallery._menus[1].has_focus())
	await _scroll_with_touch(gallery._scroll)
	assert(gallery._scroll.scroll_vertical > 0)
	assert(gallery._selected_slot == 1 and chosen == [1] and created.is_empty())
	gallery._scroll.scroll_vertical = 0
	gallery._menus[1].grab_focus()
	await _settle()
	for index in range(entries.size()):
		var slot_id := int(entries[index].slot_id)
		assert(gallery._menus[slot_id].has_focus())
		await _joy(JOY_BUTTON_DPAD_DOWN)
		assert(gallery._cards[index].has_focus())
		if slot_id != 2:
			await _joy(JOY_BUTTON_DPAD_DOWN)
			assert(gallery._continue_buttons[slot_id].has_focus())
		await _joy(JOY_BUTTON_DPAD_DOWN)
	assert(gallery._new_card.has_focus())
	await _settle()
	assert(gallery._scroll.scroll_vertical > 0)
	assert(gallery._new_card.get_global_rect().intersects(gallery._scroll.get_global_rect()))
	await _joy(JOY_BUTTON_A)
	assert(created == [category])
	gallery.hide()
	assert(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	gallery.show()
	assert(root.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED)
	gallery.configure(category, entries, true)
	await _settle()
	assert(gallery._new_card.has_focus() and gallery._selected_slot == 1)
	assert(gallery._new_card.get_global_rect().intersects(gallery._scroll.get_global_rect()))
	await _joy(JOY_BUTTON_DPAD_DOWN)
	assert(gallery._back.has_focus())
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	assert(gallery._records.has_focus())
	await _joy(JOY_BUTTON_B)
	assert(backs.size() == 1)
	gallery._request_delete(gallery._entries[0], gallery._menus[1])
	gallery._confirm.get_ok_button().pressed.emit()
	assert(deleted == [1])
	entries.pop_front()
	gallery.configure(category, entries, true)
	await _settle()
	assert(gallery._cards[0].has_focus())
	gallery.configure(category, [], false)
	await _settle()
	assert(gallery._back.has_focus())
	await _key(KEY_TAB)
	assert(gallery._records.has_focus())
	gallery.configure(PlaythroughCategory.CAMPAIGN, [], false)
	await _settle()
	assert(gallery._back.has_focus())
	await _key(KEY_TAB)
	assert(gallery._back.has_focus())
	gallery.queue_free()
	await process_frame
	assert(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	print("Save gallery: keyboard, gamepad, focus, scrolling, and artwork OK")
	quit()


func _settle() -> void:
	for frame in range(5):
		await process_frame


func _key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func _joy(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func _scroll_with_touch(scroll: ScrollContainer) -> void:
	Input.emulate_mouse_from_touch = true
	Input.emulate_touch_from_mouse = true
	var start := scroll.get_global_rect().position + Vector2(scroll.size.x * 0.5, scroll.size.y * 0.65)
	var touch := InputEventScreenTouch.new()
	touch.position = start
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	var position := start
	for step in range(6):
		var drag := InputEventScreenDrag.new()
		drag.relative = Vector2(0, -26)
		position += drag.relative
		drag.position = position
		Input.parse_input_event(drag)
		await process_frame
	touch = InputEventScreenTouch.new()
	touch.position = position
	touch.pressed = false
	Input.parse_input_event(touch)
	await _settle()
