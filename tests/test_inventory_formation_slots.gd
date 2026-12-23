extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var solo := GameSession.start_for_party(dungeon, ["varg"])
	assert(solo != null)
	solo.party[0].formation_slot = 3
	var view := load("res://scenes/ui/inventory/inventory_view.tscn").instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_for(solo)
	await process_frame
	assert(view._hero_selector.get_child_count() == PartyFormation.SLOT_COUNT)
	for index in range(3):
		assert(view._selector_members[index] == null)
		assert((view._hero_selector.get_child(index) as Button).get_node("Portrait").texture == null)
	assert(view._selector_members[3] == solo.hero)
	assert(view._can_drop_formation(Vector2.ZERO, {"formation_owner": view, "source_slot": 3, "member_id": solo.hero.instance_id}, 0))
	view._drop_formation(Vector2.ZERO, {"formation_owner": view, "source_slot": 3, "member_id": solo.hero.instance_id}, 0)
	assert(solo.hero.formation_slot == 0)
	assert(view._selector_members[0] == solo.hero)
	assert(view._selected_member == solo.hero)
	view._move_formation_member(0, 3)
	assert(solo.hero.formation_slot == 3)
	assert(solo.hero.to_snapshot().formation_slot == 3)
	view.dismiss()
	var party := GameSession.start_for_party(dungeon, ["varg", "greb"])
	party.party[0].formation_slot = 0
	party.party[1].formation_slot = 3
	view.open_for(party)
	await process_frame
	assert(view._selector_members[0] == party.party[0] and view._selector_members[3] == party.party[1])
	view._move_formation_member(0, 3)
	assert(party.party[0].formation_slot == 3 and party.party[1].formation_slot == 0)
	assert(party.party[0] == party.hero)
	assert(view._selector_members[3] == party.party[0] and view._selector_members[0] == party.party[1])
	assert(not view._can_drop_formation(Vector2.ZERO, {"formation_owner": view, "source_slot": 2, "member_id": party.hero.instance_id}, 1))
	assert(not view._can_drop_formation(Vector2.ZERO, {"formation_owner": view, "source_slot": 3, "member_id": party.hero.instance_id}, 3))
	var from := (view._hero_selector.get_child(3) as Button).get_global_rect().get_center()
	var to := (view._hero_selector.get_child(1) as Button).get_global_rect().get_center()
	var press := InputEventScreenTouch.new()
	press.index = 3
	press.pressed = true
	press.position = from
	view._input(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = to
	view._input(drag)
	var release := InputEventScreenTouch.new()
	release.index = 3
	release.position = to
	view._input(release)
	assert(party.hero.formation_slot == 1)
	assert(view._selector_members[1] == party.hero)
	assert(view._formation_touch_index == -1 and view._formation_touch_preview == null)
	view.dismiss()
	view.queue_free()
	await process_frame
	print("Inventory formation slots: OK")
	quit()
