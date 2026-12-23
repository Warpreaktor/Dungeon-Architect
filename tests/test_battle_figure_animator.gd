extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _make_view(heroes: Array[String], monsters: Array[String]) -> BattleView:
	var members: Array[HeroState] = []
	for id in heroes:
		var hero := HeroState.new(HeroCatalog.get_hero(id))
		hero.agility = 100
		members.append(hero)
	var enemies: Array[MonsterDefinition] = []
	for id in monsters:
		enemies.append(MonsterCatalog.get_monster(id))
	var combat: CombatSession = CombatSession.for_encounter(enemies, members[0], 1014, members)
	var view: BattleView = load("res://scenes/ui/battle/battle_view.tscn").instantiate()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, members[0])
	view._is_playing_back = true
	return view


func _event(view: BattleView, actor: String, target: String, damage: int = 1, dodged: bool = false) -> Dictionary:
	var recipient: BattleParticipant = view.current_battle_state().get_participant(target)
	return {"type": "attack", "actor_id": actor, "target_id": target, "ability_id": "basic_strike",
		"damage": damage, "hp_damage": damage, "hp_after": recipient.health - damage,
		"hp_max": recipient.max_health, "dodged": dodged}


func _run() -> void:
	var view: BattleView = _make_view(["varg", "greb"], ["skeleton", "skeleton"])
	await process_frame
	await process_frame
	view._create_impact_layer()
	var state: BattleState = view.current_battle_state()
	var before: Array = [state.rng.state, state.events.duplicate(true), state.get_hero().health, state.get_enemy().health]
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_single_attack(_event(view, "hero", "enemy"))
	view._queue_single_attack(_event(view, "hero", BattleState.SUPPORT_ENEMY_ID))
	view._playback.custom_step(20.0)
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_single_attack(_event(view, "hero", "enemy"))
	view._playback.custom_step(view.clash_windup_seconds * 0.5)
	view._cancel_playback()
	assert(state.rng.state == before[0] and state.events == before[1])
	assert(state.get_hero().health == before[2] and state.get_enemy().health == before[3])
	assert(view._impact_layer == null and view._impact_animators.is_empty())
	assert(not view._is_playing_back)
	view._create_impact_layer()
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_single_attack(_event(view, "hero", "enemy"))
	view._playback.custom_step(view.clash_windup_seconds * 0.5)
	view.queue_free()
	await process_frame
	await process_frame
	quit()
