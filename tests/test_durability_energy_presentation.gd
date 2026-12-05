extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(800, 520)
	await _test_inventory()
	await _test_battle()
	await _test_fountain()
	print("Durability and Energy presentation: inventory, live battle, fountain preview and layout OK")
	quit()


func _session() -> GameSession:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return GameSession.start_for_party(dungeon, ["petushan", "volcha", "burolom", "luma"])


func _test_inventory() -> void:
	var session := _session()
	assert(session._receive_item("sword", 2) == 2)
	assert(session._receive_item("potion_health_small", 2) == 2)
	var sword := ItemCatalog.get_item("sword")
	var id := session.equipment_instance_id("main_hand")
	var instance := session.item_instance(id)
	var maximum := ItemDurabilityService.maximum(sword, instance)
	var spare_index := session.inventory_slot_ids().find("sword")
	var spare_id := session.inventory_instance_id(spare_index)
	var spare := session.item_instance(spare_id)
	var view := load("res://scenes/inventory_view.tscn").instantiate() as InventoryView
	root.add_child(view)
	view.open_for(session)
	await process_frame
	view._select_equipped("main_hand")
	var slot := view._mannequin.slots["main_hand"] as EquipmentSlotControl
	var bag := view._bag_slots[spare_index]
	assert(slot._durability.text == DescriptionTemplate.resource_amount(maximum, maximum))
	assert(bag._durability.text == DescriptionTemplate.resource_amount(spare.durability, ItemDurabilityService.maximum(sword, spare)))
	var potion := view._bag_slots[session.inventory_slot_ids().find("potion_health_small")]
	assert(not potion._durability.visible and potion._count.text == "2")
	assert(session.damage_item_durability(id, maximum) == maximum)
	assert(slot._durability.text == DescriptionTemplate.resource_amount(0, maximum))
	assert(slot._icon.modulate != Color.WHITE and bag._icon.modulate == Color.WHITE)
	assert(view._item_description.text.contains("Сломано"))
	assert(not view._item_description.text.contains("Урон оружия:"))
	assert(view._selected_instance_id == id)
	assert(session.repair_item_durability(id) > 0)
	var limit := ItemDurabilityService.maximum(sword, instance)
	assert(limit < maximum and slot._durability.text == DescriptionTemplate.resource_amount(limit, limit))
	assert(slot._icon.modulate == Color.WHITE and not view._item_description.text.contains("Сломано"))
	assert(view._item_description.text.contains("Урон оружия:"))
	assert(session.damage_item_durability(id, instance.durability) > 0)
	view._transfer_item("bag", spare_index, "equipment", "main_hand")
	assert(session.equipment_instance_id("main_hand") == spare_id and session.inventory_instance_id(spare_index) == id)
	assert(bag._durability.text == DescriptionTemplate.resource_amount(0, limit) and bag._icon.modulate != Color.WHITE)
	assert(slot._icon.modulate == Color.WHITE)
	view._on_bag_slot_activated(spare_index)
	assert(view._item_description.text.contains("Сломано"))
	assert(view._mannequin._stat_values["energy"].text == DescriptionTemplate.resource_amount(session.hero.energy, session.hero.definition.max_energy))
	await process_frame
	var viewport := root.get_visible_rect().size
	assert(view._card.size.x <= viewport.x and view._card.size.y <= viewport.y, "Inventory card %s viewport %s" % [view._card.size, viewport])
	view.dismiss()
	assert(not session.item_durability_changed.is_connected(view._on_durability_changed))
	view.queue_free()
	await process_frame


