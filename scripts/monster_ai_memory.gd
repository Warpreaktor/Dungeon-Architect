class_name MonsterAiMemory
extends RefCounted

var data: Dictionary = {}
var action_count: int = 0
var last_decision: Dictionary = {}
var last_result: Dictionary = {}


func record_action(decision: Dictionary, result: Dictionary) -> void:
	action_count += 1
	last_decision = decision.duplicate(true)
	last_result = result.duplicate(true)
