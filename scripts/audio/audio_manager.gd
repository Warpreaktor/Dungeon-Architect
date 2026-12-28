class_name GameAudioManager
extends Node

signal volume_changed(channel: StringName, value: float)

const CHANNELS: Array[StringName] = [&"Master", &"Music", &"Ambience", &"SFX", &"UI"]
const MENU_MUSIC := "res://assets/audio/music/main_menu.mp3"
const ADVENTURE_PREPARATION_MUSIC := "res://assets/audio/music/adventure_preparation.mp3"
const EXPLORATION_MUSIC := "res://assets/audio/music/exploration.ogg"
const BATTLE_MUSIC := "res://assets/audio/music/battle.ogg"
const SHOP_MUSIC := "res://assets/audio/music/shop.mp3"
const DUNGEON_AMBIENCE := "res://assets/audio/ambience/dungeon.ogg"
const DUNGEON_AMBIENCE_GAIN := 0.5
const SETTINGS_PATH := "user://audio_settings.cfg"
const FADE_SECONDS := 0.8
const SILENT_DB := -80.0

var _players: Array[AudioStreamPlayer] = []
var _paths: Array[String] = ["", ""]
var _target_path := ""
var _battle_owner_id: int = 0
var _battle_music_path := ""
var _last_music_paths: Dictionary[String, String] = {}
var _music_rng := RandomNumberGenerator.new()
var _pre_battle_music_path := ""
var _shop_owner_id: int = 0
var _shop_music_path := ""
var _pre_shop_music_path := ""
var _fade: Tween
var _ambience_player: AudioStreamPlayer
var _ambience_path := ""
var _ambience_fade: Tween
var _ambience_stopping := false
var _ambience_battle_owner_id: int = 0
var _pre_battle_ambience_path := ""
var _settings := ConfigFile.new()


static func instance(tree: SceneTree) -> GameAudioManager:
	return tree.root.get_node_or_null("AudioManager") as GameAudioManager


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings.load(SETTINGS_PATH)
	for channel in CHANNELS:
		var value: Variant = _settings.get_value("volume", String(channel), channel_volume(channel))
		if value is float or value is int:
			set_channel_volume(channel, float(value), false)
	for index in range(2):
		var player := AudioStreamPlayer.new()
		player.name = "Music%d" % (index + 1)
		player.bus = &"Music"
		player.volume_db = SILENT_DB
		add_child(player)
		_players.append(player)
	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "DungeonAmbience"
	_ambience_player.bus = &"Ambience"
	_ambience_player.volume_db = SILENT_DB
	add_child(_ambience_player)


func channel_volume(channel: StringName) -> float:
	var index: int = AudioServer.get_bus_index(channel)
	if index < 0 or AudioServer.is_bus_mute(index):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(index)), 0.0, 1.0)


