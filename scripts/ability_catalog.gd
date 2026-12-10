class_name AbilityCatalog
extends RefCounted

const ABILITY_DIRECTORY: String = "res://abilities"


## Общий приём выдаётся только при выполнении условия экипировки.
## Список расширяется новыми правилами без особых веток для героев.
const UNARMED_ABILITY_ID: String = "basic_strike"

const COMMON_EQUIPMENT_ABILITIES: Dictionary = {
	"guard": ItemDefinition.EquipmentSlot.SHIELD
}


static func known_ability_ids(participant: BattleParticipant) -> Array[String]:
	var ids: Array[String] = []
	if participant == null:
		return ids
	for stored_id in participant.personal_ability_ids + participant.learned_ability_ids:
		var id: String = stored_id
		if participant.monster_loadout_selected and id == participant.monster_weapon_replaced_ability_id:
			var weapon_id := equipped_weapon_ability_id(participant)
			if not weapon_id.is_empty():
				id = weapon_id
		if MonsterWeaponStrike.is_weapon_strike(id) and id != equipped_weapon_ability_id(participant):
			continue
		if get_ability(id) != null and not ids.has(id):
			ids.append(id)
	if participant.monster_loadout_selected:
		return ids
	for id in COMMON_EQUIPMENT_ABILITIES:
		if not ids.has(id) and _has_equipment(participant, int(COMMON_EQUIPMENT_ABILITIES[id])):
			ids.append(id)
	if participant.team_id == "heroes":
		var weapon_id: String = equipped_weapon_ability_id(participant)
		if not weapon_id.is_empty() and not ids.has(weapon_id):
			ids.append(weapon_id)
		elif weapon_id.is_empty() and not ids.has(UNARMED_ABILITY_ID):
			ids.append(UNARMED_ABILITY_ID)
	elif not participant.variant_loadout and not ids.has(UNARMED_ABILITY_ID):
		ids.append(UNARMED_ABILITY_ID)
	return ids


static func equipped_weapon_ability_id(participant: BattleParticipant) -> String:
	if participant == null:
		return ""
	var weapon: ItemDefinition = participant.serviceable_weapon_with_grip()
	if weapon == null or weapon.equipment_slot != ItemDefinition.EquipmentSlot.WEAPON:
		return ""
	return MonsterWeaponStrike.ability_id(weapon.item_id)


static func is_automatic_equipment_ability(ability_id: String) -> bool:
	return ability_id == UNARMED_ABILITY_ID or COMMON_EQUIPMENT_ABILITIES.has(ability_id) or MonsterWeaponStrike.is_weapon_strike(ability_id)


static func is_personal_ability_locked(participant: BattleParticipant, ability_id: String) -> bool:
	if participant == null or participant._hero_snapshot == null or participant._hero_snapshot.definition == null:
		return false
	return participant._hero_snapshot.definition.is_personal_ability_locked(ability_id)


static func uses_hero_action_slot(ability_id: String) -> bool:
	if ability_id.is_empty() or is_automatic_equipment_ability(ability_id):
		return false
	var ability: AbilityDefinition = get_ability(ability_id)
	return ability != null and not ability.passive and ability.validation_error().is_empty()


static func round_hero_ability_ids(participant: BattleParticipant) -> Array[String]:
	var ids: Array[String] = []
	if participant == null:
		return ids
	var known: Array[String] = known_ability_ids(participant)
	for index in range(mini(participant.action_slot_capacity, participant.action_chain.size())):
		var id: String = participant.action_chain[index]
		if id in known and not is_personal_ability_locked(participant, id) and uses_hero_action_slot(id) and not ids.has(id):
			ids.append(id)
	var weapon_id: String = equipped_weapon_ability_id(participant)
	if not weapon_id.is_empty() and weapon_id in known:
		ids.append(weapon_id)
	elif weapon_id.is_empty() and UNARMED_ABILITY_ID in known:
		ids.append(UNARMED_ABILITY_ID)
	for id in COMMON_EQUIPMENT_ABILITIES:
		if id in known:
			ids.append(id)
	return ids


