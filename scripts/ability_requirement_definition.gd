class_name AbilityRequirementDefinition
extends Resource

enum Kind { HEALTH_AT_LEAST_PERCENT = 3 }

@export var kind: Kind = Kind.HEALTH_AT_LEAST_PERCENT
@export_range(1, 100, 1) var min_health_percent: int = 1


func validation_error() -> String:
	if kind != Kind.HEALTH_AT_LEAST_PERCENT:
		return "Неизвестное требование"
	if min_health_percent < 1 or min_health_percent > 100:
		return "Процент здоровья должен быть от 1 до 100"
	return ""


func is_met(participant: BattleParticipant) -> bool:
	return participant != null and participant.is_alive() and validation_error().is_empty() and participant.max_health > 0 and participant.health * BattleMath.PERCENT_SCALE >= participant.max_health * min_health_percent


func failure_reason() -> String:
	return "Нужно минимум %d%% HP" % min_health_percent