func set_channel_volume(channel: StringName, value: float, persist: bool = true) -> void:
	var index: int = AudioServer.get_bus_index(channel)
	if not CHANNELS.has(channel) or index < 0 or not is_finite(value):
		return
	value = clampf(value, 0.0, 1.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(index, is_zero_approx(value))
	if persist:
		_settings.set_value("volume", String(channel), value)
		_settings.save(SETTINGS_PATH)
	volume_changed.emit(channel, value)


func play_music(path: String, fade_seconds: float = FADE_SECONDS, fade_transition: Tween.TransitionType = Tween.TRANS_LINEAR) -> bool:
	if path.is_empty():
		stop_music(fade_seconds)
		return true
	var target: int = _playing_index(path)
	if target >= 0 and _target_path == path:
		return true
	if target < 0:
		var stream: AudioStream = _load_music(path)
		if stream == null:
			stop_music(fade_seconds)
			return false
		target = _available_player()
		_cancel_fade()
		var player: AudioStreamPlayer = _players[target]
		player.stop()
		player.stream = stream
		player.volume_db = SILENT_DB
		_paths[target] = path
		player.play()
	_target_path = path
	_transition(target, fade_seconds, fade_transition)
	return true


func stop_music(fade_seconds: float = FADE_SECONDS) -> void:
	if _target_path.is_empty() and _fade != null and fade_seconds > 0.0:
		return
	_target_path = ""
	_transition(-1, fade_seconds if _has_music() else 0.0)


func begin_battle_audio(owner: Node, preferred_path: String = "") -> void:
	var owner_id := owner.get_instance_id()
	if _ambience_battle_owner_id != owner_id:
		if _ambience_battle_owner_id == 0:
			_pre_battle_ambience_path = _ambience_path if not _ambience_stopping and _ambience_player.playing else ""
		_ambience_battle_owner_id = owner_id
		_fade_ambience(true, FADE_SECONDS if _ambience_player.playing else 0.0)
	begin_battle_music(owner, preferred_path)


func end_battle_audio(owner: Node) -> void:
	end_battle_music(owner)
	if _ambience_battle_owner_id != owner.get_instance_id():
		return
	var path := _pre_battle_ambience_path
	_ambience_battle_owner_id = 0
	_pre_battle_ambience_path = ""
	if not path.is_empty():
		play_ambience(path)


func begin_battle_music(owner: Node, preferred_path: String = "") -> void:
	var owner_id := owner.get_instance_id()
	if preferred_path.is_empty() and _battle_owner_id == owner_id and _target_path == _battle_music_path:
		return
	var path := _choose_music(BATTLE_MUSIC, _music_candidates(BATTLE_MUSIC)) if preferred_path.is_empty() else _optional_audio_path(preferred_path)
	if path.is_empty():
		return
	if _battle_owner_id == owner_id and _target_path == path:
		return
	if _battle_owner_id == 0 or _target_path != _battle_music_path:
		_pre_battle_music_path = _target_path
	_battle_owner_id = owner_id
	_battle_music_path = path
	if play_music(path, FADE_SECONDS, Tween.TRANS_SINE):
		_last_music_paths[BATTLE_MUSIC] = path


static func _music_candidates(preferred: String) -> Array[String]:
	var paths: Array[String] = []
	var directory := preferred.get_basename()
	if ResourceLoader.list_directory(directory.get_base_dir()).has(directory.get_file() + "/"):
		for file in ResourceLoader.list_directory(directory):
			if file.get_extension().to_lower() not in ["ogg", "mp3"]:
				continue
			var path := directory.path_join(file)
			if ResourceLoader.exists(path, "AudioStream"):
				paths.append(path)
	if paths.is_empty():
		var fallback := _optional_audio_path(preferred)
		if not fallback.is_empty():
			paths.append(fallback)
	return paths


func _choose_music(category: String, paths: Array[String]) -> String:
	if paths.is_empty():
		return ""
	var candidates := paths.duplicate()
	if candidates.size() > 1:
		candidates.erase(_last_music_paths.get(category, ""))
	return candidates[_music_rng.randi_range(0, candidates.size() - 1)]


func play_menu_music(fade_seconds: float = FADE_SECONDS) -> bool:
	return play_music_category(MENU_MUSIC, fade_seconds)


func play_adventure_preparation_music(fade_seconds: float = FADE_SECONDS) -> bool:
	var category := ADVENTURE_PREPARATION_MUSIC if not _music_candidates(ADVENTURE_PREPARATION_MUSIC).is_empty() else MENU_MUSIC
	return play_music_category(category, fade_seconds)


func play_music_category(preferred: String, fade_seconds: float = FADE_SECONDS, fade_transition: Tween.TransitionType = Tween.TRANS_SINE) -> bool:
	var paths := _music_candidates(preferred)
	var shop_active := _shop_owner_id != 0 and _target_path == _shop_music_path
	var current_path := _pre_shop_music_path if shop_active else _target_path
	if paths.has(current_path) and (shop_active or _playing_index(current_path) >= 0):
		return true
	var path := _choose_music(preferred, paths)
	if shop_active:
		_pre_shop_music_path = path
	elif not play_music(path, fade_seconds, fade_transition):
		return false
	if not path.is_empty():
		_last_music_paths[preferred] = path
	return true


func begin_shop_music(owner: Node) -> void:
	var path := _optional_audio_path(SHOP_MUSIC)
	if path.is_empty():
		return
	if _shop_owner_id != 0 and _target_path == _shop_music_path:
		_shop_owner_id = owner.get_instance_id()
		return
	var previous_path := _target_path
	if not play_music(path, FADE_SECONDS, Tween.TRANS_SINE):
		play_music(previous_path, FADE_SECONDS, Tween.TRANS_SINE)
		return
	_shop_owner_id = owner.get_instance_id()
	_shop_music_path = path
	_pre_shop_music_path = previous_path


func end_shop_music(owner: Node) -> void:
	if _shop_owner_id != owner.get_instance_id():
		return
	var restore_music := _target_path == _shop_music_path
	var previous_path := _pre_shop_music_path
	_shop_owner_id = 0
	_shop_music_path = ""
	_pre_shop_music_path = ""
	if restore_music:
		play_music(previous_path, FADE_SECONDS, Tween.TRANS_SINE)


func end_battle_music(owner: Node) -> void:
	if _battle_owner_id != owner.get_instance_id():
		return
	var previous_path := _pre_battle_music_path
	var restore_music := _target_path == _battle_music_path
	_battle_owner_id = 0
	_battle_music_path = ""
	_pre_battle_music_path = ""
	if restore_music:
		play_music(previous_path, FADE_SECONDS, Tween.TRANS_SINE)


func play_dungeon_audio() -> void:
	play_music_category(EXPLORATION_MUSIC)
	play_ambience(_optional_audio_path(DUNGEON_AMBIENCE))


func play_ambience(path: String, fade_seconds: float = FADE_SECONDS) -> bool:
	if path.is_empty():
		stop_ambience(fade_seconds)
		return true
	if _ambience_player.playing and _ambience_path == path:
		if _ambience_stopping:
			_fade_ambience(false, fade_seconds)
		return true
	var stream: AudioStream = _load_music(path)
	if stream == null:
		stop_ambience(fade_seconds)
		return false
	_cancel_ambience_fade()
	_ambience_player.stop()
	_ambience_player.stream = stream
	_ambience_player.volume_db = SILENT_DB
	_ambience_path = path
	_ambience_player.play()
	_fade_ambience(false, fade_seconds)
	return true


func stop_ambience(fade_seconds: float = FADE_SECONDS) -> void:
	_ambience_battle_owner_id = 0
	_pre_battle_ambience_path = ""
	if _ambience_stopping and fade_seconds > 0.0:
		return
	_fade_ambience(true, fade_seconds if _ambience_player.playing else 0.0)


func _fade_ambience(stopping: bool, duration: float) -> void:
	_cancel_ambience_fade()
	_ambience_stopping = stopping
	if duration <= 0.0:
		_finish_ambience_fade(stopping)
		return
	_ambience_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_ambience_fade.tween_method(_set_player_gain.bind(_ambience_player), db_to_linear(_ambience_player.volume_db), 0.0 if stopping else DUNGEON_AMBIENCE_GAIN, duration)
	_ambience_fade.tween_callback(_finish_ambience_fade.bind(stopping))


func _cancel_ambience_fade() -> void:
	if _ambience_fade != null:
		_ambience_fade.kill()
		_ambience_fade = null


func _finish_ambience_fade(stopping: bool) -> void:
	if stopping:
		_ambience_player.stop()
		_ambience_player.stream = null
		_ambience_player.volume_db = SILENT_DB
		_ambience_path = ""
	else:
		_ambience_player.volume_db = linear_to_db(DUNGEON_AMBIENCE_GAIN)
	_ambience_stopping = false
	_ambience_fade = null


static func _optional_audio_path(preferred: String) -> String:
	if ResourceLoader.exists(preferred, "AudioStream"):
		return preferred
	var extension := ".ogg" if preferred.get_extension().to_lower() == "mp3" else ".mp3"
	var alternative: String = preferred.get_basename() + extension
	if ResourceLoader.exists(alternative, "AudioStream"):
		return alternative
	return ""


func _load_music(path: String) -> AudioStream:
	if not ResourceLoader.exists(path, "AudioStream"):
		return null
	var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
	if stream is AudioStreamMP3:
		var mp3 := stream.duplicate() as AudioStreamMP3
		mp3.loop = true
		mp3.loop_offset = 0.0
		return mp3
	if stream is AudioStreamOggVorbis:
		var ogg := stream.duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		ogg.loop_offset = 0.0
		return ogg
	return null


func _playing_index(path: String) -> int:
	for index in range(_players.size()):
		if _paths[index] == path and _players[index].playing:
			return index
	return -1


func _available_player() -> int:
	for index in range(_players.size()):
		if not _players[index].playing:
			return index
	return 0 if _players[0].volume_db <= _players[1].volume_db else 1


func _has_music() -> bool:
	for player in _players:
		if player.playing:
			return true
	return false


func _cancel_fade() -> void:
	if _fade != null:
		_fade.kill()
		_fade = null


func _transition(target: int, duration: float, fade_transition: Tween.TransitionType = Tween.TRANS_LINEAR) -> void:
	_cancel_fade()
	if duration <= 0.0:
		_finish_transition(target)
		return
	_fade = create_tween().set_parallel(true).set_trans(fade_transition).set_ease(Tween.EASE_IN_OUT)
	for index in range(_players.size()):
		var player: AudioStreamPlayer = _players[index]
		if player.playing:
			_fade.tween_method(_set_player_gain.bind(player), db_to_linear(player.volume_db), 1.0 if index == target else 0.0, duration)
	_fade.chain().tween_callback(_finish_transition.bind(target))


func _set_player_gain(gain: float, player: AudioStreamPlayer) -> void:
	player.volume_db = linear_to_db(maxf(gain, 0.0001))


func _finish_transition(target: int) -> void:
	for index in range(_players.size()):
		var player: AudioStreamPlayer = _players[index]
		if index == target:
			player.volume_db = 0.0
		else:
			player.stop()
			player.stream = null
			player.volume_db = SILENT_DB
			_paths[index] = ""
	_fade = null
