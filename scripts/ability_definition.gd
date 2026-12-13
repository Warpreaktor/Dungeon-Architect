class_name AbilityDefinition
extends Resource

## Неизменяемый справочник способностей. HP, доступность и цепочки живут в BattleState.
enum Category { ATTACK, DEFENSE, SUPPORT, SPECIAL }
enum Target { SELF, ENEMY, ALLY, FRIENDLY }
enum DamageDelivery { MELEE, RANGED, MAGIC }
enum DamageSource { LEGACY, WEAPON, MAGIC, UNARMED }

const UNLIMITED_RANGE: int = -1

@export var ability_id: String = ""
@export var ai_pattern_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var description_data: Resource
@export var icon: Texture2D
@export var icon_art: Texture2D
@export var melee_choreography: BattleMeleeChoreography
@export var impact_profile: BattleImpactProfile
@export var category: Category = Category.ATTACK
@export var target: Target = Target.ENEMY
@export_range(0, 999, 1) var minimum_range: int = 0
@export_range(-1, 999, 1) var maximum_range: int = UNLIMITED_RANGE
## Сила применяется только к ближним атакующим эффектам.
@export var damage_delivery: DamageDelivery = DamageDelivery.MELEE
@export var damage_source: DamageSource = DamageSource.LEGACY
@export var uses_personal_magic_bonus: bool = false
@export var requirements: Array[AbilityRequirementDefinition] = []
@export var effects: Array[AbilityEffectDefinition] = []
## Необязательные затраты для будущих способностей: {"mana": 4, "rage": 2}.
## Не расходуются при составлении алгоритма; только при выполнении.
@export var resource_costs: Dictionary = {}
@export var passive: bool = false
@export_range(0, 100, 1) var passive_health_threshold_percent: int = 0
@export_range(0, 1000, 1) var passive_max_damage_bonus_percent: int = 0
@export_range(0, 100, 1) var heal_on_kill_percent: int = 0
@export var prefers_ranged_targets: bool = false
@export var affects_all_enemies: bool = false
@export var requires_full_fury: bool = false
@export var arms_fury_guard: bool = false
@export_range(0, 999, 1) var fury_spend_after_cast: int = 0
@export var reset_fury_after_cast: bool = false
@export_range(0.0, 1.0, 0.01) var damage_heal_ratio: float = 0.0
@export_range(0, 999, 1) var damage_heal_cap: int = 0
@export_range(0, 20, 1) var cooldown_turns: int = 0
@export_range(-1, 100, 1) var energy_at_most_percent: int = -1


func validation_error() -> String:
	if ability_id.strip_edges().is_empty() or ability_id != ability_id.strip_edges():
		return "Некорректный ID способности"
	if display_name.strip_edges().is_empty():
		return "Отсутствует название способности"
	if effects.is_empty() and not passive:
		return "Способность не содержит эффектов"
	if damage_delivery < DamageDelivery.MELEE or damage_delivery > DamageDelivery.MAGIC:
		return "Некорректный вид урона"
	if damage_source < DamageSource.LEGACY or damage_source > DamageSource.UNARMED:
		return "Некорректный источник урона"
	if damage_source != DamageSource.LEGACY and (damage_source == DamageSource.MAGIC) != (damage_delivery == DamageDelivery.MAGIC):
		return "Источник урона не соответствует виду атаки"
	if target < Target.SELF or target > Target.FRIENDLY:
		return "Некорректное правило цели"
	if minimum_range < 0 or (maximum_range != UNLIMITED_RANGE and maximum_range < minimum_range):
		return "Некорректная дальность"
	for resource_id in resource_costs:
		var cost: Variant = resource_costs[resource_id]
		if typeof(resource_id) != TYPE_STRING or str(resource_id).strip_edges().is_empty():
			return "Некорректный ID ресурса"
		if typeof(cost) != TYPE_INT or int(cost) < 0:
			return "Стоимость ресурса должна быть неотрицательным целым числом"
	for requirement in requirements:
		if requirement == null:
			return "Пустое требование"
		var requirement_error: String = requirement.validation_error()
		if not requirement_error.is_empty():
			return requirement_error
	for effect in effects:
		if effect == null:
			return "Пустой эффект"
		var effect_error: String = effect.validation_error()
		if not effect_error.is_empty():
			return effect_error
	return ""


func requirements_met(participant: BattleParticipant) -> bool:
	if participant == null or not participant.is_alive():
		return false
	return requirements_failure(participant).is_empty()


func requirements_failure(participant: BattleParticipant) -> String:
	if participant == null or not participant.is_alive():
		return "Участник боя недоступен"
	if damage_source == DamageSource.WEAPON:
		var expected_kind: int = ItemDefinition.WeaponKind.RANGED if damage_delivery == DamageDelivery.RANGED else ItemDefinition.WeaponKind.MELEE
		if is_personal_armament_action(participant):
			var armament: PersonalArmamentDefinition = participant.personal_armament_state().definition
			var expected_source: int = PersonalArmamentDefinition.PhysicalSource.RANGED if damage_delivery == DamageDelivery.RANGED else PersonalArmamentDefinition.PhysicalSource.MELEE
			if armament.physical_source != expected_source:
				return "Неподходящий источник физической атаки"
		else:
			var weapon: ItemDefinition = participant.serviceable_weapon_with_grip()
			if weapon == null or weapon.weapon_kind != expected_kind:
				return "Нужно подходящее исправное оружие"
	for requirement in requirements:
		if requirement == null:
			return "Некорректное требование"
		if not requirement.is_met(participant):
			return requirement.failure_reason()
	return ""



