extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var manager: GameAudioManager = GameAudioManager.instance(self)
	assert(manager != null)
	assert(manager._players.size() == 2)
	for channel in GameAudioManager.CHANNELS:
		var index: int = AudioServer.get_bus_index(channel)
		assert(index >= 0)
		if channel != &"Master":
			assert(AudioServer.get_bus_send(index) == &"Master")
	for player in manager._players:
		assert(player.bus == &"Music")
	assert(not manager.play_music("res://assets/audio/music/missing_test_track.mp3", 0.0))
	assert(manager._target_path.is_empty())
	assert(not manager._has_music())
	if ResourceLoader.exists(GameAudioManager.MENU_MUSIC):
		var stream := manager._load_music(GameAudioManager.MENU_MUSIC) as AudioStreamMP3
		assert(stream != null and stream.loop and is_zero_approx(stream.loop_offset))
		assert(manager.play_music(GameAudioManager.MENU_MUSIC, 0.0))
		assert(manager._target_path == GameAudioManager.MENU_MUSIC)
		manager.stop_music(0.0)
		assert(manager._target_path.is_empty() and not manager._has_music())
	_test_smooth_fade(manager)
	_test_ambience(manager)
	_test_optional_dungeon_audio(manager)
	_test_battle_music(manager)
	_test_battle_ambience(manager)
	await _test_music_categories(manager)
	await _test_battle_playlist(manager)
	var controls := AudioVolumeControls.new()
	root.add_child(controls)
	assert(controls._sliders.size() == GameAudioManager.CHANNELS.size())
	var original: float = manager.channel_volume(&"Music")
	var music_bus: int = AudioServer.get_bus_index(&"Music")
	var slider: HSlider = controls._sliders[&"Music"]
	manager.set_channel_volume(&"Music", 0.0, false)
	assert(AudioServer.is_bus_mute(music_bus) and is_zero_approx(slider.value))
	manager.set_channel_volume(&"Music", 0.5, false)
	assert(not AudioServer.is_bus_mute(music_bus))
	assert(is_equal_approx(manager.channel_volume(&"Music"), 0.5))
	assert(is_equal_approx(slider.value, 50.0))
	manager.set_channel_volume(&"Music", 2.0, false)
	assert(is_equal_approx(manager.channel_volume(&"Music"), 1.0))
	manager.set_channel_volume(&"Music", original, false)
	controls.queue_free()
	await create_timer(0.25).timeout
	print("Audio: optional music and ambience, fades, bus routing and volume controls OK")
	quit()


func _test_smooth_fade(manager: GameAudioManager) -> void:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = 8000
	var samples := PackedByteArray()
	samples.resize(stream.mix_rate)
	stream.data = samples
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples.size()
	var player: AudioStreamPlayer = manager._players[0]
	player.stream = stream
	player.volume_db = GameAudioManager.SILENT_DB
	player.play()
	assert(player.playing)
	var duration: float = MainMenu.INTRO_MUSIC_FADE_SECONDS
	manager._transition(0, duration, Tween.TRANS_SINE)
	var fade: Tween = manager._fade
	fade.pause()
	fade.custom_step(duration * 0.25)
	var gain: float = db_to_linear(player.volume_db)
	assert(gain > 0.0 and gain < 0.2)
	fade.custom_step(duration * 0.25)
	assert(absf(db_to_linear(player.volume_db) - 0.5) < 0.01)
	fade.custom_step(duration * 0.51)
	assert(is_zero_approx(player.volume_db))
	manager.stop_music(0.0)


