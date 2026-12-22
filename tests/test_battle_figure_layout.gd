extends SceneTree

const HERO_IDS: Array[String] = ["varg", "greb", "burolom", "luma"]
const ENEMY_IDS: Array[String] = ["skeleton", "hunter", "skeleton", "lobar"]


func _initialize() -> void:
	call_deferred("_run")


func _make_view(hero_ids: Array[String], enemy_ids: Array[String], dimensions: Vector2) -> BattleView:
	var heroes: Array[HeroState] = []
	for id in hero_ids:
		var hero := HeroState.new(HeroCatalog.get_hero(id))
		hero.agility = 100
		heroes.append(hero)
	var enemies: Array[MonsterDefinition] = []
	for id in enemy_ids:
		enemies.append(MonsterCatalog.get_monster(id))
	var combat: CombatSession = CombatSession.for_encounter(enemies, heroes[0], 1255, heroes)
	var view: BattleView = load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = dimensions
	view.begin(combat, heroes[0])
	view._is_playing_back = true
	return view


func _run() -> void:
	var previous_side := 0.0
	for dimensions in [Vector2(800, 600), Vector2(1280, 800), Vector2(1600, 900)]:
		var view: BattleView = _make_view(["varg"], ["skeleton"], dimensions)
		await process_frame
		await process_frame
		_check_figures(view)
		var side := (view._hero_portrait.get_parent() as BattleFigureSlot)._side
		assert(side > previous_side)
		assert(view._hero_portrait.size.is_equal_approx(BattleFigureLayout.portrait_size(view._hero_portrait, side)))
		previous_side = side
		_check_playback(view, "hero", "enemy")
		_check_playback(view, "enemy", "hero")
		view._create_impact_layer()
		view.size = Vector2(960, 640)
		await process_frame
		await process_frame
		assert(is_equal_approx(view._impact_layer.scale.x, view._impact_layer.scale.y))
		view._clear_impact_layer()
		_check_figures(view)
		view.queue_free()
		await process_frame
	for dimensions in [Vector2(1280, 800), Vector2(800, 600), Vector2(720, 480)]:
		var single := _make_view(["varg"], ["skeleton"], dimensions)
		await process_frame
		await process_frame
		var single_size := single._enemy_portrait.size
		var single_hero_size := single._hero_portrait.size
		single.queue_free()
		await process_frame
		for hero_count in range(1, 5):
			for enemy_count in range(1, 5):
				var view: BattleView = _make_view(HERO_IDS.slice(0, hero_count), ENEMY_IDS.slice(0, enemy_count), dimensions)
				await process_frame
				await process_frame
				assert(view._enemy_portrait.size.is_equal_approx(single_size))
				assert(view._hero_portrait.size.is_equal_approx(single_hero_size))
				assert(is_equal_approx(view._figure_slots[view._hero_portrait]._side, view._figure_slots[view._enemy_portrait]._side))
				_check_figures(view)
				_check_teams(view)
				if enemy_count > 1:
					var front := view._portrait_for_id(view.current_battle_state().enemy_ids()[-1])
					assert(front.get_parent()._depth >= view._enemy_portrait.get_parent()._depth or not front.has_meta(&"combat_figure"))
				if hero_count == 4 and enemy_count == 4:
					_check_idle_texture(view._portrait_for_id("hero_2"), HeroCatalog.get_hero("greb").combat_visual_profile)
					assert(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID).texture == view._enemy_texture(MonsterCatalog.get_monster("hunter")))
					assert(view._portrait_for_id("enemy_3").has_meta(&"combat_figure"))
					assert(view._turn_frame_overlays["hero"].get_node_or_null("ActiveTurnIndicator") != null)
					assert(view._turn_frame_overlays["hero_2"].get_node_or_null("ActiveTurnIndicator") != null)
					_check_idle_texture(view._portrait_for_id("hero_3"), HeroCatalog.get_hero("burolom").combat_visual_profile)
					assert(view._turn_frame_overlays["hero_3"].get_node_or_null("ActiveTurnIndicator") != null)
					_check_idle_texture(view._portrait_for_id("hero_4"), HeroCatalog.get_hero("luma").combat_visual_profile)
					assert(view._turn_frame_overlays["hero_4"].get_node_or_null("ActiveTurnIndicator") != null)
					_check_playback(view, "hero_3", "enemy_3")
					_check_playback(view, "enemy_3", "hero_3")
					_check_playback(view, "enemy_3", "hero")
				view.queue_free()
				await process_frame
	for hero_id in ["greb", "burolom", "luma"]:
		for dimensions in [Vector2(1280, 800), Vector2(720, 480)]:
			var hero_view := _make_view([hero_id], ["skeleton"], dimensions)
			await process_frame
			await process_frame
			_check_figures(hero_view, hero_id)
			_check_playback(hero_view, "hero", "enemy")
			_check_playback(hero_view, "enemy", "hero")
			hero_view.queue_free()
			await process_frame
	await _check_fallen_height()
	var legacy: BattleView = _make_view(["luma"], ["hunter"], Vector2(1280, 800))
	await process_frame
	await process_frame
	assert(legacy._has_combat_figures())
	_check_idle_texture(legacy._hero_portrait, HeroCatalog.get_hero("luma").combat_visual_profile)
	assert(legacy._enemy_portrait.texture == legacy._enemy_texture(MonsterCatalog.get_monster("hunter")))
	assert(legacy._turn_frame_overlays["hero"].get_node_or_null("ActiveTurnIndicator") != null)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	hero.agility = 100
	legacy.begin(CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero), hero)
	legacy._is_playing_back = true
	await process_frame
	await process_frame
	_check_figures(legacy)
	legacy.queue_free()
	await process_frame
	quit()


