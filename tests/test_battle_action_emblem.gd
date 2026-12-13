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
	var wolf := HeroState.new(HeroCatalog.get_hero("varg"))
	var miner := HeroState.new(HeroCatalog.get_hero("burolom"))
	var party: Array[HeroState] = [wolf, miner]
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
	_check_attack_preparation(view, "enemy", "hero", "skeleton_rusty_slash", true)
	_check_attack_preparation(view, "hero", "enemy", "varg_strike_and_rebound", true)
	_check_attack_preparation(view, "hero", "enemy", "varg_wolf_lunge", true)
	_check_attack_preparation(view, "hero_2", "enemy", "basic_strike", true)
	_check_attack_preparation(view, "enemy", "hero", "skeleton_rusty_slash", false)
	view._cancel_playback()
	view.queue_free()
	await process_frame


func _check_attack_preparation(view: BattleView, actor_id: String, target_id: String, ability_id: String, with_start: bool) -> void:
	var actor: BattleFigureAnimator = view._impact_animators[actor_id]
	var target: BattleFigureAnimator = view._impact_animators[target_id]
	var recipient: BattleParticipant = view.current_battle_state().get_participant(target_id)
	var event := {"type": "attack" if with_start else "counter", "actor_id": actor_id, "target_id": target_id, "ability_id": ability_id,
		"damage": 1, "hp_damage": 1, "hp_after": recipient.health - 1, "hp_max": recipient.max_health}
	var group: Array[Dictionary] = []
	if with_start:
		group.append({"type": "action_start", "actor_id": actor_id, "ability_id": ability_id, "slot_index": -1})
	group.append(event)
	var enemy_action := view._is_enemy_action(event)
	actor.reset()
	target.reset()
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_clash_animation(group)
	view._playback.custom_step(view.action_emblem_seconds * 0.5)
	assert(actor.state == BattleFigureAnimator.WIND_UP)
	assert(actor.current_pose == actor.profile.resolve_pose(BattleFigureAnimator.WIND_UP, ability_id))
	assert(actor.figure.position.is_equal_approx(actor.home))
	assert(target.state == BattleFigureAnimator.IDLE)
	assert(is_instance_valid(view._action_emblem) == enemy_action)
	var rig_pose := actor._can_sample_rig(actor.current_pose)
	var rig_position: float = actor._rig_player.current_animation_position if rig_pose else 0.0
	view._playback.custom_step(view.action_emblem_seconds * 0.5 + 0.03)
	if rig_pose:
		assert(is_equal_approx(actor._rig_player.current_animation_position, rig_position), "Prepared rig must not rewind")
	assert(not is_instance_valid(view._action_emblem))
	assert(not actor.figure.position.is_equal_approx(actor.home), "Attack movement must follow the preparation without a second announcement")
	for i in range(120):
		if actor.state == BattleFigureAnimator.STRIKE:
			break
		view._playback.custom_step(0.01)
	assert(actor.state == BattleFigureAnimator.STRIKE)
	assert(target.state == BattleFigureAnimator.HURT)
	if ability_id == "varg_strike_and_rebound":
		assert(is_instance_valid(actor._motion_trail))
		assert(actor._motion_trail._clones[0].texture == actor.profile.resolve_pose(BattleFigureAnimator.WIND_UP, ability_id).texture)
	else:
		assert(not is_instance_valid(actor._motion_trail))
	view._playback.custom_step(10.0)
	assert(actor.state == BattleFigureAnimator.IDLE and target.state == BattleFigureAnimator.IDLE)
	assert(actor.figure.position.is_equal_approx(actor.home))
	assert(not is_instance_valid(actor._motion_trail))
	assert(not is_instance_valid(view._action_emblem))


func _check_player_input(as_companion: bool) -> void:
	var wolf := HeroState.new(HeroCatalog.get_hero("varg"))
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
	var slot: int = view._hero_chain.find("varg_wolf_lunge")
	assert(slot >= 0)
	view._on_slot_selected(slot)
	assert(view._selected_round_ability_id == "varg_wolf_lunge")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	view._on_target_portrait_input(tap, "enemy")
	assert(view._is_playing_back)
	var playback := view._playback
	playback.pause()
	var animator: BattleFigureAnimator = view._impact_animators[hero_id]
	playback.custom_step(0.02)
	assert(animator.state == BattleFigureAnimator.WIND_UP, "Player windup must start immediately without an emblem")
	assert(not is_instance_valid(view._action_emblem))
	assert(animator.figure.position.is_equal_approx(animator.home))
	playback.custom_step(view.action_emblem_seconds * 0.8)
	assert(animator.state == BattleFigureAnimator.WIND_UP)
	assert(animator.figure.position.is_equal_approx(animator.home))
	for i in range(10):
		if not playback.is_valid() or not is_instance_valid(view._impact_layer):
			break
		playback.custom_step(0.04)
		assert(not is_instance_valid(view._action_emblem))
	view._cancel_playback()
	view.queue_free()
	await process_frame
