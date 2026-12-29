class_name BattleCloseUp
extends Control

@onready var attacker_figure: TextureRect = %AttackerFigure
@onready var target_figure: TextureRect = %TargetFigure
@onready var effects: Control = %Effects


func _ready() -> void:
	dismiss()


func present(attacker_texture: Texture2D, target_texture: Texture2D) -> void:
	attacker_figure.texture = attacker_texture
	target_figure.texture = target_texture
	show()


func dismiss() -> void:
	hide()
	attacker_figure.texture = null
	target_figure.texture = null
