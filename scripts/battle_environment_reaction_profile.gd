class_name BattleEnvironmentReactionProfile
extends Resource

@export_range(0.0, 0.8) var windup_dim: float = 0.2
@export_range(0.01, 0.5) var windup_seconds: float = 0.16
@export_range(0.0, 4.0) var flash_energy: float = 1.65
@export_range(0.0, 1.0) var flash_radius: float = 0.32
@export_range(0.1, 5.0) var recovery_seconds: float = 0.85
@export_range(0.0, 8.0) var cloth_gust: float = 3.5
@export_range(0.0, 2.0) var flame_gust: float = 0.65
@export_range(0.0, 3.0) var fog_multiplier: float = 1.7
@export_range(0.0, 1.0) var miss_multiplier: float = 0.18
@export_range(0.0, 2.0) var magic_multiplier: float = 1.2
@export_range(0, 64) var dust_amount: int = 24
@export var dust_color: Color = Color(0.68, 0.62, 0.55, 0.55)
@export var dust_speed: Vector2 = Vector2(0.035, 0.11)
@export var dust_size: Vector2 = Vector2(0.004, 0.013)
