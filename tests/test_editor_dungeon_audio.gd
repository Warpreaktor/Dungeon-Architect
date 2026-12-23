extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var audio := GameAudioManager.instance(self)
	assert(audio != null)
	audio.stop_music(0.0)
	audio.stop_ambience(0.0)
	var storage := preload("res://tests/editor_test_storage.gd").new()
	var editor: Control = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var map := DungeonMap.create_blank(7, 7)
	editor.call("_set_map", map)
	assert(audio._target_path.is_empty() and audio._ambience_path.is_empty())
	assert(map.place_entity("player_spawn", 1, 2))
	assert(map.place_entity("monster", 2, 2))
	editor.call("_set_map", map)
	editor.call("_start_play_mode")
	var session := editor.get("game_session") as GameSession
	assert(session != null and session.is_editor_test)
	var choices := GameAudioManager._music_candidates(GameAudioManager.EXPLORATION_MUSIC)
	var exploration := audio._target_path
	assert(exploration.is_empty() if choices.is_empty() else choices.has(exploration))
	var ambience := GameAudioManager._optional_audio_path(GameAudioManager.DUNGEON_AMBIENCE)
	assert(audio._ambience_path == ambience)
	assert(ambience.is_empty() or audio._ambience_player.playing)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session.advance_monsters(GameSession.PLAYER_STEP_SECONDS)
	assert(session.has_pending_encounter())
	assert(GameActionResolver.monster_encounter(session).status == GameActionResult.Status.BATTLE_STARTED)
	editor.call("_start_combat")
	await create_timer(0.6).timeout
	var battle := editor.get("_battle_view") as BattleView
	assert(battle != null)
	await create_timer(GameAudioManager.FADE_SECONDS + 0.1).timeout
	assert(not audio._ambience_player.playing and audio._ambience_path.is_empty())
	var battle_track := GameAudioManager._optional_audio_path(GameAudioManager.MENU_MUSIC)
	if not battle_track.is_empty():
		audio.begin_battle_music(battle, battle_track)
		assert(audio._target_path == battle_track)
		audio.end_battle_music(battle)
		assert(audio._target_path == exploration)
		audio.begin_battle_music(battle, battle_track)
	audio.end_battle_audio(battle)
	assert(ambience.is_empty() or (audio._ambience_player.playing and audio._ambience_path == ambience))
	audio.begin_battle_audio(battle, battle_track)
	editor.call("_stop_play_mode", false)
	assert(audio._target_path.is_empty())
	await create_timer(GameAudioManager.FADE_SECONDS + 0.2).timeout
	assert(not audio._has_music() and audio._ambience_path.is_empty())
	assert(not audio._ambience_player.playing and audio._battle_owner_id == 0)
	editor.call("_start_play_mode")
	assert(editor.get("is_play_mode"))
	assert(audio._target_path.is_empty() if choices.is_empty() else choices.has(audio._target_path))
	assert(audio._ambience_path == ambience)
	editor.call("_stop_play_mode", false)
	editor.queue_free()
	await process_frame
	storage.cleanup()
	var game: Control = load("res://scenes/ui/editor/editor.tscn").instantiate()
	var hero_ids: Array[String] = [session.party[0].definition.hero_id]
	game.call("configure_for_game", map, hero_ids)
	root.add_child(game)
	await process_frame
	assert(game.get("is_play_mode"))
	assert(audio._target_path.is_empty() if choices.is_empty() else choices.has(audio._target_path))
	assert(audio._ambience_path == ambience)
	game.call("_stop_play_mode", false)
	game.queue_free()
	await create_timer(GameAudioManager.FADE_SECONDS + 0.2).timeout
	assert(not audio._has_music() and not audio._ambience_player.playing)
	print("Dungeon audio: editor test, battle restore, exit, restart and normal game OK")
	quit()
