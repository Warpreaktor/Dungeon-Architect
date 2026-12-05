extends SceneTree

const ITEMS: Dictionary = {
	"main_hand": "sword", "off_hand": "shield", "head": "helmet_iron_shishak",
	"body": "armor_iron_cuirass", "gloves": "gloves_cloth_wraps", "boots": "boots_bast_shoes", "belt": "belt_rope"
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "critical_equipment_hud"
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ["petushan", "volcha", "burolom", "luma"])
	var hero := session.hero
	for slot_id in ITEMS:
		assert(session._receive_item(ITEMS[slot_id], 1) == 1)
	assert(session._receive_item("sword", 2) == 2)
	var spare_index := session.inventory_slot_ids().find("sword")
	var storage := preload("res://tests/editor_test_storage.gd").new()
	var editor: Control = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	editor.configure_for_resume(session)
	root.add_child(editor)
	await _settle_layout()
	var hud: HeroHUD = editor._hero_hud
	assert(hud.visible and hud._session == session)
	assert(session.item_durability_changed.is_connected(hud._on_durability_changed))
	assert(hud._slots.size() == 4)
	var slot := hud._slots[0]
	var base_height := hud.size.y
	assert(_shown(slot).is_empty() and not slot._critical_grid.visible)
	for slot_id in ITEMS:
		var id := session.equipment_instance_id(slot_id, hero)
		var item := session.item_instance(id)
		var boundary := ceili(float(item.stat("max_durability")) * ItemDurabilityService.RULES.critical_percent / 100.0)
		assert(session.damage_item_durability(id, item.durability - boundary) > 0)
		assert(not _shown(slot).has(slot_id))
		assert(session.damage_item_durability(id, 1) == 1)
		assert(_shown(slot).has(slot_id))
	assert(_shown(slot).size() == 7)
	assert(hud._slots[1]._critical_grid.visible == false)
	hero.apply_overworld_status("bleeding", "Кровотечение", 2, 2, 4)
	editor._refresh_stats()
	assert(slot._badges.get_child_count() == 1)
	var companion := session.party[1]
	session.inventory_member = companion
	assert(session.transfer_inventory_item("bag", spare_index, "equipment", "main_hand"))
	editor._refresh_stats()
	var companion_id := session.equipment_instance_id("main_hand", companion)
	assert(session.damage_item_durability(companion_id, session.item_instance(companion_id).durability) > 0)
	assert(_shown(hud._slots[1]) == ["main_hand"])
	assert(_shown(hud._slots[2]).is_empty() and _shown(hud._slots[3]).is_empty())
	session.inventory_member = null
	for dimensions in [Vector2i(1280, 800), Vector2i(1024, 600), Vector2i(800, 520)]:
		root.size = dimensions
		await _settle_layout()
		assert(hud.size.y > base_height)
		assert(root.get_visible_rect().grow(1.0).encloses(hud.get_global_rect()))
		assert(slot._critical_grid.size.x <= slot.size.x)
		assert(slot._critical_grid.size.y == PartyPortraitSlot.CRITICAL_ICON_SIDE * 2 + PartyPortraitSlot.BADGE_SPACING)
		_check_layout(editor, hud)
	var selected: Array[HeroState] = []
	hud.character_requested.connect(func(member: HeroState) -> void: selected.append(member))
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	slot._on_portrait_input(mouse)
	assert(selected == [hero])
	editor._on_arsenal_closed()
	editor._arsenal_view.hide()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	hud._slots[1]._on_portrait_input(touch)
	assert(selected == [hero, companion])
	editor._arsenal_view.hide()
	editor._on_arsenal_closed()
	var body_id := session.equipment_instance_id("body", hero)
	assert(session.repair_item_durability(body_id) > 0)
	assert(not _shown(slot).has("body"))
	editor._toggle_inventory()
	var inventory: InventoryView = editor._inventory_view
	assert(inventory.visible)
	var sword_id := session.equipment_instance_id("main_hand", hero)
	var fresh_index := session.inventory_slot_ids().find("sword")
	inventory._transfer_item("bag", fresh_index, "equipment", "main_hand")
	assert(not _shown(slot).has("main_hand"))
	assert(session.inventory_instance_id(fresh_index) == sword_id)
	inventory._transfer_item("bag", fresh_index, "equipment", "main_hand")
	assert(_shown(slot).has("main_hand"))
	for slot_id in ITEMS:
		if slot_id == "body":
			continue
		var empty_index := session.inventory_slot_ids().find("")
		inventory._transfer_item("equipment", slot_id, "bag", empty_index)
		assert(not _shown(slot).has(slot_id))
	assert(_shown(slot).is_empty() and not slot._critical_grid.visible)
	inventory.dismiss()
	editor._on_inventory_closed()
	assert(session.repair_item_durability(companion_id) > 0)
	await _settle_layout()
	assert(hud.size.y == base_height)
	var body := session.item_instance(body_id)
	var boundary := ceili(float(body.durability_limit) * ItemDurabilityService.RULES.critical_percent / 100.0)
	assert(session.damage_item_durability(body_id, body.durability - boundary) > 0)
	assert(not slot._critical_grid.visible)
	var combat := CombatSession.for_encounter([MonsterCatalog.get_monster("skeleton")], hero, 42, session.party)
	session.active_combat = combat
	var rng := RandomNumberGenerator.new()
	for seed_value in range(10000):
		rng.seed = seed_value
		if BattleMath.RULES.hit_zones.choose_zone(rng).zone_id == "torso":
			rng.seed = seed_value
			break
	var hit := AbilityExecutor.apply_damage(combat.battle_state.get_enemy(), combat.battle_state.get_hero(), 1, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(hit.armor_wear.durability_after == boundary - 1)
	assert(not slot._critical_grid.visible)
	combat.sync_hero_results()
	assert(_shown(slot) == ["body"])
	combat.sync_hero_results()
	assert(_shown(slot) == ["body"])
	session.active_combat = null
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var loaded := GameSession.from_progress_snapshot(snapshot, {map.map_id: map})
	assert(loaded != null)
	hud.set_session(loaded)
	assert(not session.item_durability_changed.is_connected(hud._on_durability_changed))
	assert(loaded.item_durability_changed.is_connected(hud._on_durability_changed))
	assert(_shown(slot) == ["body"])
	assert(loaded.repair_item_durability(body_id) > 0)
	assert(_shown(slot).is_empty() and not slot._critical_grid.visible)
	var crowded := await _check_full_party_layout(editor, hud, map)
	assert(not loaded.item_durability_changed.is_connected(hud._on_durability_changed))
	editor._stop_play_mode(false)
	assert(not crowded.item_durability_changed.is_connected(hud._on_durability_changed))
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Critical equipment HUD: seven slots, four heroes, layout, inventory, repair, battle and resume OK")
	quit()


func _check_full_party_layout(editor: Control, hud: HeroHUD, map: DungeonMap) -> GameSession:
	var session := GameSession.start_for_party(map, ["petushan", "volcha", "burolom", "luma"])
	assert(session != null)
	for slot_id in ITEMS:
		var item_id: String = ITEMS[slot_id]
		assert(session._receive_item(item_id, session.party.size()) == session.party.size())
		for member in session.party:
			session.inventory_member = member
			if session.equipment_item_id(slot_id) != item_id:
				assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find(item_id), "equipment", slot_id), "%s: %s" % [member.definition.hero_id, slot_id])
		session.inventory_member = null
	hud.set_session(session)
	for member in session.party:
		for slot_id in ITEMS:
			var id := session.equipment_instance_id(slot_id, member)
			assert(session.damage_item_durability(id, session.item_instance(id).durability) > 0)
		member.apply_overworld_status("bleeding", "Кровотечение", 2, 2, 4)
	hud.set_session(session)
	for dimensions in [Vector2i(1280, 800), Vector2i(1024, 600), Vector2i(800, 520)]:
		root.size = dimensions
		await _settle_layout()
		assert(root.get_visible_rect().grow(1.0).encloses(hud.get_global_rect()))
		for slot in hud._slots:
			assert(_shown(slot).size() == ITEMS.size())
			assert(slot._badges.get_child_count() == 1)
		_check_layout(editor, hud)
	for index in range(session.party.size()):
		var member := session.party[index]
		for slot_id in ITEMS:
			var id := session.equipment_instance_id(slot_id, member)
			assert(session.repair_item_durability(id) > 0)
		assert(_shown(hud._slots[index]).is_empty())
		for other in range(index + 1, session.party.size()):
			assert(_shown(hud._slots[other]).size() == ITEMS.size())
	return session


