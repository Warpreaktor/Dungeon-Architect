extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _mouse_button(dialog: DeveloperInventoryDialog, point: Vector2, pressed: bool, double: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point + Vector2(dialog.position)
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	event.double_click = double
	root.push_input(event, true)


func _mouse_move(dialog: DeveloperInventoryDialog, point: Vector2, from: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point + Vector2(dialog.position)
	event.global_position = event.position
	event.relative = point - from
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func _touch(dialog: DeveloperInventoryDialog, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	dialog.push_input(event, true)


func _touch_move(dialog: DeveloperInventoryDialog, point: Vector2, from: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = point
	event.relative = point - from
	dialog.push_input(event, true)


func _run() -> void:
	root.gui_embed_subwindows = true
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ["varg", "burolom"], false, null, true)
	var dialog := DeveloperInventoryDialog.new()
	root.add_child(dialog)
	dialog.open_for(session)
	dialog.size = Vector2i(1200, 740)
	dialog._catalog_search.text = ItemCatalog.get_item("helmet_leather").display_name
	dialog._refresh_catalog()
	await process_frame
	await process_frame
	await process_frame
	var index := -1
	for i in dialog._catalog.item_count:
		if dialog._catalog.get_item_metadata(i) == "helmet_leather":
			index = i
	assert(index >= 0)
	var origin := dialog._catalog.global_position + dialog._catalog.get_item_rect(index).get_center()
	var slot: InventoryGridSlot = dialog._bag_slots[session.inventory_slot_ids().find("")]
	var dest := slot.get_global_rect().get_center()
	root.notify_mouse_entered()
	dialog.notify_mouse_entered()
	_mouse_button(dialog, origin, true)
	_mouse_move(dialog, origin + Vector2(30, 0), origin)
	await process_frame
	assert(dialog.gui_is_dragging())
	assert(dialog.gui_get_drag_data()["kind"] == "catalog")
	assert(slot._drag_drop_state == 1)
	_mouse_move(dialog, dest, origin + Vector2(30, 0))
	_mouse_button(dialog, dest, false)
	assert(dialog.gui_is_drag_successful())
	await process_frame
	assert(session.inventory_slot_ids()[slot.slot_index] == "helmet_leather")
	var next_slot: InventoryGridSlot = dialog._bag_slots[session.inventory_slot_ids().find("")]
	var next_dest := next_slot.get_global_rect().get_center()
	_touch(dialog, origin, true)
	dialog._touch_started_at -= 200
	_touch_move(dialog, next_dest, origin)
	await process_frame
	assert(dialog._touch_dragging)
	_touch(dialog, next_dest, false)
	await process_frame
	assert(session.inventory_slot_ids()[next_slot.slot_index] == "helmet_leather")
	var initial_id := session.equipment_instance_id("head")
	var before := int(session.carried_items["helmet_leather"])
	_mouse_button(dialog, origin, true)
	_mouse_button(dialog, origin, false)
	_mouse_button(dialog, origin, true, true)
	_mouse_button(dialog, origin, false)
	await process_frame
	assert(session.equipment_instance_id("head") != initial_id)
	assert(session.carried_items["helmet_leather"] == before + 1)
	before = int(session.carried_items["helmet_leather"])
	_touch(dialog, origin, true)
	_touch(dialog, origin, false)
	_touch(dialog, origin, true)
	_touch(dialog, origin, false)
	await process_frame
	assert(session.carried_items["helmet_leather"] == before + 1)
	var snapshot := session.party_state_snapshot()
	_touch(dialog, origin, true)
	dialog._touch_started_at -= 200
	_touch_move(dialog, next_dest, origin)
	assert(dialog._touch_dragging)
	var cancel := InputEventScreenTouch.new()
	cancel.position = next_dest
	cancel.pressed = false
	cancel.canceled = true
	dialog.push_input(cancel, true)
	assert(not dialog._touch_dragging and session.party_state_snapshot() == snapshot)
	var trash := dialog._trash.get_global_rect().get_center()
	var bag_origin := slot.get_global_rect().get_center()
	var removed_id := session.inventory_instance_id(slot.slot_index)
	assert(not removed_id.is_empty())
	assert(dialog._visible_at(dialog._trash, trash))
	_mouse_button(dialog, bag_origin, true)
	_mouse_move(dialog, bag_origin + Vector2(30, 0), bag_origin)
	await process_frame
	assert(dialog.gui_is_dragging())
	assert(dialog._trash.self_modulate != Color.WHITE)
	_mouse_move(dialog, trash, bag_origin + Vector2(30, 0))
	_mouse_button(dialog, trash, false)
	await process_frame
	assert(session.item_instance(removed_id) == null)
	var second_origin := next_slot.get_global_rect().get_center()
	var second_removed := session.inventory_instance_id(next_slot.slot_index)
	assert(not second_removed.is_empty())
	_touch(dialog, second_origin, true)
	dialog._touch_started_at -= 200
	_touch_move(dialog, trash, second_origin)
	await process_frame
	assert(dialog._touch_dragging)
	_touch(dialog, trash, false)
	await process_frame
	assert(session.item_instance(second_removed) == null)
	dialog.hide()
	dialog.queue_free()
	DeveloperMode.set_enabled(was_enabled)
	print("Workshop input: mouse drag, touch drag, double click, double tap, cancel and trash OK")
	quit()
