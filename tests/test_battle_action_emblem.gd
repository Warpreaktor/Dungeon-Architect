extends SceneTree


func _initialize() -> void:
	call_deferred("_check")


func _check() -> void:
	var skeleton: BattleParticipant = BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	var attack: AbilityDefinition = AbilityCatalog.get_ability("skeleton_rusty_slash")
	var curse: AbilityDefinition = AbilityCatalog.get_ability("skeleton_grave_stare")
	assert(BattleActionEmblem.effect_for(attack) == BattleActionEmblem.Effect.ATTACK)
	assert(BattleActionEmblem.effect_for(curse) == BattleActionEmblem.Effect.CURSE)
	assert(BattleActionEmblem.effect_for(AbilityCatalog.get_ability("guard")) == BattleActionEmblem.Effect.DEFENSE)
	assert(BattleActionEmblem.effect_for(null) == BattleActionEmblem.Effect.ATTACK)
	var healing := AbilityDefinition.new()
	healing.category = AbilityDefinition.Category.SUPPORT
	var effect := AbilityEffectDefinition.new()
	effect.kind = AbilityEffectDefinition.Kind.HEAL
	healing.effects.append(effect)
	assert(BattleActionEmblem.effect_for(healing) == BattleActionEmblem.Effect.HEAL)
	assert(BattleActionEmblem.effect_for(AbilityDefinition.new()) == BattleActionEmblem.Effect.ATTACK)
	var source := TextureRect.new()
	source.size = Vector2(78, 78)
	root.add_child(source)
	var frame: Texture2D = AbilityIconCatalog.style_for_actor(skeleton).frame_for_rank(MonsterDefinition.Rank.COMMON)
	assert(frame != null)
	for bounds in [Vector2(720, 480), Vector2(1280, 800)]:
		for point in [Vector2(0, 0), bounds - source.size]:
			source.position = point
			var emblem := BattleActionEmblem.new()
			root.add_child(emblem)
			emblem.configure(attack, skeleton, source, bounds)
			assert(Rect2(Vector2.ZERO, bounds).encloses(Rect2(emblem.position, emblem.size)))
			assert(emblem._caption.text == attack.display_name)
			assert(emblem._icon.texture == AbilityIconCatalog.art_for(attack))
			assert(emblem._icon._frame.texture == frame)
			assert(emblem._ink == AbilityIconCatalog.style_for_actor(skeleton).attack_glow)
			assert(emblem.mouse_filter == Control.MOUSE_FILTER_IGNORE)
			assert(emblem.modulate.a == 0.0)
			emblem.advance(0.45)
			assert(is_equal_approx(emblem.modulate.a, 1.0))
			emblem.advance(1.0)
			assert(is_zero_approx(emblem.modulate.a))
			assert(source.position == point)
			emblem.queue_free()
	var fallback := BattleActionEmblem.new()
	root.add_child(fallback)
	fallback.configure(null, skeleton, source, Vector2(720, 480))
	assert(fallback._caption.text == "Атака")
	assert(fallback._icon.texture == BattleAbilitySlot.ATTACK_ICON)
	assert(fallback._effect == BattleActionEmblem.Effect.ATTACK)
	fallback.queue_free()
	source.queue_free()
	await process_frame
	await _check_playback()
	await _check_player_input(false)
	await _check_player_input(true)
	print("Battle action emblem: effects, frame, adaptive bounds and progress OK")
	quit()


func _check_playback() -> void:
	var wolf := HeroState.new(HeroCatalog.get_hero("volcha"))
	var rooster := HeroState.new(HeroCatalog.get_hero("petushan"))
	var party: Array[HeroState] = [wolf, rooster]
	var monster := MonsterCatalog.get_monster("skeleton")
	var combat := CombatSession.new(monster, wolf, null, 123, party)
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, wolf)
	await process_frame
	view._create_impact_layer()
	for actor_id in combat.battle_state.hero_ids() + combat.battle_state.enemy_ids():
		for kind in ["action_start", "attack", "counter"]:
			var event := {"actor_id": actor_id, "type": kind, "ability_id": "skeleton_rusty_slash"}
			view._show_clash_ability(event)
			assert(is_instance_valid(view._action_emblem) == (actor_id in combat.battle_state.enemy_ids()))
			view._clear_action_emblem()
			view._playback = view.create_tween()
			view._playback.pause()
			view._queue_action_emblem(event)
			var completed: Array[bool] = [false]
			view._playback.tween_callback(func() -> void: completed[0] = true)
			view._playback.custom_step(view.action_emblem_seconds * 0.5)
			assert(is_instance_valid(view._action_emblem) == (actor_id in combat.battle_state.enemy_ids()))
			assert(completed[0] == (actor_id in combat.battle_state.hero_ids()))
			view._playback.kill()
			view._clear_action_emblem()
	for actor_id in combat.battle_state.hero_ids() + combat.battle_state.enemy_ids():
		var group: Array[Dictionary] = [
			{"type": "turn", "actor_id": actor_id, "slot_index": -1},
			{"type": "action_start", "actor_id": actor_id, "ability_id": "skeleton_rusty_slash", "slot_index": -1}]
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_clash_animation(group)
		var completed: Array[bool] = [false]
		view._playback.tween_callback(func() -> void: completed[0] = true)
		view._playback.custom_step(view.clash_idle_seconds + 0.01)
		assert(not completed[0])
		view._playback.custom_step(view.action_emblem_seconds + view.clash_windup_seconds + view.clash_hold_seconds + view.clash_idle_seconds + 0.5)
		assert(completed[0])
		view._playback.kill()
		view._clear_action_emblem()
	view._cancel_playback()
	view.queue_free()
	await process_frame


func _check_player_input(as_companion: bool) -> void:
	var wolf := HeroState.new(HeroCatalog.get_hero("volcha"))
	assert(wolf.equip_item(ItemCatalog.get_item("dagger")))
	wolf.agility = 100
	var party: Array[HeroState] = [wolf]
	if as_companion:
		party.push_front(HeroState.new(HeroCatalog.get_hero("petushan")))
	var hero_id: String = "hero_2" if as_companion else "hero"
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), party[0], null, 123, party)
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, party[0])
	await process_frame
	await process_frame
	assert(view._round_next_actor() == hero_id)
	var slot: int = view._hero_chain.find("volcha_wolf_lunge")
	assert(slot >= 0)
	view._on_slot_selected(slot)
	assert(view._selected_round_ability_id == "volcha_wolf_lunge")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	view._on_target_portrait_input(tap, "enemy")
	assert(view._is_playing_back)
	var playback := view._playback
	playback.pause()
	var animator: BattleFigureAnimator = view._impact_animators[hero_id]
	playback.custom_step(0.02)
	assert(animator.state == BattleFigureAnimator.WIND_UP, "Player attack must start without announcement delay")
	assert(not is_instance_valid(view._action_emblem))
	for i in range(10):
		if not playback.is_valid() or not is_instance_valid(view._impact_layer):
			break
		playback.custom_step(0.04)
		assert(not is_instance_valid(view._action_emblem))
	view._cancel_playback()
	view.queue_free()
	await process_frame
