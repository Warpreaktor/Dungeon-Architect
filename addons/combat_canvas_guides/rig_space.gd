@tool
extends Node

var original: Transform2D
var display: Transform2D


func attach(rig: Node2D) -> void:
	original = rig.transform
	display = original
	rig.add_child(self, false, Node.INTERNAL_MODE_BACK)


func configure(ground: Vector2, height: float) -> void:
	display = BattleRigCanvas.reference_transform(ground, height)
	get_parent().transform = display


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE or what == NOTIFICATION_EXIT_TREE:
		get_parent().transform = original
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		get_parent().transform = display
