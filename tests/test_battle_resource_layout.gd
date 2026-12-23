extends SceneTree

const BattleFigureFixture = preload("res://tests/support/battle_figure_fixture.gd")

const UnlockedHeroFixture = preload("res://tests/support/unlocked_hero_fixture.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var heroes: Array[HeroState] = []
	for id in ["varg", "greb", "burolom", "luma"]:
		var hero := HeroState.new(UnlockedHeroFixture.definition(id))
		hero.agility = 100 - heroes.size()
		heroes.append(hero)
	assert(heroes[0].save_action_slots(["varg_wolf_lunge", "varg_strike_and_rebound"]))
	var monsters: Array[MonsterDefinition] = []
	for id in ["skeleton", "hunter", "skeleton", "lobar"]:
		monsters.append(MonsterCatalog.get_monster(id))
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	var combat := CombatSession.for_encounter(monsters, heroes[0], 7331, heroes)
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, heroes[0])
	var state := combat.battle_state
	for dimensions in [Vector2(1280, 800), Vector2(720, 480), Vector2(1600, 900)]:
		view.size = dimensions
		for i in range(8):
			await process_frame
		var art_rects: Array[Rect2] = []
		var bottom := view.get_node("OuterMargin/Main/BottomPanel") as Control
		for id in state.hero_ids() + state.enemy_ids():
			var portrait := view._portrait_for_id(id)
			var visible_figure := BattleFigureFixture.visible_rect(portrait)
			assert(view.get_global_rect().grow(1.0).encloses(visible_figure), str(dimensions) + " " + id + " " + str(visible_figure))
			var slot := view._figure_slots[portrait] as BattleActorView
			var bar := slot.resource_meter._battle_bar
			var art := bar._art
			var rect := art.get_global_rect()
			assert(view.get_global_rect().grow(1.0).encloses(rect), str(dimensions) + " " + id + " " + str(rect))
			assert(not bottom.get_global_rect().intersects(rect), str(dimensions) + " " + id + " " + str(rect))
			assert(rect.size.x <= slot.size.x + 0.001)
			assert(is_equal_approx(rect.size.aspect(), art.texture.get_size().aspect()))
			assert(rect.position.y >= portrait.global_position.y + BattleFigureLayout.ground_point(portrait).y)
			var marker := slot.turn_marker.get_node_or_null("ActiveTurnIndicator") as ActiveTurnIndicator
			if marker != null:
				assert(marker.scene_file_path == BattleFigureLayout.ACTIVE_TURN_INDICATOR.resource_path)
				assert(slot.resource_meter.global_position.y >= marker.get_global_rect().end.y)
			for other in art_rects:
				assert(not other.intersects(rect), str(dimensions) + " " + id + " " + str(rect) + " " + str(other))
			art_rects.append(rect)
			assert(view._turn_frame_overlays.has(id))
			assert(view._target_outlines.has(id) == (id in state.hero_ids()))
	view._continue_round()
	assert(view._round_next_actor() == "hero")
	var strike_index := view._hero_chain.find("varg_wolf_lunge")
	assert(strike_index >= 0)
	view._on_slot_selected(strike_index)
	for id in state.enemy_ids():
		var portrait := view._portrait_for_id(id)
		assert(portrait.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND)
		assert((view._figure_slots[portrait] as BattleFigureSlot).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND)
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	view._on_target_portrait_input(tap, "enemy_4")
	assert(state.round_turn_count == 1)
	assert(state.events.any(func(event: Dictionary) -> bool:
		return event.get("actor_id") == "hero" and event.get("target_id") == "enemy_4" and event.get("ability_id") == "varg_wolf_lunge"))
	view.queue_free()
	await process_frame
	print("Battle resource layout: 4x4 at three viewport sizes and touch selection OK")
	quit()
