class_name AbilityRequirementDefinition
extends Resource

## Набор условий доступности приёма для участника.
enum Kind { WEAPON, SHIELD, TWO_HANDED_WEAPON, HEALTH_AT_LEAST_PERCENT, SPECIFIC_WEAPON, WEAPON_TAGS, FREE_HANDS, FREE_HANDS_OR_WEAPON_TAGS }

@export var kind: Kind = Kind.WEAPON
@export_range(1, 100, 1) var min_health_percent: int = 1
@export var weapon_item_id: String = ""
@export var weapon_tags: PackedStringArray = []
@export_range(1, 2, 1) var minimum_free_hands: int = 1


func validation_error() -> String:
	if kind < Kind.WEAPON or kind > Kind.FREE_HANDS_OR_WEAPON_TAGS:
		return "Неизвестное требование"
	if kind == Kind.HEALTH_AT_LEAST_PERCENT and (min_health_percent < 1 or min_health_percent > 100):
		return "Процент здоровья должен быть от 1 до 100"
	if kind == Kind.SPECIFIC_WEAPON and weapon_item_id.is_empty():
		return "Нужен ID оружия"
	if kind in [Kind.WEAPON_TAGS, Kind.FREE_HANDS_OR_WEAPON_TAGS]:
		if weapon_tags.is_empty():
			return "Нужны признаки оружия"
		for tag in weapon_tags:
			if tag.strip_edges().is_empty() or tag != tag.strip_edges():
				return "Некорректный признак оружия"
	if kind in [Kind.FREE_HANDS, Kind.FREE_HANDS_OR_WEAPON_TAGS] and minimum_free_hands not in [1, 2]:
		return "Некорректное число свободных рук"
	return ""


func is_met(participant: BattleParticipant) -> bool:
	if participant == null or not participant.is_alive() or not validation_error().is_empty():
		return false
	match kind:
		Kind.WEAPON:
			return participant.serviceable_weapon_with_grip() != null
		Kind.SHIELD:
			return participant.has_serviceable_shield()
		Kind.TWO_HANDED_WEAPON:
			var weapon: ItemDefinition = participant.serviceable_weapon_with_grip()
			return weapon != null and weapon.two_handed
		Kind.SPECIFIC_WEAPON:
			return participant.serviceable_weapon_with_grip() != null and participant.equipped_weapon_id == weapon_item_id
		Kind.WEAPON_TAGS:
			return _weapon_tags_met(participant)
		Kind.FREE_HANDS:
			return participant.free_hand_count() >= minimum_free_hands
		Kind.FREE_HANDS_OR_WEAPON_TAGS:
			return participant.free_hand_count() >= minimum_free_hands or _weapon_tags_met(participant)
		Kind.HEALTH_AT_LEAST_PERCENT:
			return participant.max_health > 0 and participant.health * BattleMath.PERCENT_SCALE >= participant.max_health * min_health_percent
	return false


func _weapon_tags_met(participant: BattleParticipant) -> bool:
	var weapon: ItemDefinition = participant.serviceable_weapon_with_grip()
	return weapon != null and weapon.has_weapon_tags(weapon_tags)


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
		Kind.WEAPON_TAGS:
			return "Нужно подходящее исправное оружие"
		Kind.FREE_HANDS:
			return "Требуются свободные руки" if minimum_free_hands == 2 else "Нужна свободная рука"
		Kind.FREE_HANDS_OR_WEAPON_TAGS:
			return "Нужны свободные руки или подходящее исправное оружие"
		Kind.HEALTH_AT_LEAST_PERCENT:
			return "Нужно минимум %d%% HP" % min_health_percent
	return "Требование не выполнено"
