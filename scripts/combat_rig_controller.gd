@tool
class_name CombatRigController
extends Node2D

@export var rig_scenes: Array[PackedScene] = []

var _scenes: Dictionary[StringName, PackedScene] = {}
var _players: Dictionary[StringName, AnimationPlayer] = {}
var _active: AnimationPlayer
var speed_scale: float = 1.0:
	set(value):
		speed_scale = value
		for player in _players.values():
			player.speed_scale = value
var assigned_animation: StringName:
	get:
		return _active.assigned_animation if is_instance_valid(_active) else &""
var current_animation: StringName:
	get:
		return _active.current_animation if is_instance_valid(_active) else &""
var current_animation_position: float:
	get:
		return _active.current_animation_position if is_instance_valid(_active) else 0.0


func _ready() -> void:
	if not Engine.is_editor_hint():
		initialize_playback()


func initialize_playback() -> void:
	if not _players.is_empty() or not _scenes.is_empty():
		return
	for child in get_children():
		if child is Node2D:
			_register_player(child)
	for scene in rig_scenes:
		_register_scene(scene)
	play(&"idle")


func _register_scene(scene: PackedScene) -> void:
	var state := scene.get_state()
	for index in state.get_node_count():
		if state.get_node_path(index) != NodePath("./AnimationPlayer") and state.get_node_path(index) != NodePath("AnimationPlayer"):
			continue
		var found_library := false
		for property in state.get_node_property_count(index):
			var property_name := String(state.get_node_property_name(index, property))
			if property_name == "libraries":
				var libraries: Dictionary = state.get_node_property_value(index, property)
				for library_name: StringName in libraries:
					_register_library(scene, library_name, libraries[library_name])
					found_library = true
			elif property_name.begins_with("libraries/"):
				var library := state.get_node_property_value(index, property) as AnimationLibrary
				if library != null:
					_register_library(scene, StringName(property_name.trim_prefix("libraries/")), library)
					found_library = true
		if found_library:
			return
	push_error("Combat rig has no local animation library: %s" % scene.resource_path)


func _register_library(scene: PackedScene, library_name: StringName, library: AnimationLibrary) -> void:
	for clip in library.get_animation_list():
		if clip == &"RESET":
			continue
		var animation := clip if library_name.is_empty() else StringName("%s/%s" % [library_name, clip])
		assert(not has_animation(animation), "Duplicate rig animation: %s" % animation)
		_scenes[animation] = scene


func _register_player(rig: Node2D) -> void:
	var player := rig.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null:
		return
	for animation in player.get_animation_list():
		if animation != &"RESET":
			assert(not _players.has(animation), "Duplicate rig animation: %s" % animation)
			_players[animation] = player
	player.speed_scale = speed_scale
	player.stop()
	rig.hide()


func player_for(animation: StringName) -> AnimationPlayer:
	if not _players.has(animation) and _scenes.has(animation):
		var rig := _scenes[animation].instantiate() as Node2D
		rig.hide()
		add_child(rig)
		_register_player(rig)
	return _players.get(animation)


func has_animation(animation: StringName) -> bool:
	return _players.has(animation) or _scenes.has(animation)


func get_animation(animation: StringName) -> Animation:
	var player := player_for(animation)
	return player.get_animation(animation) if player != null else null


func get_animation_list() -> PackedStringArray:
	var names := PackedStringArray(_players.keys())
	for animation in _scenes:
		if not _players.has(animation):
			names.append(animation)
	names.sort()
	return names


func play(animation: StringName) -> void:
	var player := player_for(animation)
	if player == null:
		return
	if _active != player or assigned_animation != animation:
		if is_instance_valid(_active):
			_active.stop()
			(_active.get_parent() as Node2D).hide()
		_active = player
		if player.has_animation(&"RESET"):
			player.play(&"RESET")
			player.advance(0.0)
			player.stop(true)
		player.play(animation)
		player.advance(0.0)
		(player.get_parent() as Node2D).show()
	else:
		player.play(animation)


func pause() -> void:
	if is_instance_valid(_active):
		_active.pause()


func is_playing() -> bool:
	return is_instance_valid(_active) and _active.is_playing()


func advance(delta: float) -> void:
	if is_instance_valid(_active):
		_active.advance(delta)


func seek(seconds: float, update: bool = false) -> void:
	if is_instance_valid(_active):
		_active.seek(seconds, update)
