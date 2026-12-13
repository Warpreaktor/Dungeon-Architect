extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := MonsterCatalog.get_monster("fallen_hero")
	var profile := definition.combat_visual_profile
	var hurt := profile.resolve_pose(&"hurt")
	assert(hurt != null and hurt.has_scene_layout())
	assert(hurt.texture.resource_path == "res://assets/combat_poses/fallen_hero/hurt.png")
	for anchor in [hurt.ground_anchor, hurt.hit_anchor, hurt.effect_anchor]:
		assert(Rect2(Vector2.ZERO, Vector2.ONE).has_point(anchor))
	for ability_id in profile.ability_poses:
		assert(profile.resolve_pose(&"hurt", ability_id) == hurt)
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
		var hero := HeroState.new(HeroCatalog.get_hero("varg"))
		var combat := CombatSession.new(definition, hero, null, 4277)
		var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
		root.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		view.size = dimensions
		view.begin(combat, hero)
		await process_frame
		await process_frame
		view._create_impact_layer()
		var animator: BattleFigureAnimator = view._impact_animators["enemy"]
		animator.set_pose(&"hurt")
		assert(animator.current_pose == hurt and animator.is_rendering_pose(hurt))
		animator.reset()
		assert(BattleFigureLayout.idle_rig_player(view._enemy_portrait).is_playing())
		view._clear_impact_layer()
		view.queue_free()
		await process_frame
	print("Fallen warrior hurt pose: OK")
	quit()
