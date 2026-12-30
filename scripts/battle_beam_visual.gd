class_name BattleBeamVisual
extends Resource

enum Motion { EXTEND, PROJECTILE, NONE }

@export var motion: Motion = Motion.EXTEND
@export var magic_only: bool = false
@export var projectile_anchor: Vector2 = Vector2(1.0, 0.5)
@export var projectile_turns: float = 0.0
@export var texture: Texture2D
@export var procedural: bool = false
@export var tint: Color = Color.WHITE
@export_range(0.01, 2.0, 0.01) var travel_seconds: float = 0.18
@export_range(0.01, 1.0, 0.01) var height_fraction: float = 0.32
@export_range(0.0, 1.0, 0.01) var miss_offset_fraction: float = 0.65
@export var impact_profile: BattleImpactProfile


func applies_to(ability: AbilityDefinition) -> bool:
	return motion != Motion.NONE and (texture != null or procedural) and (not magic_only or (ability != null and ability.damage_delivery == AbilityDefinition.DamageDelivery.MAGIC))
