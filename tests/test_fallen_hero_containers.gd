extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(8, 8)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return dungeon


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _run() -> void:
	var first := _map("fallen_first")
	var second := _map("fallen_second")
	var maps := {first.map_id: first, second.map_id: second}
	var session := GameSession.start_for_party(first, ["petushan", "volcha", "luma"])
	assert(session._receive_item("sword", 2) == 2)
	var a := session.party[0]
	var b := session.party[1]
	session.inventory_member = b
	assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find("sword"), "equipment", "main_hand"))
	var first_id := session.equipment_instance_id("main_hand", a)
	var second_id := session.equipment_instance_id("main_hand", b)
	var magic := session.item_instance(second_id)
	magic.rarity = ItemInstance.Rarity.MAGIC
	magic.modifiers["agility"] = 3
	magic.durability = maxi(1, magic.durability - 2)
	var saved := _canonical(magic.to_dict())
	session.gold = 25
	assert(session._receive_item("potion", 2) == 2)
	var bag := session.inventory_slot_ids()
	var cell := session.player_pos
	a.health = 0
	b.health = 0
	assert(session.record_casualties() == [a, b])
	assert(session.record_casualties().is_empty())
	assert(session.inventory_slot_ids() == bag and session.gold == 25)
	assert(session.item_instance(first_id) == null and session.item_instance(second_id) == null)
	session._append_ground_loot(cell, [{"item_id": "gold", "quantity": 7}])
	var drops := session.ground_containers_at(cell)
	assert(drops.size() == 3 and drops[0].fallen_instance_id == a.instance_id and drops[1].fallen_instance_id == b.instance_id)
	assert(not drops[2].has("fallen_instance_id"))
	assert(_canonical(drops[1].loot[0].instances[0]) == saved)
	assert(session.enter_map(second) and session.ground_loot_containers.is_empty())
	var snapshot := session.progress_snapshot()
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), maps)
	assert(restored != null and restored.enter_map(first))
	assert(_canonical(restored.ground_containers_at(cell)) == _canonical(drops))
	var bad := snapshot.duplicate(true)
	bad.floors[first.map_id].ground_loot[1].fallen_instance_id = a.instance_id
	assert(GameSession.from_progress_snapshot(bad, maps) == null)
	assert(restored.entities_at(cell.x, cell.y).filter(func(e: Dictionary) -> bool: return e.type == "ground_loot" and e.has("hero_id")).size() == 2)
	var view := GroundLootView.new()
	root.add_child(view)
	view.open_for(restored, drops[0].id)
	assert(view.visible and view._selector.item_count == 3)
	view._selector.item_selected.emit(1)
	assert(view._container_id == drops[1].id)
	(view._rows.get_child(0) as Button).pressed.emit()
	assert(_canonical(restored.item_instance(second_id).to_dict()) == saved)
	assert(restored.ground_container_by_id(drops[1].id).is_empty() and view.visible and view._selector.item_count == 2)
	view._selector.item_selected.emit(0)
	(view._rows.get_child(0) as Button).pressed.emit()
	assert(restored.item_instance(first_id) != null and view._selector.item_count == 1)
	(view._rows.get_child(0) as Button).pressed.emit()
	assert(restored.gold == 32 and not view.visible and restored.ground_containers_at(cell).is_empty())
	assert(restored.move_by(1, 0))
	view.queue_free()
	print("Fallen hero containers: separate identities, persistence, selection and recovery OK")
	quit()
