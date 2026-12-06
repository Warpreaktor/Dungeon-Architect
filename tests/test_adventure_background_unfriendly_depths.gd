extends "res://tests/adventure_background_matrix.gd"


func _initialize() -> void:
	call_deferred("run_profile", "unfriendly_depths")
