extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "round_potions"
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var session := GameSession.start_for_party(map, ["volcha", "burolom"])
	var first := session.party[0]
	var second := session.party[1]
	first.agility = 100
	second.agility = 200
	second.health = 1
	second.energy = 0
	for item_id in ["potion_health_small", "potion_energy_small", "potion_strength_small", "potion_vitality_small", "potion_vision_small"]:
		assert(session._receive_item(item_id, 2) == 2)
	var first_hp := first.health
	var maps := {map.map_id: map}
	var store := ProgressSaveStore.new("user://round_potion_save", "user://round_potion_defs")
	assert(store.save_game(session, maps))
	session.enable_autosave(store, maps)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).status == GameActionResult.Status.BATTLE_STARTED)
	assert(not session.execute(GameAction.battle_item("potion_health_small")).accepted)
	var combat := session.active_combat
	var state := combat.battle_state
	assert(combat != null)
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(720, 480)
	view.item_use_requested.connect(func(item_id: String) -> void:
		var result := session.execute(GameAction.battle_item(item_id))
		view.show_combat_item_result(result.item_result, session, result))
	view.begin(combat, first, session)
	for _i in range(4):
		await process_frame
	assert(state.combat_item_actor_id() == "hero_2")
	assert(view._combat_items_button.visible and not view._combat_items_button.disabled)
	assert(view._combat_items_button.text == "Зелья ×8")
	view._select_hero_view("hero")
	view._combat_items_button.pressed.emit()
	await process_frame
	assert(view._item_picker.visible)
	assert(view.get_global_rect().encloses(view._item_picker.get_global_rect()))
	var choice: Button
	for row in view._item_picker._item_list.get_children():
		var button := row.get_child(0) as Button
		if button.text.begins_with(ItemCatalog.get_item("potion_health_small").display_name):
			choice = button
	assert(choice != null and not choice.disabled)
	var turn_before := state.round_turn_count
	var hp_before := second.health
	choice.pressed.emit()
	assert(state.round_turn_count == turn_before + 1)
	assert(first.health == first_hp and second.health > hp_before)
	assert(state.get_participant("hero_2").health == second.health)
	assert(session.carried_items["potion_health_small"] == 1)
	assert(not view._item_picker.visible and view._combat_items_button.disabled)
	assert(not session.execute(GameAction.battle_item("potion_energy_small")).accepted)
	assert(session.carried_items["potion_energy_small"] == 2)
	assert(state.events.any(func(event: Dictionary) -> bool: return event.get("type") == "item_used" and event.get("actor_id") == "hero_2"))
	view._playback.custom_step(10.0)
	assert(view._extra_hero_hp["hero_2"] == second.health)
	view.free()
	var restored := store.load_game(maps)
	assert(restored != null and restored.active_combat != null, store.last_error)
	assert(restored.party_state_snapshot() == session.party_state_snapshot())
	assert(restored.carried_items == session.carried_items)
	assert(BattleCheckpoint.encode(restored.active_combat) == BattleCheckpoint.encode(combat))
	state = restored.active_combat.battle_state
	assert(restored.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT)).battle_next_actor == "hero")
	assert(not restored.execute(GameAction.battle_item("potion_health_small")).accepted)
	assert(not restored.execute(GameAction.battle_item("potion_vision_small")).accepted)
	assert(not restored.execute(GameAction.battle_item("potion_energy_small")).accepted)
	assert(state.round_turn_count == turn_before + 1)
	var attack := restored.execute(GameAction.battle_item("potion_strength_small"))
	assert(attack.accepted and attack.item_result.actor_id == "hero")
	assert(state.get_hero().effects.strength_phases == ItemCatalog.get_item("potion_strength_small").effect_duration_phases)
	assert(restored.party[0].strength_phases == state.get_hero().effects.strength_phases)
	assert(restored.party[1].strength_phases == 0)
	assert(restored.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT)).battle_next_actor == "enemy")
	assert(not restored.execute(GameAction.battle_item("potion_vitality_small")).accepted)
	assert(restored.carried_items["potion_vitality_small"] == 2)
	assert(restored.execute(GameAction.battle_turn("", "")).accepted)
	assert(restored.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT)).battle_next_actor == "hero_2")
	var energy := restored.execute(GameAction.battle_item("potion_energy_small"))
	assert(energy.accepted and energy.item_result.actor_id == "hero_2")
	assert(restored.party[1].energy == state.get_participant("hero_2").current_energy() and restored.party[1].energy > 0)
	assert(restored.carried_items["potion_energy_small"] == 1)
	print("Round potions: active recipient, action cost, UI and save/restore OK")
	quit()
