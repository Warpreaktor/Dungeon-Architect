extends SceneTree

const HERO_IDS: Array[String] = ["varg", "petushan", "burolom", "luma"]
const ENEMY_IDS: Array[String] = ["skeleton", "skeleton", "skeleton", "fallen_hero"]


func _initialize() -> void:
	call_deferred("_run")


func _make_view(hero_count: int, enemy_count: int, dimensions: Vector2) -> BattleView:
	var heroes: Array[HeroState] = []
	for id in HERO_IDS.slice(0, hero_count):
		heroes.append(HeroState.new(HeroCatalog.get_hero(id)))
	var enemies: Array[MonsterDefinition] = []
	for id in ENEMY_IDS.slice(0, enemy_count):
		enemies.append(MonsterCatalog.get_monster(id))
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = dimensions
	view.begin(CombatSession.for_encounter(enemies, heroes[0], 7331, heroes), heroes[0])
	view._is_playing_back = true
	return view


func _settle() -> void:
	for i in range(5):
		await process_frame


func _geometry(view: BattleView) -> Dictionary:
	var result: Dictionary = {}
	var state := view.current_battle_state()
	for id in state.hero_ids() + state.enemy_ids():
		var portrait := view._portrait_for_id(id)
		if portrait == null:
			continue
		var visual := BattleFigureLayout.visual_rect(portrait)
		visual.position += portrait.global_position
		assert(view.get_global_rect().grow(1.0).encloses(visual), "Figure outside viewport: " + id)
		result[id] = [portrait.size, portrait.global_position + BattleFigureLayout.ground_point(portrait)]
	return result


func _check_slots(view: BattleView) -> void:
	for party in [view._hero_party, view._enemy_party]:
		var index := 0
		var previous_x := -INF
		for child in party.get_children():
			if not child is PanelContainer:
				continue
			var empty: Control = view._formation_placeholders[child]
			assert(child.visible != empty.visible)
			var cell: Control = child if child.visible else empty
			assert(cell.global_position.x > previous_x)
			previous_x = cell.global_position.x
			index += 1
		assert(index == HeroPartyRules.MAX_PARTY_SIZE)


func _check_return(view: BattleView) -> void:
	view._create_impact_layer()
	var attacker: BattleFigureAnimator = view._impact_animators["hero"]
	var target: BattleFigureAnimator = view._impact_animators["enemy_4"]
	var origin := attacker.figure.position
	var target_origin := target.figure.position
	assert(attacker.figure.size.is_equal_approx(view._hero_portrait.size))
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_single_attack({"type": "attack", "actor_id": "hero", "target_id": "enemy_4", "ability_id": "varg_strike_and_rebound", "damage": 1, "hp_damage": 1, "hp_after": 1, "hp_max": 6})
	for i in range(120):
		if attacker.state == BattleFigureAnimator.STRIKE:
			break
		view._playback.custom_step(0.01)
	assert(attacker.state == BattleFigureAnimator.STRIKE)
	assert(not attacker.figure.position.is_equal_approx(origin))
	view._playback.custom_step(10.0)
	assert(attacker.figure.position.is_equal_approx(origin))
	assert(target.figure.position.is_equal_approx(target_origin))
	view._clear_impact_layer()


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(1600, 900)]:
		var full := _make_view(4, 4, dimensions)
		await _settle()
		var expected := _geometry(full)
		assert(expected.size() == 8)
		assert(full._figure_slots[full._hero_portrait]._side > 160.0)
		_check_slots(full)
		_check_return(full)
		assert(_geometry(full) == expected)
		full._extra_hero_views["hero_2"].hide()
		full._extra_enemy_views[BattleState.SUPPORT_ENEMY_ID].hide()
		full._layout_party_cards()
		await _settle()
		_check_slots(full)
		var remaining := _geometry(full)
		for id in remaining:
			assert(remaining[id][0].is_equal_approx(expected[id][0]))
			assert(remaining[id][1].is_equal_approx(expected[id][1]))
		full.queue_free()
		await process_frame
		for hero_count in range(1, 5):
			for enemy_count in range(1, 5):
				var view := _make_view(hero_count, enemy_count, dimensions)
				await _settle()
				_check_slots(view)
				var actual := _geometry(view)
				assert(actual.size() == hero_count + enemy_count)
				for id in actual:
					assert(actual[id][0].is_equal_approx(expected[id][0]), "Figure size: " + id)
					assert(actual[id][1].is_equal_approx(expected[id][1]), "Slot position: %s %s %s %s expected %s actual %s" % [dimensions, hero_count, enemy_count, id, expected[id][1], actual[id][1]])
				view.queue_free()
				await process_frame
	print("Fixed battle formation: OK")
	quit()
