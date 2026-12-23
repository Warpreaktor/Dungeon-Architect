extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _hero(empty_slots: bool = false) -> HeroState:
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	hero.agility = 100
	hero.energy = 0
	if empty_slots:
		assert(hero.save_action_slots(["", ""]))
	return hero


func _verify() -> void:
	for empty_slots in [false, true]:
		var hero := _hero(empty_slots)
		var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero, null, 2710)
		var battle := combat.battle_state
		assert(combat.prepare_round_combat().success)
		assert(battle.prepare_next_round() == "hero")
		var actor: BattleParticipant = battle.get_hero()
		assert(actor.is_alive() and actor.current_energy() == 0)
		assert(AbilityCatalog.has_round_action(actor, battle.create_context()) != empty_slots)
		actor.energy_cooldowns["skip_clock"] = 2
		actor.energy_resonance_turns = 2
		actor.energy_resonance_charges = 1
		var hp: int = actor.health
		var energy: int = actor.current_energy()
		var defense: int = actor.block_armor
		var snapshot: Array[String] = actor.action_chain.duplicate()
		var enemy_hp: int = battle.get_enemy().health
		var original_tick: int = battle.round_turn_count
		var original_events: int = battle.events.size()
		assert(not battle.run_round_turn("enemy", "varg_wolf_lunge", true).success)
		assert(battle.events.size() == original_events)
		var turn: Dictionary = combat.skip_round_turn()
		assert(turn.success and turn.actor_id == "hero")
		assert(actor.health == hp and actor.current_energy() == energy and actor.block_armor == defense)
		assert(actor.action_chain == snapshot)
		assert(battle.get_enemy().health == enemy_hp)
		assert(battle.round_turn_count == original_tick + 1)
		assert(actor.energy_cooldowns["skip_clock"] == 1)
		assert(actor.energy_resonance_turns == 1)
		assert(actor.energy_resonance_charges == 1)
		assert(not battle.events.slice(original_events).any(func(event: Dictionary) -> bool:
			return event.get("type") in ["attack", "block", "heal", "energy_restored", "resource_spent", "action_start", "wait"]))
		var skipped: Array = battle.events.filter(func(event: Dictionary) -> bool:
			return event.get("type") == "turn_skipped" and event.get("actor_id") == "hero")
		assert(skipped.size() == 1 and skipped[0].get("voluntary") == true)
		assert(BattleCombatLog.format_event(skipped[0], hero.definition.display_name, "Скелет").contains("пропуск хода"))
		assert(battle.prepare_next_round() == "enemy")
		assert(not battle.run_round_turn("", "", true).success)
		var enemy_turn := battle.run_round_turn()
		assert(enemy_turn.success)
		assert(battle.prepare_next_round() == "hero")
		assert(battle.round_number == 2)
		assert(BattleCheckpoint.encode(combat).get("state", {}).get("round_turn_count", -1) == battle.round_turn_count)

	var hero := _hero()
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero, null, 2711)
	assert(combat.prepare_round_combat().success)
	assert(combat.battle_state.prepare_next_round() == "hero")
	var actor := combat.battle_state.get_hero()
	actor.energy_cooldowns["skip_clock"] = 2
	var events_before: int = combat.battle_state.events.size()
	var result: Dictionary = combat.skip_round_turn()
	assert(result.success)
	assert(combat.battle_state.events.slice(events_before).any(func(event: Dictionary) -> bool:
		return event.get("type") == "turn_skipped" and event.get("voluntary") == true))
	assert(actor.energy_cooldowns["skip_clock"] == 1)
	assert(hero.energy == 0)

	var ui_hero := _hero(true)
	var ui_combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), ui_hero, null, 2712)
	var scene := load("res://scenes/ui/battle/battle_view.tscn") as PackedScene
	var view := scene.instantiate() as BattleView
	root.add_child(view)
	view.begin(ui_combat, ui_hero)
	view._continue_round()
	assert(view._round_skip_button.visible)
	assert(not view._round_skip_button.disabled)
	assert(view._hero_chain.is_empty())
	view._round_skip_button.pressed.emit()
	assert(ui_combat.battle_state.round_turn_count == 1)
	assert(ui_combat.battle_state.events.any(func(event: Dictionary) -> bool:
		return event.get("type") == "turn_skipped" and event.get("voluntary") == true))
	view.queue_free()
	print("DA-4.27.10: skip with full/empty slots, zero energy, round clocks, log, checkpoint and UI OK")
	quit()
