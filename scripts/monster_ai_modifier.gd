class_name MonsterAiModifier
extends Resource


func modify_abilities(_context: MonsterAiContext, abilities: Array[String]) -> Array[String]:
	return abilities


func modify_targets(_context: MonsterAiContext, _ability: AbilityDefinition, targets: Array[String]) -> Array[String]:
	return targets


func before_execute(_context: MonsterAiContext, decision: Dictionary) -> Dictionary:
	return decision


func after_execute(_context: MonsterAiContext, _decision: Dictionary, _result: Dictionary) -> void:
	pass
