extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var heroes: Array[HeroState] = []
	for id in ["volcha", "petushan", "burolom", "luma"]:
		var member := HeroState.new(HeroCatalog.get_hero(id), false)
		member.agility = 100
		assert(member.personal_armament != null)
		assert(member.equipped_weapon_id.is_empty())
		heroes.append(member)
	var enemies: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton"), MonsterCatalog.get_monster("fallen_hero"), MonsterCatalog.get_monster("lost_spirit")]
	var combat := CombatSession.for_encounter(enemies, heroes[0], 7331, heroes)
	var view: BattleView = load("res://scenes/battle_view.tscn").instantiate()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, heroes[0])
	view._is_playing_back = true
	await process_frame
	await process_frame
	var portrait_frame := view._active_hero_card.get_node("Padding/Scroll/Zones/LeftZone/LeftContent/IdentityRow/PortraitHolder/PortraitFrame") as TextureRect
	var divider := view._active_hero_card.get_node("Padding/Scroll/Zones/LeftZone/LeftContent/Divider") as TextureRect
	assert(not portrait_frame.visible)
	assert(not divider.visible)
	var card_background: Panel = view._active_hero_card.get_node("Decor/Background") as Panel
	assert(card_background != null)
	var background_style: StyleBoxFlat = card_background.get_theme_stylebox("panel") as StyleBoxFlat
	assert(background_style != null and background_style.bg_color.a > 0.9)
	assert(view._active_hero_card.get_node_or_null("Decor/Frame") == null)
	assert(view._active_hero_card.get_node_or_null("Decor/Glow") == null)
	assert(view._active_hero_card.find_child("ResourceBars", true, false) == null)
	assert(view._active_hero_card.find_child("BackgroundImage", true, false) == null)
	assert(view._hero_party.find_child("HeroName", true, false) == null)
	assert(view.find_child("EnemyName", true, false) == null)
	assert(view.find_child("SequenceHeader", true, false) == null)
	assert(view._round_turn_label.text == "Раунд %d" % maxi(1, combat.battle_state.round_number))
	assert(view._hero_health_meter._battle_bar.kind == BattleResourceBar.Kind.HERO_HEALTH)
	assert(view._hero_energy_bar.kind == BattleResourceBar.Kind.HERO_ENERGY)
	assert(view._enemy_health_meter._battle_bar.kind == BattleResourceBar.Kind.MONSTER_HEALTH)
	assert(view._enemy_energy_bar.kind == BattleResourceBar.Kind.MONSTER_ENERGY)
	var boss := BattleParticipant.from_monster(MonsterCatalog.get_monster("kadavr"))
	assert(BattleResourceBar.health_kind(boss) == BattleResourceBar.Kind.BOSS_HEALTH)
	var meter := view._hero_health_meter
	meter.set_health(3, 10)
	assert(is_equal_approx(meter._battle_bar.fraction, 0.3))
	assert(meter._battle_bar._caption.text == "3 / 10")
	meter.set_health(0, 10, true)
	await create_timer(0.35).timeout
	assert(is_zero_approx(meter._battle_bar.fraction))
	meter.set_health(10, 10)
	assert(is_equal_approx(meter._battle_bar.fraction, 1.0))
	var state := combat.battle_state
	for actor_id in state.enemy_ids():
		if actor_id != "enemy":
			assert(not view._extra_enemy_views[actor_id].get("_name"))
		var actor := state.get_participant(actor_id)
		var icons: BattleAttackIcons = view._enemy_attack_icons if actor_id == "enemy" else view._extra_enemy_views[actor_id]._attack_icons
		var expected: Array[String] = []
		for id in AbilityCatalog.known_ability_ids(actor):
			var ability := AbilityCatalog.get_ability(id)
			if ability != null and not ability.passive:
				expected.append(id)
		assert(icons._ability_ids == expected)
		assert(icons.get_child_count() == expected.size())
		assert(icons.get_parent().find_child("Durability", false, false) == null)
		assert(actor.compact_durability_text().is_empty())
		for child in icons.get_children():
			assert(child._frame.visible and child._frame.texture != null)
		var bar: BattleResourceBar = view._enemy_energy_bar if actor_id == "enemy" else view._extra_enemy_views[actor_id]._energy_bar
		assert(bar.kind == BattleResourceBar.Kind.MONSTER_ENERGY)
		assert(bar.visible == (actor.max_energy > 0))
		view._set_display_energy(actor_id, 0)
		assert(is_zero_approx(bar.fraction))
		assert(actor.current_energy() == actor.max_energy)
	for actor_id in state.hero_ids():
		if actor_id == "hero":
			continue
		var card: BattleSupportEnemyView = view._extra_hero_views[actor_id]
		assert(not card.get("_name"))
		assert(card._durability != null and not card._durability.visible)
		assert(not card._attack_icons.visible and card._attack_icons.get_child_count() == 0)
		assert(card._health._battle_bar.kind == BattleResourceBar.Kind.HERO_HEALTH)
		assert(card._energy_bar.kind == BattleResourceBar.Kind.HERO_ENERGY)
	assert(not view._hero_durability_label.visible)
	for dimensions in [Vector2(1280, 800), Vector2(800, 600), Vector2(720, 480), Vector2(1600, 900)]:
		view.size = dimensions
		await process_frame
		await process_frame
		await process_frame
		var icon_row_y := view._enemy_attack_icons.get_global_rect().position.y
		for actor_id in state.enemy_ids():
			var icons: BattleAttackIcons = view._enemy_attack_icons if actor_id == "enemy" else view._extra_enemy_views[actor_id]._attack_icons
			var bar: BattleResourceBar = view._enemy_energy_bar if actor_id == "enemy" else view._extra_enemy_views[actor_id]._energy_bar
			assert(icons.visible and bar.visible)
			var gap := icons.get_global_rect().position.y - bar.get_global_rect().end.y
			assert(gap >= -0.5 and gap <= 3.0, "Enemy ability gap: %s (%s)" % [gap, actor_id])
			assert(absf(icons.get_global_rect().position.y - icon_row_y) <= 1.0)
		var bottom: Control = view.get_node("OuterMargin/Main/BottomPanel")
		assert(view.get_global_rect().grow(2.0).encloses(bottom.get_global_rect()))
		if not view._bottom_layout.vertical:
			var ratio := view._active_hero_card.size.x / maxf(view._bottom_layout.size.x, 1.0)
			assert(ratio >= 0.28 and ratio <= 0.40, "Active hero card width ratio: %s" % ratio)
		for actor_id in state.hero_ids() + state.enemy_ids():
			var portrait := view._portrait_for_id(actor_id)
			var visual := BattleFigureLayout.visual_rect(portrait)
			visual.position += portrait.global_position
			assert(view.get_global_rect().grow(2.0).encloses(visual))
	view.queue_free()
	await process_frame
	print("Battle HUD: resource styles, values, enemy attacks and adaptive composition OK")
	quit()