func _check_fallen_height() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(800, 600), Vector2(1600, 900)]:
		var single := _make_view(["varg"], ["fallen_hero"], dimensions)
		await process_frame
		await process_frame
		var expected_height := BattleFigureLayout.visual_rect(single._enemy_portrait).size.y
		single.queue_free()
		await process_frame
		var group := _make_view(["varg"], ["skeleton", "fallen_hero", "skeleton"], dimensions)
		await process_frame
		await process_frame
		var fallen := group._portrait_for_id(group.current_battle_state().enemy_ids()[1])
		var skeleton := group._enemy_portrait
		var rect := BattleFigureLayout.visual_rect(fallen)
		assert(is_equal_approx(rect.size.y, expected_height))
		assert(absf(BattleFigureLayout.reference_height(fallen, fallen.get_meta(&"combat_profile")) - BattleFigureLayout.reference_height(skeleton, skeleton.get_meta(&"combat_profile"))) < 1.0)
		rect = _visible_figure(fallen)
		assert(group.get_global_rect().grow(1.0).encloses(rect))
		group._create_impact_layer()
		var animator: BattleFigureAnimator = group._impact_animators[group.current_battle_state().enemy_ids()[1]]
		assert(absf(animator.reference_height - BattleFigureLayout.reference_height(fallen, fallen.get_meta(&"combat_profile"))) < 1.0)
		group._clear_impact_layer()
		group.queue_free()
		await process_frame


func _visible_figure(portrait: TextureRect) -> Rect2:
	var profile := BattleFigureLayout.combat_profile(portrait)
	var rect := BattleFigureLayout.visual_rect(portrait)
	if profile == null or not profile.uses_idle_rig():
		return Rect2(portrait.global_position + rect.position, rect.size)
	var rig := portrait.get_node("CombatIdleViewport").get_child(0) as Node2D
	var frame := profile.idle_render_frame()
	var art := BattleRigCanvas.artwork_bounds(rig)
	assert(art.has_area() and frame.encloses(art))
	var factor := rect.size / frame.size
	return Rect2(portrait.global_position + rect.position + (art.position - frame.position) * factor, art.size * factor)


func _check_teams(view: BattleView) -> void:
	for ids in [view.current_battle_state().hero_ids(), view.current_battle_state().enemy_ids()]:
		var previous := Rect2()
		for id in ids:
			var portrait: TextureRect = view._portrait_for_id(id)
			var slot_side := (portrait.get_parent() as BattleFigureSlot)._side
			assert(portrait.size.is_equal_approx(BattleFigureLayout.portrait_size(portrait, slot_side)))
			var visual := _visible_figure(portrait)
			assert(view.get_global_rect().grow(1.0).encloses(visual))
			var slot: Control = portrait.get_parent()
			assert(not previous.intersects(slot.get_global_rect()))
			var team: Control = view._hero_party.get_parent() if ids[0] == "hero" else view._enemy_party.get_parent()
			assert(team.get_global_rect().grow(2.0).encloses(slot.get_global_rect()))
			if previous.has_area():
				assert(slot.get_global_rect().position.x - previous.end.x >= 0.0)
			previous = slot.get_global_rect()


