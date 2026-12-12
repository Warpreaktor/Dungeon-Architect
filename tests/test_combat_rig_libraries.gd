extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var rig := CombatRigController.new()
	var idle := Node2D.new()
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	var library := AnimationLibrary.new()
	var animation := Animation.new()
	animation.loop_mode = Animation.LOOP_LINEAR
	library.add_animation(&"idle", animation)
	player.add_animation_library(&"", library)
	idle.add_child(player)
	rig.add_child(idle)
	rig.rig_scenes = [
		preload("res://scenes/characters/varg/varg_rebound_idle_rig.tscn"),
		preload("res://scenes/characters/skeleton/skeleton_dead_grip_rig.tscn")
	]
	root.add_child(rig)
	assert(rig.has_animation(&"rebound_idle"))
	assert(rig.has_animation(&"dead_grip"))
	assert(rig.get_child_count() == 1)
	assert(rig.current_animation == &"idle")
	for clip in [&"rebound_idle", &"dead_grip"]:
		rig.play(clip)
		assert(rig.current_animation == clip and rig.is_playing())
		assert(not idle.visible)
		assert((rig.player_for(clip).get_parent() as Node2D).visible)
		rig.advance(0.1)
		assert(rig.current_animation_position > 0.0)
		rig.play(&"idle")
		assert(rig.current_animation == &"idle" and idle.visible)
		assert(not (rig.player_for(clip).get_parent() as Node2D).visible)
	assert(rig.get_child_count() == 3)
	rig.free()
	print("Combat rig library registration: OK")
	quit()
