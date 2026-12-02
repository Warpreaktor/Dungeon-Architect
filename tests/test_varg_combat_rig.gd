extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := HeroCatalog.get_hero("volcha")
	var profile := definition.combat_visual_profile
	assert(profile.idle_rig != null)
	var hero := HeroState.new(definition)
	hero.agility = 100
	var enemy := MonsterCatalog.get_monster("skeleton")
	var combat := CombatSession.new(enemy, hero, enemy, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	var portrait := view._hero_portrait
	var viewport := portrait.get_node("CombatIdleViewport") as SubViewport
	var rig := viewport.get_node("VargCombatRig") as Node2D
	var skeleton := rig.get_node("Skeleton2D") as Skeleton2D
	var player := rig.get_node("AnimationPlayer") as AnimationPlayer
	assert(skeleton.get_bone_count() == 19)
	assert(rig.find_children("*", "Sprite2D", true, false).size() == 24)
	assert(player.current_animation == "idle" and player.is_playing())
	assert(player.get_animation("idle").loop_mode == Animation.LOOP_LINEAR)
	var torso := skeleton.get_node("Pelvis/Torso") as Bone2D
	var foot := skeleton.get_node("Pelvis/NearThigh/NearShin/NearFoot") as Bone2D
	player.seek(0.0, true)
	var foot_position := foot.global_position
	var rotation := torso.rotation
	player.seek(0.75, true)
	assert(not is_equal_approx(torso.rotation, rotation))
	assert(foot.global_position.is_equal_approx(foot_position))
	var texture := portrait.texture as AtlasTexture
	assert(texture.atlas == viewport.get_texture())
	assert(texture.get_size().is_equal_approx(BattleFigureLayout.idle_texture(profile).get_size()))
	assert((view._enemy_portrait.texture as AtlasTexture).atlas == enemy.combat_visual_profile.idle.texture)
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["hero"]
	assert(animator.figure.texture == texture)
	for state in [&"wind_up", &"strike", &"hurt"]:
		animator.set_pose(state)
		assert(animator._pose_sprite.visible)
		assert(animator._pose_sprite.texture == profile.resolve_pose(state).texture)
		assert(animator.figure.self_modulate.a == 0.0)
	animator.reset()
	assert(not animator._pose_sprite.visible and animator.figure.self_modulate.a == 1.0)
	view._clear_impact_layer()
	assert(portrait.modulate.a == 1.0)
	view._set_combat_figure(portrait, profile, false)
	assert(portrait.flip_h)
	assert(portrait.get_node("CombatIdleViewport") != viewport)
	assert(portrait.find_children("CombatIdleViewport", "SubViewport", false, false).size() == 1)
	view._set_combat_figure(portrait, HeroCatalog.get_hero("petushan").combat_visual_profile, true)
	assert(portrait.get_node_or_null("CombatIdleViewport") == null)
	view.queue_free()
	await process_frame
	print("Varg combat rig: OK")
	quit()
