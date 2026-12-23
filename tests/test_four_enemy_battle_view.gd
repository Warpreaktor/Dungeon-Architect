extends SceneTree


const HERO_IDS: Array[String] = ["varg", "greb", "burolom", "luma"]
const MONSTER_IDS: Array[String] = ["skeleton", "hunter", "skeleton", "lobar"]


func _initialize() -> void:
	call_deferred("_run")


func _make_view(hero_count: int, enemy_count: int, viewport_size: Vector2) -> BattleView:
	var heroes: Array[HeroState] = []
	for index in range(hero_count):
		var hero := HeroState.new(HeroCatalog.get_hero(HERO_IDS[index]))
		assert(hero.personal_armament != null)
		hero.agility = 100 - index
		heroes.append(hero)
	var monsters: Array[MonsterDefinition] = []
	for index in range(enemy_count):
		monsters.append(MonsterCatalog.get_monster(MONSTER_IDS[index]))
	var combat: CombatSession = CombatSession.for_encounter(monsters, heroes[0], 7331, heroes)
	assert(combat != null)
	var view: BattleView = load("res://scenes/ui/battle/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = viewport_size
	view.begin(combat, heroes[0])
	view._is_playing_back = true
	return view


func _check_attack_animation(view: BattleView) -> void:
	var state: BattleState = view.current_battle_state()
	var actor_id: String = "hero_4"
	var target_id: String = "enemy_4"
	var target: BattleParticipant = state.get_participant(target_id)
	var original_health: int = target.health
	var original_rng: int = state.rng.state
	var event_count: int = state.events.size()
	view._create_impact_layer()
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_single_attack({"type": "attack", "actor_id": actor_id, "target_id": target_id,
		"ability_id": "basic_strike", "damage": 1, "hp_after": original_health - 1,
		"hp_max": target.max_health})
	view._playback.custom_step(10.0)
	assert(view._extra_enemy_hp[target_id] == original_health - 1)
	assert(view._extra_enemy_hp["enemy_3"] == state.get_participant("enemy_3").health)
	assert(target.health == original_health and state.rng.state == original_rng and state.events.size() == event_count)
	view._clear_impact_layer()
	view._is_playing_back = false
	view._continue_round()
	assert(view._round_next_actor() == "hero")
	var strike_index: int = view._hero_chain.find("varg_wolf_lunge")
	assert(strike_index >= 0)
	view._on_slot_selected(strike_index)
	var event: InputEvent
	if view.size.x < 1000.0:
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		event = touch
	else:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = true
		event = mouse
	view._on_target_portrait_input(event, "enemy_4")
	assert(state.round_turn_count == 1)
	assert(state.events.any(func(e: Dictionary) -> bool:
		return e.get("actor_id") == "hero" and e.get("target_id") == "enemy_4" and e.get("ability_id") == "varg_wolf_lunge"))


func _check_editor_encounter() -> void:
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	await process_frame
	var dungeon: DungeonMap = DungeonMap.create_blank(7, 7)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 5, 5))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": MONSTER_IDS[0]}))
	var entity: Dictionary = dungeon.entities_at(3, 2)[0]
	assert(dungeon.set_monster_party(str(entity["id"]), MONSTER_IDS))
	assert(dungeon.set_monster_loot(str(entity["id"]), ["gold"], 7))
	editor.call("_set_map", dungeon)
	editor.call("_start_play_mode")
	var session: GameSession = editor.get("game_session") as GameSession
	assert(session != null)
	session.trap_random.seed = 7331
	session.hero.agility = 100
	session.hero.strength = 100
	editor.call("_try_move_player", 1, 0)
	for _frame in range(240):
		if editor.get("_battle_view") != null:
			break
		await physics_frame
	var view: BattleView = editor.get("_battle_view") as BattleView
	assert(view != null and session.has_pending_encounter())
	var state: BattleState = view.current_battle_state()
	assert(state.enemy_ids().size() == 4)
	view._is_playing_back = true
	var victories: int = session.loot_victories
	var gold_before: int = session.gold
	for index in range(3):
		state.get_participant(state.enemy_ids()[index]).health = 0
		state.update_outcome()
		assert(not state.is_victory and session.has_pending_encounter())
	var last_id: String = state.enemy_ids()[3]
	var last: BattleParticipant = state.get_participant(last_id)
	last.health = 1
	last.defense = 0
	last.base_dodge_percent = 0
	last.agility = 0
	var hero: BattleParticipant = state.get_hero()
	hero.accuracy_bonus = 1000
	var ability_id: String = AbilityCatalog.round_hero_ability_ids(hero).front()
	assert(view._run_session_action(GameAction.new(GameAction.Kind.BATTLE_NEXT)).battle_next_actor == hero.participant_id)
	assert(AbilityCatalog.round_hero_unavailable_reason(hero, ability_id).is_empty())
	var result: GameActionResult = view._run_session_action(GameAction.battle_turn(last_id, ability_id))
	assert(result.accepted and result.battle_finished and state.is_victory)
	assert(not session.has_pending_encounter())
	assert(session.loot_victories == victories + 1 and session.gold == gold_before + 7)
	view.battle_won.emit()
	assert(editor.get("_battle_view") == null)
	editor.call("_finish_combat")
	assert(session.loot_victories == victories + 1 and session.gold == gold_before + 7)
	var canvas: DungeonCanvas = editor.get("_canvas")
	if canvas.is_player_moving():
		await canvas.player_step_finished
	editor.call("_stop_play_mode", false)
	editor.queue_free()
	await process_frame


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(720, 480)]:
		var view := _make_view(4, 4, dimensions)
		await process_frame
		await process_frame
		var state := view.current_battle_state()
		assert(state.hero_ids().size() == 4 and state.enemy_ids().size() == 4)
		_check_attack_animation(view)
		view.queue_free()
		await process_frame
	await _check_editor_encounter()
	print("Four enemy battle: input, event routing and rewards OK")
	quit()