func _test_ambience(manager: GameAudioManager) -> void:
	var player: AudioStreamPlayer = manager._ambience_player
	assert(player.bus == &"Ambience")
	var original_volume: float = manager.channel_volume(&"Ambience")
	var target_gain: float = GameAudioManager.DUNGEON_AMBIENCE_GAIN
	assert(not player.playing)
	assert(not manager.play_ambience("res://assets/audio/ambience/missing_test_track.ogg", 0.0))
	assert(player.stream == null and manager._ambience_path.is_empty())
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = 8000
	var samples := PackedByteArray()
	samples.resize(stream.mix_rate)
	stream.data = samples
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples.size()
	player.stream = stream
	player.volume_db = GameAudioManager.SILENT_DB
	manager._ambience_path = "test_ambience"
	player.play()
	manager._fade_ambience(false, 1.0)
	var fade: Tween = manager._ambience_fade
	fade.pause()
	fade.custom_step(0.5)
	assert(absf(db_to_linear(player.volume_db) - target_gain * 0.5) < 0.01)
	assert(manager.play_ambience("test_ambience"))
	assert(manager._ambience_fade == fade and player.stream == stream)
	fade.custom_step(0.51)
	assert(player.playing and is_equal_approx(db_to_linear(player.volume_db), target_gain))
	manager.stop_ambience(1.0)
	fade = manager._ambience_fade
	fade.pause()
	fade.custom_step(0.5)
	assert(player.playing and absf(db_to_linear(player.volume_db) - target_gain * 0.5) < 0.01)
	assert(manager.play_ambience("test_ambience", 0.0))
	assert(player.playing and is_equal_approx(db_to_linear(player.volume_db), target_gain))
	assert(is_equal_approx(manager.channel_volume(&"Ambience"), original_volume))
	manager.stop_ambience(0.0)
	assert(not player.playing and player.stream == null and manager._ambience_path.is_empty())


func _test_optional_dungeon_audio(manager: GameAudioManager) -> void:
	assert(GameAudioManager._optional_audio_path("res://assets/audio/missing_test_track.ogg").is_empty())
	var paths := GameAudioManager._music_candidates(GameAudioManager.EXPLORATION_MUSIC)
	var ambience_path: String = GameAudioManager._optional_audio_path(GameAudioManager.DUNGEON_AMBIENCE)
	manager.play_dungeon_audio()
	var music_path := manager._target_path
	assert(music_path.is_empty() if paths.is_empty() else paths.has(music_path))
	assert(manager._ambience_path == ambience_path)
	if not ambience_path.is_empty():
		var stream: AudioStream = manager._ambience_player.stream
		if stream is AudioStreamMP3:
			assert(stream.loop and is_zero_approx(stream.loop_offset))
		elif stream is AudioStreamOggVorbis:
			assert(stream.loop and is_zero_approx(stream.loop_offset))
		else:
			assert(false, "Unsupported ambience stream")
		manager.play_dungeon_audio()
		assert(manager._ambience_player.stream == stream)
	manager.stop_ambience(0.0)
	assert(manager._target_path == music_path)
	assert(not manager._ambience_player.playing)
	manager.stop_music(0.0)


func _test_battle_music(manager: GameAudioManager) -> void:
	var exploration := GameAudioManager._optional_audio_path(GameAudioManager.EXPLORATION_MUSIC)
	var battle := GameAudioManager._optional_audio_path(GameAudioManager.MENU_MUSIC)
	var owner := Node.new()
	var other := Node.new()
	manager.play_music(exploration, 0.0)
	manager.begin_battle_music(owner, "res://assets/audio/music/missing_test_track.ogg")
	assert(manager._target_path == exploration and manager._battle_owner_id == 0)
	if not battle.is_empty() and battle != exploration:
		manager.begin_battle_music(owner, battle)
		assert(manager._target_path == battle)
		assert(manager._pre_battle_music_path == exploration)
		var fade := manager._fade
		manager.begin_battle_music(owner, battle)
		assert(manager._fade == fade)
		manager.end_battle_music(other)
		assert(manager._target_path == battle)
		manager.end_battle_music(owner)
		assert(manager._target_path == exploration)
		manager.stop_music(0.0)
		manager.begin_battle_music(owner, battle)
		assert(manager._target_path == battle)
		manager.end_battle_music(owner)
		assert(manager._target_path.is_empty())
		manager.begin_battle_music(owner, battle)
		manager.play_music(exploration, 0.0)
		manager.end_battle_music(owner)
		assert(manager._target_path == exploration)
	manager.stop_music(0.0)
	owner.free()
	other.free()


