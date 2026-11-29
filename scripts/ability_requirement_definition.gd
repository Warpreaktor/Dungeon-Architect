class_name AbilityRequirementDefinition
extends Resource

## Набор условий доступности приёма для участника.
enum Kind { WEAPON, SHIELD, TWO_HANDED_WEAPON, HEALTH_AT_LEAST_PERCENT, SPECIFIC_WEAPON }

@export var kind: Kind = Kind.WEAPON
@export_range(1, 100, 1) var min_health_percent: int = 1
@export var weapon_item_id: String = ""


func validation_error() -> String:
	if kind < Kind.WEAPON or kind > Kind.SPECIFIC_WEAPON:
		return "Неизвестное требование"
	if kind == Kind.HEALTH_AT_LEAST_PERCENT and (min_health_percent < 1 or min_health_percent > 100):
		return "Процент здоровья должен быть от 1 до 100"
	if kind == Kind.SPECIFIC_WEAPON and weapon_item_id.is_empty():
		return "Нужен ID оружия"
	return ""


func is_met(participant: BattleParticipant) -> bool:
	if participant == null or not participant.is_alive():
		return false
	match kind:
		Kind.WEAPON:
			return participant.has_serviceable_weapon()
		Kind.SHIELD:
			return participant.has_serviceable_shield()
		Kind.TWO_HANDED_WEAPON:
			var weapon: ItemDefinition = ItemCatalog.get_item(participant.equipped_weapon_id)
			return participant.has_serviceable_weapon() and weapon != null and weapon.two_handed
		Kind.SPECIFIC_WEAPON:
			return participant.has_serviceable_weapon() and participant.equipped_weapon_id == weapon_item_id
		Kind.HEALTH_AT_LEAST_PERCENT:
			return participant.max_health > 0 and participant.health * BattleMath.PERCENT_SCALE >= participant.max_health * min_health_percent
	return false


func failure_reason() -> String:
	match kind:
		Kind.WEAPON:
			return "Нужно оружие"
		Kind.SHIELD:
			return "Нужен целый экипированный щит"
		Kind.TWO_HANDED_WEAPON:
			return "Нужно двуручное оружие"
		Kind.SPECIFIC_WEAPON:
			var weapon: ItemDefinition = ItemCatalog.get_item(weapon_item_id)
			return "Нужно оружие «%s»" % (weapon.display_name if weapon != null else weapon_item_id)
		Kind.HEALTH_AT_LEAST_PERCENT:
			return "Нужно минимум %d%% HP" % min_health_percent
	return "Требование не выполнено"
