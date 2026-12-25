@tool
class_name CombatVisualPoseSet
extends Resource

@export var idle: CombatVisualPose
@export var wind_up: CombatVisualPose
@export var strike: CombatVisualPose
@export var counter_strike: CombatVisualPose
@export var hurt: CombatVisualPose
@export var dead: CombatVisualPose
@export var recovery: CombatVisualPose
@export var melee_choreography: BattleMeleeChoreography
@export var beam_visual: BattleBeamVisual
@export var motion_trail: PackedScene
@export var soul_absorption: PackedScene


func pose_for(state: StringName) -> CombatVisualPose:
	match state:
		&"idle":
			return idle
		&"wind_up":
			return wind_up
		&"strike":
			return strike
		&"hurt":
			return hurt
		&"dead":
			return dead
		&"recovery":
			return recovery
	return null
