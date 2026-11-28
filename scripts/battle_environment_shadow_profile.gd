class_name BattleEnvironmentShadowProfile
extends Resource

@export var color: Color = Color(0.025, 0.019, 0.027, 0.72)
@export_range(0.01, 0.4, 0.01) var contact_depth: float = 0.095
@export_range(0.0, 2.0, 0.05) var height_spread: float = 1.5
@export_range(0.0, 8.0, 0.1) var height_fade: float = 3.0
@export_range(0.0, 1.0, 0.01) var directional_opacity: float = 0.24
@export_range(0.0, 1.0, 0.01) var directional_length: float = 0.55
@export_range(0.01, 1.0, 0.01) var directional_reach: float = 0.5
