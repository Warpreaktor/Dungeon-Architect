class_name BattleEnvironmentFogProfile
extends Resource

@export var layer_id: String = ""
@export var plane: BattleEnvironmentLayer.LayerPlane = BattleEnvironmentLayer.LayerPlane.FLOOR
@export var bounds: Rect2 = Rect2(0.0, 0.4, 1.0, 0.3)
@export var color: Color = Color(0.55, 0.63, 0.75)
@export_range(0.0, 1.0) var density: float = 0.25
@export var drift: Vector2 = Vector2(0.025, 0.004)
@export var noise_scale: Vector2 = Vector2(3.0, 1.0)
@export var dispersion_radius: Vector2 = Vector2(0.22, 0.24)
@export_range(0.0, 1.0) var dispersion_strength: float = 0.65
@export_range(0.05, 2.0) var dispersion_rise: float = 0.12
@export_range(0.05, 5.0) var dispersion_recovery: float = 0.85