func _shown(slot: PartyPortraitSlot) -> Array[String]:
	var result: Array[String] = []
	for slot_id in slot._critical_icons:
		var icon: TextureRect = slot._critical_icons[slot_id]
		assert(icon.texture == PartyPortraitSlot.CRITICAL_TEXTURES[slot_id])
		assert(icon.tooltip_text.is_empty() and icon.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		if icon.visible:
			result.append(slot_id)
	assert(slot._critical_grid.visible == not result.is_empty())
	return result


func _check_layout(editor: Control, hud: HeroHUD) -> void:
	var occupied: Array[Rect2] = [editor._game_command_bar.get_node("Anchor/Panel").get_global_rect(), editor._dpad.get_global_rect(), editor._mini_map.get_global_rect()]
	for slot in hud._slots:
		for icon: TextureRect in slot._critical_icons.values():
			if not icon.is_visible_in_tree():
				continue
			var bounds := icon.get_global_rect()
			assert(slot.get_global_rect().grow(0.1).encloses(bounds))
			assert(not bounds.intersects(slot._portrait.get_global_rect()))
			assert(not bounds.intersects(slot._health_bar.get_global_rect()))
			assert(not bounds.intersects(slot._energy.get_global_rect()))
			assert(not bounds.intersects(slot._badges.get_global_rect()))
			for rect in occupied:
				assert(not bounds.intersects(rect), str([root.size, bounds, rect]))
			for other in hud._slots:
				if other != slot:
					assert(not bounds.intersects(other.get_global_rect()))
			for neighbor: TextureRect in slot._critical_icons.values():
				if neighbor != icon and neighbor.is_visible_in_tree():
					assert(not bounds.intersects(neighbor.get_global_rect()))


func _settle_layout() -> void:
	for index in range(5):
		await process_frame