func is_personal_armament_action(participant: BattleParticipant) -> bool:
	if damage_source not in [DamageSource.WEAPON, DamageSource.LEGACY] or damage_delivery == DamageDelivery.MAGIC or MonsterWeaponStrike.is_weapon_strike(ability_id):
		return false
	if participant == null or (participant.team_id == "enemies" and damage_source != DamageSource.WEAPON):
		return false
	var personal := participant.personal_armament_state()
	return personal != null and personal.definition != null


func uses_weapon_damage(participant: BattleParticipant) -> bool:
	if participant == null or damage_delivery == DamageDelivery.MAGIC:
		return false
	match damage_source:
		DamageSource.WEAPON:
			return true
		DamageSource.MAGIC, DamageSource.UNARMED:
			return false
		_:
			return participant.team_id != "enemies" or MonsterWeaponStrike.is_weapon_strike(ability_id)


func resource_cost(resource_id: String, participant: BattleParticipant = null) -> int:
	if resource_id == "energy" and participant != null and not participant.energy_enabled:
		return 0
	return int(resource_costs.get(resource_id, 0))


## Проверка выполняется перед каждой попыткой применения, до списания.
func resource_failure(participant: BattleParticipant) -> String:
	if participant == null:
		return "Нет участника боя"
	for resource_id in resource_costs:
		var needed: int = resource_cost(str(resource_id), participant)
		if needed < 0:
			return "Некорректная стоимость ресурса"
		var available: int = participant.current_energy() if resource_id == "energy" else int(participant.resource_amounts.get(resource_id, 0))
		if needed > 0 and available < needed:
			return "Недостаточно Энергии (нужно %d)" % needed if resource_id == "energy" else "Недостаточно ресурса «%s» (нужно %d)" % [resource_id, needed]
	return ""


func unavailable_reason(participant: BattleParticipant, ignore_fury: bool = false) -> String:
	if participant == null or not participant.is_alive():
		return "Участник боя недоступен"
	if AbilityCatalog.is_personal_ability_locked(participant, ability_id):
		return "Приём заблокирован"
	for status in participant.statuses.values():
		if str(status.get("blocked_ability_id", "")) == ability_id:
			return "Приём временно заблокирован"
	if passive:
		return "Пассивная способность"
	if requires_full_fury and not ignore_fury and not participant.is_fury_unleashed():
		return "Требуется Срыв"
	if int(participant.energy_cooldowns.get(ability_id, 0)) > 0:
		return "Способность восстанавливается"
	if participant.energy_enabled and energy_at_most_percent >= 0 and float(participant.current_energy()) > float(participant.max_energy) * float(energy_at_most_percent) / 100.0:
		return "Требуется низкий запас Энергии"
	for effect in effects:
		if effect.kind in [AbilityEffectDefinition.Kind.MEDITATE, AbilityEffectDefinition.Kind.TRANSFER_ENERGY] and not participant.energy_enabled:
			return "Энергия не используется"
		if effect.kind == AbilityEffectDefinition.Kind.MEDITATE and participant.current_energy() >= participant.max_energy:
			return "Энергия уже полная"
	var requirement_problem: String = requirements_failure(participant)
	return requirement_problem if not requirement_problem.is_empty() else resource_failure(participant)


func passive_damage_bonus(participant: BattleParticipant) -> float:
	if not passive or participant == null or passive_health_threshold_percent <= 0 or participant.max_health <= 0:
		return 0.0
	var health_percent: float = float(participant.health) * BattleMath.PERCENT_SCALE / float(participant.max_health)
	var lost: float = clampf(1.0 - health_percent / float(passive_health_threshold_percent), 0.0, 1.0)
	return lost * float(passive_max_damage_bonus_percent) / float(BattleMath.PERCENT_SCALE)


func get_description(participant: BattleParticipant = null) -> String:
	if description.strip_edges().is_empty():
		return get_mechanics_description()
	var values: Dictionary = DescriptionTemplate.numeric_values(self)
	values["damage_heal_percent"] = damage_heal_ratio * BattleMath.PERCENT_SCALE
	values["cost_energy"] = resource_cost("energy", participant)
	for resource_id in resource_costs:
		values["cost_" + str(resource_id)] = resource_cost(str(resource_id), participant)
	values.merge(DescriptionTemplate.numeric_values(description_data, "data_"))
	for index in effects.size():
		var effect: AbilityEffectDefinition = effects[index]
		if effect == null:
			continue
		var prefix: String = "effect_%d_" % index
		values.merge(DescriptionTemplate.numeric_values(effect, prefix))
		values[prefix + "status_modifier"] = effect.effective_status_modifier()
		values[prefix + "duration_phases"] = DescriptionTemplate.phases(effect.duration_ticks)
		values[prefix + "status_duration"] = effect.status_duration_description()
		values[prefix + "stack_description"] = effect.stack_description()
		values[prefix + "armor_pierce_percent"] = effect.armor_pierce_fraction * BattleMath.PERCENT_SCALE
		values[prefix + "damage_multiplier"] = effect.effective_damage_multiplier()
		values[prefix + "damage_percent"] = effect.effective_damage_multiplier() * BattleMath.PERCENT_SCALE
		values[prefix + "maximum_adjacent_targets"] = effect.maximum_adjacent_targets()
		values[prefix + "base_damage"] = effect.effective_base_damage()
		if effect.vs_low_health_multiplier > 0.0 and effect.effective_damage_multiplier() > 0.0:
			values[prefix + "low_health_bonus_percent"] = (effect.vs_low_health_multiplier / effect.effective_damage_multiplier() - 1.0) * BattleMath.PERCENT_SCALE
		values[prefix + "hit_count_text"] = DescriptionTemplate.quantity(effect.hit_count, "удар", "удара", "ударов")
	return DescriptionTemplate.render(description, values)


func get_mechanics_description() -> String:
	return "\n".join(AbilityMechanicsText.mechanics(self))
