extends "res://tests/adventure_generation_matrix.gd"


func _initialize() -> void:
	call_deferred("run_matrix", "cursed_catacombs")
