class_name MonsterAiPolicy
extends Resource

@export var basic_ability_id: String = ""
@export var fallback_ability_id: String = ""
@export_storage var rest_ability_id: String = ""
@export var ability_rules: Array[MonsterAiAbilityRule] = []
@export var modifiers: Array[MonsterAiModifier] = []


func rule_for(ability_id: String) -> MonsterAiAbilityRule:
	for rule in ability_rules:
		if rule != null and rule.ability_id == ability_id:
			return rule
	return null
