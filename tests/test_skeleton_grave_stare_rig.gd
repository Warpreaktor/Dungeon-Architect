extends SceneTree

const ID := "skeleton_grave_stare"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
	var enemy := MonsterCatalog.get_monster("skeleton")
	var monsters: Array[MonsterDefinition] = [enemy]
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(CombatSession.for_encounter(monsters, hero, 4277, [hero]), hero)
	await process_frame
	await process_frame
	var state := view.current_battle_state()
	view._create_impact_layer()
	var actor: BattleFigureAnimator = view._impact_animators["enemy"]
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.display_name == "Могильный взор")
	assert(ability.damage_delivery == AbilityDefinition.DamageDelivery.MAGIC)
	assert(actor.profile != null and actor.profile.beam_visual == null)
	var poses: CombatVisualPoseSet = actor.profile.ability_poses[ID]
	assert(poses != null and poses.wind_up.rig_animation == &"grave_stare")
	var player := (BattleFigureLayout.rig_playback(view._enemy_portrait) as CombatRigController)
	var rig := player.player_for(&"grave_stare").get_parent()
	var stare := rig.get_node("GraveStareRig") as Node2D
	var idle := rig.get_node("Skeleton2D") as Skeleton2D
	var glow := stare.get_node("Skeleton2D/root/pelvis/chest/neck/head/gaze_green/Sprite") as Sprite2D
	player.play(&"grave_stare")
	player.pause()
	player.seek(0.0, true)
	assert(not stare.visible and idle.visible and glow.modulate.a <= 0.01)
	player.seek(0.36, true)
	assert(stare.visible and not idle.visible and glow.modulate.a >= 0.40)
	player.seek(0.62, true)
	assert(stare.visible and glow.modulate.a >= 0.95)
	player.seek(1.0, true)
	assert(not stare.visible and idle.visible and glow.modulate.a <= 0.01)
	var snapshot := [state.rng.state, state.events.size(), state.get_hero().current_energy(), state.get_hero().health]
	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_status_attempt({"type":"status_attempt", "actor_id":"enemy", "target_id":"hero", "ability_id":ID, "dodged":false})
	for i in range(400):
		view._playback.custom_step(0.005)
		if player.assigned_animation == &"grave_stare":
			break
	assert(player.assigned_animation == &"grave_stare")
	view._cancel_playback()
	assert(snapshot == [state.rng.state, state.events.size(), state.get_hero().current_energy(), state.get_hero().health])
	view.queue_free()
	await process_frame
	print("Grave stare rig: gaze glow, stationary profile and playback hook OK")
	quit()
