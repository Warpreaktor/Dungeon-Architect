extends "res://tests/adventure_profile_matrix.gd"


func _initialize() -> void:
	call_deferred("run_profile", "unfriendly_depths")
