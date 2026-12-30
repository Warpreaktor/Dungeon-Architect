@tool
class_name CombatVisualPoseSet
extends Resource

@export var idle: CombatVisualPose
@export var strike: CombatVisualPose
@export var counter_strike: CombatVisualPose
@export var hurt: CombatVisualPose
@export var dead: CombatVisualPose
@export var impact_profile: BattleImpactProfile


func pose_for(state: StringName) -> CombatVisualPose:
	match state:
		&"idle":
			return idle
		&"strike":
			return strike
		&"hurt":
			return hurt
		&"dead":
			return dead
	return null
