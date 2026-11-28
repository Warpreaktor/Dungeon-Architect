class_name BattleBeamVisual
extends Resource

@export var texture: Texture2D
@export_range(0.01, 2.0, 0.01) var travel_seconds: float = 0.18
@export_range(0.01, 1.0, 0.01) var height_fraction: float = 0.32
@export_range(0.0, 1.0, 0.01) var miss_offset_fraction: float = 0.65
@export var impact_profile: BattleImpactProfile