static func round_hero_unavailable_reason(participant: BattleParticipant, ability_id: String) -> String:
	if is_personal_ability_locked(participant, ability_id):
		return "Приём заблокирован"
	if not round_hero_ability_ids(participant).has(ability_id):
		return "Приём не подготовлен к бою"
	return unavailable_reason(participant, ability_id)


static func has_round_action(participant: BattleParticipant, context: BattleContext) -> bool:
	if participant == null or context.action_blocked(participant.participant_id):
		return false
	for id in round_hero_ability_ids(participant):
		if round_hero_unavailable_reason(participant, id).is_empty() and not context.target_ids(participant.participant_id, get_ability(id)).is_empty():
			return true
	return false


static func passive_damage_multiplier(participant: BattleParticipant) -> float:
	if participant == null:
		return 1.0
	var bonus: float = 0.0
	var seen: Dictionary = {}
	for id in participant.personal_ability_ids + participant.learned_ability_ids:
		if seen.has(id) or is_personal_ability_locked(participant, id):
			continue
		seen[id] = true
		var ability: AbilityDefinition = get_ability(id)
		if ability != null and ability.passive:
			bonus += ability.passive_damage_bonus(participant)
	return 1.0 + bonus


static func knows_ability(participant: BattleParticipant, ability_id: String) -> bool:
	return ability_id in known_ability_ids(participant)


static func _has_equipment(participant: BattleParticipant, slot: int) -> bool:
	if participant == null:
		return false
	match slot:
		ItemDefinition.EquipmentSlot.SHIELD:
			return participant.has_serviceable_shield()
	return false


static func get_ability(ability_id: String) -> AbilityDefinition:
	if MonsterWeaponStrike.is_weapon_strike(ability_id):
		return MonsterWeaponStrike.make_ability(ability_id)
	return ResourceCatalog.load_by_id(ABILITY_DIRECTORY, ability_id) as AbilityDefinition


static func list_ids() -> Array[String]:
	return ResourceCatalog.list_ids(ABILITY_DIRECTORY)


static func validate_definitions(definitions: Array[AbilityDefinition]) -> Array[String]:
	var errors: Array[String] = []
	var seen: Dictionary = {}
	for ability in definitions:
		if ability == null:
			errors.append("Пустой ресурс способности")
			continue
		var problem: String = ability.validation_error()
		if not problem.is_empty():
			errors.append("%s: %s" % [ability.ability_id, problem])
		if seen.has(ability.ability_id):
			errors.append("Повтор ID способности: %s" % ability.ability_id)
		seen[ability.ability_id] = true
	return errors


static func validate_catalog() -> Array[String]:
	var definitions: Array[AbilityDefinition] = []
	var errors: Array[String] = []
	for ability_id in list_ids():
		var definition: AbilityDefinition = get_ability(ability_id)
		if definition == null:
			errors.append("Не удалось загрузить: %s" % ability_id)
			continue
		if definition.ability_id != ability_id:
			errors.append("ID файла и ресурса различаются: %s" % ability_id)
		definitions.append(definition)
	errors.append_array(validate_definitions(definitions))
	return errors


static func available_abilities(participant: BattleParticipant) -> Array[AbilityDefinition]:
	var result: Array[AbilityDefinition] = []
	if participant == null:
		return result
	for ability_id in known_ability_ids(participant):
		var ability: AbilityDefinition = get_ability(ability_id)
		if ability != null:
			result.append(ability)
	return result


static func can_prepare(participant: BattleParticipant, ability_id: String) -> bool:
	if participant == null:
		return false
	if not knows_ability(participant, ability_id) or is_personal_ability_locked(participant, ability_id):
		return false
	var ability: AbilityDefinition = get_ability(ability_id)
	return ability != null and ability.validation_error().is_empty() and ability.unavailable_reason(participant).is_empty()


static func unavailable_reason(participant: BattleParticipant, ability_id: String) -> String:
	if participant == null or not knows_ability(participant, ability_id):
		return "Приём не изучен"
	if is_personal_ability_locked(participant, ability_id):
		return "Приём заблокирован"
	var ability: AbilityDefinition = get_ability(ability_id)
	if ability == null:
		return "Неизвестный приём"
	var problem: String = ability.validation_error()
	return problem if not problem.is_empty() else ability.unavailable_reason(participant)
