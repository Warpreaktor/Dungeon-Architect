@tool
extends Node2D

@export_file("*.png") var groove_image := "res://assets/traps/saws/groove.png"
@export_file("*.png") var disc_image := "res://assets/traps/saws/disc.png"
@export_file("*.wav") var sound_file := "res://assets/audio/traps/saws.wav"


func _ready() -> void:
	_apply_art($Groove/Art, groove_image, [$Groove/Outline, $Groove/Slit])
	_apply_art($Disc/Art, disc_image, [$Disc/Teeth, $Disc/Hub])
	if $Audio.stream == null and ResourceLoader.exists(sound_file):
		$Audio.stream = load(sound_file) as AudioStream


func _apply_art(sprite: Sprite2D, path: String, geometry: Array) -> void:
	if sprite.texture == null and ResourceLoader.exists(path):
		sprite.texture = load(path) as Texture2D
	for node in geometry:
		node.visible = sprite.texture == null
