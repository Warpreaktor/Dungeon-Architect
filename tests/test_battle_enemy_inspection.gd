extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _assert_empty(view: BattleView) -> void:
	assert(view._active_enemy_card._portrait.texture == null)
	assert(view._active_enemy_card._portrait.tooltip_text.is_empty())
	assert(view._active_enemy_card._stats_grid.get_child_count() == 0)
	assert(view._enemy_abilities.get_child_count() == 0)


func _assert_actor(view: BattleView, actor_id: String) -> void:
	var state := view.current_battle_state()
	var actor := state.get_participant(actor_id)
	var card := view._active_enemy_card
	var definition := state.enemy_definition_for(actor_id)
	assert(card._portrait.texture == view._enemy_texture(definition))
	assert(card._portrait.tooltip_text == view._enemy_name_for_id(actor_id))
	var entries := card._stat_entries(actor)
	assert(card._stats_grid.get_child_count() == entries.size())
	for index in range(entries.size()):
		var button := card._stats_grid.get_child(index) as Button
		assert(button.text == str(entries[index].value) + str(entries[index].suffix))
	var abilities := AbilityCatalog.known_ability_ids(actor)
	assert(view._enemy_abilities.get_child_count() == abilities.size())
	for index in range(abilities.size()):
		var button := view._enemy_abilities.get_child(index) as Button
		assert(button.tooltip_text == BattleAbilityTooltip.describe(AbilityCatalog.get_ability(abilities[index]), actor, -1))


func _run() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var skeleton := MonsterCatalog.get_monster("skeleton")
	var enemies: Array[MonsterDefinition] = [skeleton, skeleton, skeleton]
	var combat := CombatSession.for_encounter(enemies, hero, 1255)
	var view := (load("res://scenes/ui/battle/battle_view.tscn") as PackedScene).instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, hero)
	view._is_playing_back = true
	await process_frame
	await process_frame
	var state := combat.battle_state
	var first: String = state.enemy_ids()[0]
	var second: String = state.enemy_ids()[1]
	var third: String = state.enemy_ids()[2]
	state.get_participant(second).strength += 3
	state.get_participant(third).agility += 4
	_assert_empty(view)
	view._show_turn_frame(third)
	_assert_empty(view)
	var first_portrait := view._portrait_for_id(first)
	var second_portrait := view._portrait_for_id(second)
	var third_portrait := view._portrait_for_id(third)
	var first_slot := view._figure_slots[first_portrait]
	var second_slot := view._figure_slots[second_portrait]
	first_slot.mouse_entered.emit()
	_assert_actor(view, first)
	first_slot.mouse_exited.emit()
	view._finish_enemy_hover(first)
	_assert_empty(view)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	second_portrait.gui_input.emit(click)
	_assert_actor(view, second)
	assert(view._selected_enemy_id == second)
	view._show_turn_frame(first)
	_assert_actor(view, second)
	first_portrait.mouse_entered.emit()
	_assert_actor(view, first)
	first_portrait.mouse_exited.emit()
	view._finish_enemy_hover(first)
	_assert_actor(view, second)
	second_slot.mouse_entered.emit()
	_assert_actor(view, second)
	var tap := InputEventScreenTouch.new()
	tap.index = 0
	tap.pressed = true
	third_portrait.gui_input.emit(tap)
	_assert_actor(view, third)
	assert(view._selected_enemy_id == third)
	view._set_extra_enemy_health(third, 0, state.get_participant(third).max_health)
	_assert_empty(view)
	assert(view._selected_enemy_id.is_empty())
	third_portrait.mouse_entered.emit()
	_assert_empty(view)
	view._show_turn_frame(second)
	_assert_empty(view)
	first_portrait.gui_input.emit(click)
	_assert_actor(view, first)
	view._display_phase_event({"type": "status_tick", "target_id": first, "damage": view._visible_enemy_hp})
	_assert_empty(view)
	first_portrait.gui_input.emit(click)
	_assert_empty(view)
	second_portrait.gui_input.emit(click)
	_assert_actor(view, second)
	view._is_playing_back = false
	state.get_participant(second).health = 0
	view._refresh_active_enemy_card()
	_assert_empty(view)
	var next_combat := CombatSession.for_encounter(enemies, hero, 1256)
	view.begin(next_combat, hero)
	view._is_playing_back = true
	_assert_empty(view)
	view.queue_free()
	await process_frame
	print("Enemy inspection: empty start, hover, pin, turn independence, death and reset OK")
	quit()