func _check_idle_texture(portrait: TextureRect, profile: CombatVisualProfile) -> void:
	var texture := portrait.texture as AtlasTexture
	assert(texture != null)
	var pose := profile.resolve_pose(&"idle")
	if profile.uses_idle_rig() or pose.has_scene_layout():
		var expected_scene := profile.idle_rig if profile.uses_idle_rig() else pose.rig_scene
		var viewport := portrait.get_node_or_null("CombatIdleViewport") as SubViewport
		assert(viewport != null and viewport.get_child_count() == 1)
		assert(viewport.get_child(0).scene_file_path == expected_scene.resource_path)
		assert(texture.atlas == viewport.get_texture())
	else:
		assert(texture.atlas == pose.texture)


func _check_figures(view: BattleView, hero_id: String = "varg") -> void:
	var hero_profile: CombatVisualProfile = HeroCatalog.get_hero(hero_id).combat_visual_profile
	var enemy_profile: CombatVisualProfile = MonsterCatalog.get_monster("skeleton").combat_visual_profile
	var ground: Array[Vector2] = []
	for pair in [[view._hero_portrait, hero_profile], [view._enemy_portrait, enemy_profile]]:
		var portrait: TextureRect = pair[0]
		var profile: CombatVisualProfile = pair[1]
		_check_idle_texture(portrait, profile)
		assert(not portrait.flip_h)
		var rect: Rect2 = BattleFigureLayout.visual_rect(portrait)
		assert(Rect2(Vector2.ZERO, portrait.size).grow(1.0).encloses(rect))
		ground.append(portrait.global_position + BattleFigureLayout.ground_point(portrait))
		var slot := portrait.get_parent() as Control
		assert(absf(ground[-1].x - slot.get_global_rect().get_center().x) < 1.0)
		var meter := view._hero_health_meter if portrait == view._hero_portrait else view._enemy_health_meter
		assert(slot is BattleActorView)
		assert((slot as BattleActorView).resource_meter == meter)
		assert(meter.get_parent() == slot)
		assert(meter.global_position.y >= ground[-1].y)
		assert(absf(ground[-1].x - meter.get_global_rect().get_center().x) < 2.0)
		rect = _visible_figure(portrait)
		assert(view.get_global_rect().grow(1.0).encloses(rect))
	assert(absf(ground[0].y - ground[1].y) <= maxf(view._figure_slots[view._hero_portrait]._side, view._figure_slots[view._enemy_portrait]._side) * BattleFigureLayout.DEPTH_FRACTION + 2.0)
	assert(ground[0].x < ground[1].x)
	assert(not (view._hero_portrait.get_parent() as Control).get_global_rect().intersects((view._enemy_portrait.get_parent() as Control).get_global_rect()))


func _check_playback(view: BattleView, actor_id: String, target_id: String) -> void:
	var state: BattleState = view.current_battle_state()
	var rng_state: int = state.rng.state
	var events: int = state.events.size()
	var target_actor: BattleParticipant = state.get_participant(target_id)
	var health: int = target_actor.health
	var hud_rect: Rect2 = view._enemy_health_meter.get_global_rect()
	var hero_hud_rect: Rect2 = view._hero_health_meter.get_global_rect()
	var chain_rect: Rect2 = view._sequence_slots.get_global_rect()
	view._create_impact_layer()
	var attacker: TextureRect = view._impact_portraits[actor_id]
	var target: TextureRect = view._impact_portraits[target_id]
	assert(attacker.texture == view._portrait_for_id(actor_id).texture)
	assert(attacker.global_position.is_equal_approx(view._portrait_for_id(actor_id).global_position))
	assert(target.global_position.is_equal_approx(view._portrait_for_id(target_id).global_position))
	var origin: Vector2 = attacker.position
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_single_attack({"type": "attack", "actor_id": actor_id, "target_id": target_id, "ability_id": "basic_strike", "damage": 1, "hp_after": health - 1, "hp_max": target_actor.max_health})
	view._playback.custom_step(view.clash_windup_seconds + 0.01)
	assert(attacker.z_index > target.z_index and target.z_index > 0)
	assert(not attacker.position.is_equal_approx(origin))
	assert(view._enemy_health_meter.get_global_rect() == hud_rect)
	assert(view._hero_health_meter.get_global_rect() == hero_hud_rect)
	assert(view._sequence_slots.get_global_rect() == chain_rect)
	view._playback.custom_step(10.0)
	assert(attacker.position.is_equal_approx(origin))
	assert(attacker.z_index == 0 and target.z_index == 0)
	assert(state.rng.state == rng_state and state.events.size() == events and target_actor.health == health)
	view._clear_impact_layer()
	assert(view._hero_portrait.modulate.a == 1.0)
