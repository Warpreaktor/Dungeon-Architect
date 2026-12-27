extends SceneTree


func _initialize() -> void:
	var dungeon := DungeonMap.create_blank(12, 12)
	var a := Vector2i(3, 3)
	var b := a + Vector2i.RIGHT
	var c := b + Vector2i.DOWN
	assert(dungeon.place_entity("player_spawn", a.x, a.y))
	assert(dungeon.place_entity("stairs_down", 10, 10))
	assert(dungeon.place_edge_trap("saws", a, b, {"hidden": true}, "saw_a"))
	assert(dungeon.place_edge_trap("saws", b, c, {}, "saw_b"))
	assert(not dungeon.place_edge_trap("saws", b, a))
	assert(dungeon.edge_traps().size() == 2)
	assert(dungeon.edge_trap_between(b, a).id == "saw_a")
	assert(dungeon.entities_at(b.x, b.y).is_empty())
	var copy := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(dungeon.to_dict())))
	assert(copy != null and copy.edge_trap_between(c, b).id == "saw_b")
	assert(copy.erase_edge_trap(b, c))
	assert(copy.edge_traps().size() == 1)

	var session := GameSession.start_for(dungeon)
	var trap := TrapCatalog.definition("saws")
	assert(session._receive_item("armor_canvas_jacket", 1) == 1)
	session.equip_item("armor_canvas_jacket")
	var slot := ItemDurabilityService.equipped_armor_slot(session.hero)
	assert(not slot.is_empty())
	var instance := session.item_instance(session.equipment_instance_id(slot, session.hero))
	var durability := instance.durability
	session.hero.perception = -100
	session.hero.agility = -100
	session.hero.base_defense = 100
	var hp := session.hero.health
	assert(session.move_by(0, 1))
	assert(session.move_by(1, 0))
	assert(not session.is_trap_disarmed(dungeon.edge_trap_between(a, b)))
	assert(session.move_by(-1, 0))
	assert(session.move_by(0, -1))
	session.defer_cell_arrival = true
	assert(session.move_by(1, 0))
	session.advance_monsters(GameSession.PLAYER_STEP_SECONDS * 0.4)
	assert(not session.is_trap_disarmed(dungeon.edge_trap_between(a, b)))
	session.advance_monsters(GameSession.PLAYER_STEP_SECONDS * 0.2)
	assert(session.is_trap_disarmed(dungeon.edge_trap_between(a, b)))
	assert(session.player_pos == a and session.has_pending_arrival())
	assert(session.has_trap_visual_events())
	session.advance_monsters(GameSession.PLAYER_STEP_SECONDS)
	assert(session.complete_pending_arrival())
	session.defer_cell_arrival = false
	var wear_range := trap.effective_armor_durability_damage_range()
	var durability_after := instance.durability
	assert(durability_after >= maxi(0, durability - wear_range.maximum) and durability_after <= maxi(0, durability - wear_range.minimum))
	assert(session.hero.health == hp)
	assert(session.take_message_events().is_empty())
	assert(session.move_by(-1, 0))
	assert(instance.durability == durability_after)

	var detection := GameSession.start_for(dungeon)
	detection.hero.perception = 100
	detection.hero.agility = 100
	assert(not detection.move_by(1, 0))
	assert(not detection.move_by(1, 0))
	assert(detection.has_pending_trap_choice())
	var rng := RandomNumberGenerator.new()
	for seed_value in range(100):
		rng.seed = seed_value
		if rng.randi_range(1, trap.check_die_sides) > 1:
			detection.trap_random.seed = seed_value
			break
	assert(not detection.resolve_pending_trap_choice("disarm"))
	assert(detection.player_pos == a)
	assert(detection.is_trap_disarmed(dungeon.edge_trap_between(a, b)))
	var failed := GameSession.start_for(dungeon)
	failed.hero.perception = 100
	failed.hero.agility = -100
	assert(not failed.move_by(1, 0))
	assert(not failed.move_by(1, 0))
	assert(not failed.resolve_pending_trap_choice("disarm"))
	assert(failed.player_pos == a and not failed.is_trap_disarmed(dungeon.edge_trap_between(a, b)))
	assert(not failed.can_disarm_trap(dungeon.edge_trap_between(a, b)))
	assert(not failed.move_by(1, 0))
	assert(not failed.resolve_pending_trap_choice("disarm"))
	assert(failed.resolve_pending_trap_choice("avoid"))
	assert(failed.is_trap_disarmed(dungeon.edge_trap_between(a, b)))

	var parameters := DungeonTrapParameters.prepare("sapper_nightmare", {"trap_weights": {"saws": 1.0}, "pattern_weights": {"edge_single": 1.0}, "distribution_id": "uniform", "density": 1.0, "danger_budget_multiplier": 10.0, "max_traps": 5, "entrance_protection_distance": 1})
	assert(parameters.ok)
	var result := DungeonTrapGenerationService.generate(copy, parameters.parameters, 17)
	assert(result.ok, str(result))
	assert(result.draft.placed_count > 0, str(result))
	var generated := DungeonTrapGenerationService.materialize_draft(copy, result.draft)
	assert(generated != null and generated.edge_traps().size() > copy.edge_traps().size())
	var layout := DungeonTrapSessionLayout.from_draft(result.draft, 17)
	var restored := DungeonTrapSessionLayout.restore(layout, copy, {}, {})
	assert(not restored.is_empty())
	assert(DungeonTrapSessionLayout.materialize(copy, restored) != null)
	var progression := load("res://data/adventure/progression.tres") as AdventureProgressionProfile
	var initial := progression.unlocked_trap_ids(1)
	print("First raid traps: ", initial)
	assert(initial.size() == 1 and "saws" not in initial)
	assert("saws" in progression.unlocked_trap_ids(100, initial))
	print("Saw trap: OK")
	quit()
