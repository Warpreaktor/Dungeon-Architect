extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var normal := await _play(0.025)
	var accelerated := await _play(20.0)
	assert(normal == accelerated)
	print("Durability and Energy playback: identical model after normal and accelerated playback")
	quit()


func _play(step: float) -> Dictionary:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(dungeon, "greb")
	assert(session._receive_item("sword", 1) == 1)
	var weapon_id := session.equipment_instance_id("main_hand")
	var weapon := session.item_instance(weapon_id)
	var maximum := weapon.durability
	var hero := session.hero
	hero.energy = 1
	hero.agility = 100
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero, null, 123)
	var state := combat.battle_state
	var actor := state.get_hero()
	var enemy := state.get_enemy()
	actor.accuracy_bonus = 100
	enemy.defense = 0
	enemy.base_dodge_percent = 0
	enemy.agility = 0
	enemy.health = 1000
	enemy.max_health = 1000
	enemy._base_max_health = 1000
	var view := load("res://scenes/ui/battle/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	view._is_playing_back = true
	var special: String = actor.personal_ability_ids[0]
	var outcome := state.execute_ability("hero", "enemy", special)
	assert(outcome.success and actor.current_energy() == 0)
	var chance := ItemDurabilityService.wear_parameters(ItemCatalog.get_item("sword")).x
	for seed_value in range(10000):
		state.rng.seed = seed_value
		BattleMath.RULES.hit_zones.choose_zone(state.rng)
		if state.rng.randi_range(1, 100) <= chance:
			state.rng.seed = seed_value
			break
	var attack := state.execute_ability("hero", "enemy", MonsterWeaponStrike.ability_id("sword"))
	assert(attack.success)
	assert(attack.events.any(func(event: Dictionary) -> bool: return event.type == "weapon_wear" and event.amount > 0))
	combat.sync_hero_results()
	assert(hero.energy == 0 and weapon.durability < maximum)
	var before := session.party_state_snapshot()
	var rng_before := state.rng.state
	var events_before := state.events.duplicate(true)
	var events: Array[Dictionary] = []
	events.append_array(outcome.events)
	events.append_array(attack.events)
	for playback_index in range(2):
		view._create_impact_layer()
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_clash_animation(events)
		var complete := false
		for index in range(3000):
			if not view._playback.custom_step(step):
				complete = true
				break
		assert(complete)
		view._cancel_playback()
		view._is_playing_back = true
		combat.sync_hero_results()
		assert(session.party_state_snapshot() == before)
		assert(state.rng.state == rng_before and state.events == events_before)
	var result := {"energy": hero.energy, "durability": weapon.durability, "enemy_hp": enemy.health, "events": events_before, "rng": rng_before}
	view.queue_free()
	await process_frame
	return result