func _test_battle() -> void:
	var session := _session()
	assert(session._receive_item("sword", 1) == 1)
	assert(session._receive_item("shield", 1, [1]) == 1)
	var sword := ItemCatalog.get_item("sword")
	var id := session.equipment_instance_id("main_hand")
	var instance := session.item_instance(id)
	assert(session.damage_item_durability(id, instance.durability - 1) > 0)
	var combat := CombatSession.for_encounter([MonsterCatalog.get_monster("skeleton")], session.hero, 5, session.party_members())
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, session.hero)
	view._is_playing_back = true
	var actor := combat.battle_state.get_hero()
	var target := combat.battle_state.get_enemy()
	var max_durability := ItemDurabilityService.maximum(sword, instance)
	var strike := MonsterWeaponStrike.ability_id(instance.item_id)
	assert(view._hero_durability_label.text.contains(DescriptionTemplate.resource_amount(1, max_durability)))
	assert(view._hero_chain.has(strike))
	view._open_hero_profile("hero")
	assert(_labels(view._hero_profile._profile_content).contains(DescriptionTemplate.durability_text(sword, instance)))
	actor.accuracy_bonus = 100
	actor.resource_amounts["energy"] = 0
	target.defense = 0
	target.base_dodge_percent = 0
	target.max_health = 1000
	target.health = 1000
	var rng := RandomNumberGenerator.new()
	var chance := ItemDurabilityService.wear_parameters(sword).x
	for seed_value in range(10000):
		rng.seed = seed_value
		BattleMath.RULES.hit_zones.choose_zone(rng)
		if rng.randi_range(1, 100) <= chance:
			rng.seed = seed_value
			break
	var outcome := AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": target}, rng), "hero", "enemy", strike)
	assert(outcome.success and not actor.has_serviceable_weapon())
	view._refresh_phase_controls()
	view._refresh_energy_labels()
	assert(view._hero_durability_label.text.contains(DescriptionTemplate.resource_amount(0, max_durability)))
	assert(view._hero_durability_label.tooltip_text.contains("Сломано"))
	assert(view._hero_attack_value.text == str(actor.melee_attack()))
	assert(view._hero_energy_label.text.contains(DescriptionTemplate.resource_amount(0, actor.max_energy)))
	assert(not view._hero_chain.has(strike) and view._hero_chain.has(AbilityCatalog.UNARMED_ABILITY_ID))
	assert(_labels(view._hero_profile._profile_content).contains("Сломано"))
	assert(view._hero_profile.visible)
	view._hero_profile.dismiss()
	var tap := InputEventScreenTouch.new()
	tap.index = 0
	tap.pressed = true
	view._hero_durability_label.gui_input.emit(tap)
	assert(view._touch_info.is_open() and view._touch_info._description.text.contains("Сломано"))
	var shield := session.item_instance(session.equipment_instance_id("off_hand"))
	var shield_max := ItemDurabilityService.maximum(ItemCatalog.get_item(shield.item_id), shield)
	actor.prepare_block(BattleMath.RULES.unarmed_block_armor)
	var hit := AbilityExecutor.apply_damage(target, actor, actor.block_armor + 1, "basic_strike", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(hit.shield_durability_after == 0 and hit.shield_durability_max == shield_max)
	assert(BattleCombatLog.format_event(hit, "A", "B").contains(DescriptionTemplate.resource_amount(0, shield_max)))
	view._refresh_phase_controls()
	assert(view._hero_durability_label.tooltip_text.contains("0/%d" % shield_max))
	assert(view._touch_info.is_open() and view._touch_info._description.text.contains("0/%d" % shield_max))
	assert(shield.durability == 1)
	view._touch_info.hide_info()
	await process_frame
	view.queue_free()
	await process_frame


func _labels(node: Node) -> String:
	var lines := PackedStringArray()
	if node is Label:
		lines.append(node.text)
	for child in node.get_children():
		lines.append(_labels(child))
	return "\n".join(lines)


func _test_fountain() -> void:
	var session := _session()
	var map := session.map_data
	assert(map.place_entity(EnergySourceCatalog.ENTITY_TYPE, 3, 2, {"recipient": "party", "energy_amount": 5, "uses": 1}))
	var id: String = map.entities_at(3, 2)[0]["id"]
	var original := JSON.stringify(map.to_dict())
	var hero := session.party[0]
	var second := session.party[1]
	hero.energy -= 1
	second.energy -= 2
	var request := session.execute(GameAction.interact_energy_source(id))
	assert(request.accepted)
	var event: Dictionary = request.messages[0]
	assert(event.show_actors and not event.select_actor)
	assert(event.actors[0].energy_preview == 1 and event.actors[1].energy_preview == 2 and event.actors[2].energy_preview == 0)
	var dialogue := load("res://scenes/game_dialogue_view.tscn").instantiate() as GameDialogueView
	root.add_child(dialogue)
	dialogue.show_event(event)
	await process_frame
	assert(dialogue._actor_buttons.size() == 4 and not dialogue._enter_portal_button.disabled)
	assert(dialogue._actor_buttons[0].disabled and dialogue._actor_buttons[0].find_child("EnergyPreview", true, false).text == "+1")
	assert(not dialogue._actor_caption.visible and not dialogue._choice_prompt.visible)
	var viewport := root.get_visible_rect().size
	assert(dialogue._card.size.x <= viewport.x and dialogue._card.size.y <= viewport.y)
	var result := session.execute(GameAction.choose(request.interaction_id, "restore_energy"))
	assert(result.accepted and result.messages[0].text.contains("+1 Энергии") and result.messages[0].text.contains("+2 Энергии"))
	var depleted := session.execute(GameAction.interact_energy_source(id))
	assert(depleted.accepted and depleted.messages[0].text.contains("Исчерпан"))
	assert(not depleted.messages[0].choices.has("restore_energy"))
	assert(JSON.stringify(map.to_dict()) == original)
	dialogue.queue_free()
	await process_frame
