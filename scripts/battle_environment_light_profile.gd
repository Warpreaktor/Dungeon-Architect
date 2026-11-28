class_name BattleEnvironmentLightProfile
extends Resource

@export var anchor_id: String = ""
@export var light_radius: float = 0.19
@export var light_color: Color = Color(1.0, 0.63, 0.29)
@export var flicker_color: Color = Color(1.0, 0.79, 0.48)
@export_range(0.0, 2.0) var energy: float = 0.8
@export_range(0.0, 0.5) var flicker_strength: float = 0.16
@export var flicker_interval: Vector2 = Vector2(0.12, 0.32)
@export var flame_size: Vector2 = Vector2(0.035, 0.066)
@export var flame_speed: float = 1.5
@export var flame_sway: float = 0.28
@export_range(0, 40) var spark_count: int = 8
@export var shadows_enabled: bool = true
@export var shadow_color: Color = Color(0.0, 0.0, 0.0, 0.42)
@export_range(0.0, 8.0, 0.05) var shadow_smooth: float = 2.2