func _test_battle_ambience(manager: GameAudioManager) -> void:
	var path := GameAudioManager._optional_audio_path(GameAudioManager.DUNGEON_AMBIENCE)
	if path.is_empty():
		return
	var owner := Node.new()
	var other := Node.new()
	var missing_music := "res://assets/audio/music/missing_test_track.ogg"
	assert(manager.play_ambience(path, 0.0))
	manager.begin_battle_audio(owner, missing_music)
	var fade := manager._ambience_fade
	assert(manager._ambience_stopping and fade != null)
	manager.begin_battle_audio(owner, missing_music)
	assert(manager._ambience_fade == fade)
	manager.end_battle_audio(other)
	assert(manager._ambience_stopping)
	fade.pause()
	fade.custom_step(GameAudioManager.FADE_SECONDS + 0.01)
	assert(not manager._ambience_player.playing and manager._ambience_path.is_empty())
	manager.end_battle_audio(owner)
	assert(manager._ambience_player.playing and manager._ambience_path == path)
	manager.begin_battle_audio(owner, missing_music)
	manager.end_battle_audio(owner)
	assert(manager._ambience_player.playing and not manager._ambience_stopping)
	manager.begin_battle_audio(owner, missing_music)
	manager.stop_ambience(0.0)
	manager.end_battle_audio(owner)
	assert(not manager._ambience_player.playing)
	manager.begin_battle_audio(owner, missing_music)
	manager.end_battle_audio(owner)
	assert(not manager._ambience_player.playing)
	owner.free()
	other.free()


func _test_battle_playlist(manager: GameAudioManager) -> void:
	var empty: Array[String] = []
	var single: Array[String] = ["one"]
	var multiple: Array[String] = ["one", "two", "three"]
	assert(manager._choose_music(GameAudioManager.BATTLE_MUSIC, empty).is_empty())
	manager._last_music_paths[GameAudioManager.BATTLE_MUSIC] = "one"
	assert(manager._choose_music(GameAudioManager.BATTLE_MUSIC, single) == "one")
	for index in range(30):
		var selected := manager._choose_music(GameAudioManager.BATTLE_MUSIC, multiple)
		assert(multiple.has(selected) and selected != manager._last_music_paths[GameAudioManager.BATTLE_MUSIC])
		manager._last_music_paths[GameAudioManager.BATTLE_MUSIC] = selected
	var paths := GameAudioManager._music_candidates(GameAudioManager.BATTLE_MUSIC)
	var exploration := GameAudioManager._optional_audio_path(GameAudioManager.EXPLORATION_MUSIC)
	var owner := Node.new()
	manager.play_music(exploration, 0.0)
	manager.begin_battle_music(owner)
	if paths.is_empty():
		assert(manager._target_path == exploration and manager._battle_owner_id == 0)
	else:
		var first := manager._target_path
		assert(paths.has(first))
		var fade := manager._fade
		manager.begin_battle_music(owner)
		assert(manager._target_path == first and manager._fade == fade)
		await create_timer(0.06).timeout
		manager.end_battle_music(owner)
		assert(manager._target_path == exploration)
		manager.begin_battle_music(owner)
		assert(paths.has(manager._target_path))
		assert(paths.size() == 1 or manager._target_path != first)
		await create_timer(0.06).timeout
		manager.end_battle_music(owner)
		assert(manager._target_path == exploration)
	manager.stop_music(0.0)
	owner.free()


func _test_music_categories(manager: GameAudioManager) -> void:
	for category in [GameAudioManager.MENU_MUSIC, GameAudioManager.EXPLORATION_MUSIC, GameAudioManager.BATTLE_MUSIC]:
		var choices: Array[String] = ["one", "two", "three"]
		manager._last_music_paths[category] = "one"
		for index in range(20):
			var selected := manager._choose_music(category, choices)
			assert(choices.has(selected) and selected != manager._last_music_paths[category])
			manager._last_music_paths[category] = selected
		var paths := GameAudioManager._music_candidates(category)
		assert(manager.play_music_category(category, 0.0))
		var first := manager._target_path
		assert(first.is_empty() if paths.is_empty() else paths.has(first))
		if not first.is_empty():
			var stream := manager._players[manager._playing_index(first)].stream
			assert(stream is AudioStreamMP3 or stream is AudioStreamOggVorbis)
			assert(stream.loop and is_zero_approx(stream.loop_offset))
			assert(manager.play_music_category(category, 0.0))
			assert(manager._target_path == first)
			assert(manager._players[manager._playing_index(first)].stream == stream)
		await create_timer(0.06).timeout
		manager.stop_music(0.0)
		assert(manager.play_music_category(category, 0.0))
		if paths.size() > 1:
			assert(paths.has(manager._target_path) and manager._target_path != first)
		await create_timer(0.06).timeout
		manager.stop_music(0.0)
