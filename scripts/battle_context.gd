class_name BattleContext
extends RefCounted

var participants: Dictionary = {}
var rng: RandomNumberGenerator
var current_tick: int = 0
var round_number: int = 0
var positions: Dictionary = {}
var formation_slots: Dictionary = {}
var redirects: Dictionary = {}
var counter_multiplier: float = 0.0
var counter_ability_id: String = ""
var focused_attacker_id: String = ""
var focused_target_id: String = ""
var focused_accuracy_bonus: int = 0
var battle_bond: BattleBondDefinition
var bond_guardian_id: String = ""
var bond_commander_id: String = ""
var bond_mounted: bool = false


func _init(
		fighters: Dictionary = {},
		generator: RandomNumberGenerator = null,
		tick: int = 0,
		spatial_positions: Dictionary = {},
		active_redirects: Dictionary = {},
		active_counter_multiplier: float = 0.0,
		counter_id: String = "",
		marked_attacker_id: String = "",
		marked_target_id: String = "",
		marked_accuracy_bonus: int = 0
) -> void:
	participants = fighters
	rng = generator
	current_tick = tick
	positions = spatial_positions
	redirects = active_redirects
	counter_multiplier = active_counter_multiplier
	counter_ability_id = counter_id
	focused_attacker_id = marked_attacker_id
	focused_target_id = marked_target_id
	focused_accuracy_bonus = marked_accuracy_bonus


func get_participant(participant_id: String) -> BattleParticipant:
	return participants.get(participant_id) as BattleParticipant


func active_grip(actor_id: String) -> Dictionary:
	for target in participants.values():
		if not target.is_alive():
			continue
		for status_id in target.statuses:
			var status: Dictionary = target.statuses[status_id]
			if not bool(status.get("immobilizes", false)):
				continue
			var source_id: String = str(status.get("source_id", ""))
			var source := get_participant(source_id)
			if source == null or not source.is_alive():
				continue
			if actor_id == target.participant_id or actor_id == source_id:
				return {"source_id": source_id, "target_id": target.participant_id, "status_id": str(status_id), "ability_id": str(status.get("ability_id", status_id))}
	return {}


func action_blocked(actor_id: String) -> bool:
	return not active_grip(actor_id).is_empty()


func preferred_target_ids(ability: AbilityDefinition, candidates: Array[String]) -> Array[String]:
	if ability == null or not ability.prefers_ranged_targets:
		return candidates
	var ranged: Array[String] = []
	for target_id in candidates:
		var target := get_participant(target_id)
		if target != null and target.has_ranged_armament():
			ranged.append(target_id)
	return ranged if not ranged.is_empty() else candidates


func target_error(source_id: String, target_id: String, ability: AbilityDefinition) -> String:
	var source: BattleParticipant = get_participant(source_id)
	if source == null or not source.is_alive():
		return "Участник недоступен"
	if ability == null:
		return "Неизвестный приём"
	var target: BattleParticipant = get_participant(target_id)
	if target == null or not target.is_alive() or (target_id != source_id and not target.is_targetable):
		return "Цель недоступна"
	match ability.target:
		AbilityDefinition.Target.SELF:
			if source_id != target_id:
				return "Требуется цель: сам участник"
		AbilityDefinition.Target.ENEMY:
			if source_id == target_id or source.team_id == target.team_id:
				return "Недопустимая цель"
		AbilityDefinition.Target.ALLY:
			if source_id == target_id or source.team_id != target.team_id:
				return "Недопустимая цель"
		AbilityDefinition.Target.FRIENDLY:
			if source.team_id != target.team_id:
				return "Недопустимая цель"
		_:
			return "Неизвестное правило выбора цели"
	var bond_problem := _bond_target_error(source_id, target_id, ability.ability_id)
	if not bond_problem.is_empty():
		return bond_problem
	for effect in ability.effects:
		if effect.immobilizes and (action_blocked(source_id) or action_blocked(target_id)):
			return "Участник уже связан захватом"
		if effect.kind == AbilityEffectDefinition.Kind.DRAIN_ENERGY and EnergyAbilityResolver.available_drain(target, effect) <= 0:
			return "У цели нет доступной Энергии"
		if effect.kind == AbilityEffectDefinition.Kind.TRANSFER_ENERGY and (not target.energy_enabled or target.current_energy() >= target.max_energy):
			return "Энергия союзника уже полная"
		if effect.kind == AbilityEffectDefinition.Kind.DELAYED_DAMAGE and source.energy_delayed_attacks.has(target_id):
			return "На цели уже есть отложенная атака"
		if effect.kind == AbilityEffectDefinition.Kind.RESONANCE_SEAL and target.energy_resonance_charges > 0:
			return "Цель уже отмечена Печатью"
	if positions.has(source_id) and positions.has(target_id):
		var source_pos: Vector2i = positions[source_id]
		var target_pos: Vector2i = positions[target_id]
		var delta: Vector2i = target_pos - source_pos
		var steps: int = absi(delta.x) + absi(delta.y)
		if steps < ability.minimum_range or (
				ability.maximum_range != AbilityDefinition.UNLIMITED_RANGE
				and steps > ability.maximum_range
		):
			return "Цель вне дальности"
	return ""


func target_ids(source_id: String, ability: AbilityDefinition) -> Array[String]:
	var result: Array[String] = []
	for id in participants:
		var candidate_id: String = str(id)
		if target_error(source_id, candidate_id, ability).is_empty():
			result.append(candidate_id)
	result.sort()
	return result


func adjacent_target_ids(source_id: String, target_id: String, ability: AbilityDefinition, each_side: int) -> Array[String]:
	if not target_error(source_id, target_id, ability).is_empty():
		return []
	var target := get_participant(target_id)
	var formation: Array[String] = []
	for id in participants:
		var participant := get_participant(str(id))
		if participant != null and participant.team_id == target.team_id and participant.is_alive() and participant.is_targetable:
			formation.append(str(id))
	var index := formation.find(target_id)
	if index < 0:
		return []
	var targets: Array[String] = [target_id]
	for distance in range(1, each_side + 1):
		if index - distance >= 0:
			targets.append(formation[index - distance])
		if index + distance < formation.size():
			targets.append(formation[index + distance])
	return targets


func sweep_target_ids(source_id: String, target_id: String, ability: AbilityDefinition, each_side: int) -> Array[String]:
	if not target_error(source_id, target_id, ability).is_empty():
		return []
	var result: Array[String] = [target_id]
	for center_id in [target_id, source_id]:
		for id in _formation_neighbors(center_id, each_side):
			if id != source_id and not result.has(id):
				result.append(id)
	return result


func damage_target_candidates(source_id: String, target_id: String, ability: AbilityDefinition, effect: AbilityEffectDefinition) -> Array[String]:
	if effect.include_source_neighbors:
		return sweep_target_ids(source_id, target_id, ability, effect.adjacent_targets_each_side)
	if effect.adjacent_targets_each_side > 0:
		return adjacent_target_ids(source_id, target_id, ability, effect.adjacent_targets_each_side)
	var candidates: Array[String] = [target_id]
	if effect.distinct_targets > 0:
		for id in target_ids(source_id, ability):
			if id != target_id:
				candidates.append(id)
	return candidates


func preview_affected_targets(source_id: String, target_id: String, ability: AbilityDefinition) -> Dictionary:
	if not target_error(source_id, target_id, ability).is_empty():
		return {}
	var targets: Dictionary = {target_id: true}
	if ability.affects_all_enemies:
		for id in target_ids(source_id, ability):
			targets[id] = true
		return targets
	for effect in ability.effects:
		if effect == null or not effect.is_area_damage():
			continue
		var candidates := damage_target_candidates(source_id, target_id, ability, effect)
		var unique_count: int = effect.distinct_target_count(effect.hit_count_for(get_participant(source_id)))
		var guaranteed := effect.adjacent_targets_each_side > 0 or unique_count >= candidates.size()
		for id in candidates:
			targets[id] = bool(targets.get(id, false)) or guaranteed or id == target_id
	return targets


func _formation_neighbors(center_id: String, each_side: int) -> Array[String]:
	var center := get_participant(center_id)
	var result: Array[String] = []
	if center == null:
		return result
	var occupied: Dictionary = {}
	var unplaced: Array[String] = []
	for id in participants:
		var participant := get_participant(str(id))
		if participant == null or participant.team_id != center.team_id:
			continue
		var slot := int(formation_slots.get(id, -1))
		if slot >= 0 and not occupied.has(slot):
			occupied[slot] = str(id)
		else:
			unplaced.append(str(id))
	var next_slot := 0
	for id in unplaced:
		while occupied.has(next_slot):
			next_slot += 1
		occupied[next_slot] = id
	var center_slot: int = int(occupied.find_key(center_id))
	for distance in range(1, each_side + 1):
		for slot in [center_slot - distance, center_slot + distance]:
			var id := str(occupied.get(slot, ""))
			var neighbor := get_participant(id)
			if neighbor != null and neighbor.is_alive() and neighbor.is_targetable:
				result.append(id)
	return result


func resolve_action_target_id(source_id: String, target_id: String, ability: AbilityDefinition) -> String:
	if ability == null or ability.target == AbilityDefinition.Target.SELF or ability.affects_all_enemies or rng == null:
		return target_id
	var source := get_participant(source_id)
	var selected := get_participant(target_id)
	if source == null or selected == null:
		return target_id
	if not source.statuses.values().any(func(status: Dictionary) -> bool: return bool(status.get("randomizes_target", false))):
		return target_id
	var candidates: Array[String] = []
	for candidate_id in target_ids(source_id, ability):
		if get_participant(candidate_id).team_id == selected.team_id:
			candidates.append(candidate_id)
	return candidates[rng.randi_range(0, candidates.size() - 1)] if candidates.size() > 1 else target_id


func default_target_id(source_id: String, ability: AbilityDefinition) -> String:
	var candidates: Array[String] = target_ids(source_id, ability)
	return candidates[0] if not candidates.is_empty() else ""


func choose_target_id(source_id: String, ability: AbilityDefinition) -> String:
	return choose_from_target_ids(source_id, preferred_target_ids(ability, target_ids(source_id, ability)))


func choose_from_target_ids(source_id: String, candidates: Array[String]) -> String:
	if candidates.is_empty():
		return ""
	if source_id == focused_attacker_id and candidates.has(focused_target_id):
		return focused_target_id
	if candidates.size() == 1 or rng == null:
		return candidates[0]
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func opponent_for(source_id: String) -> BattleParticipant:
	var source: BattleParticipant = get_participant(source_id)
	if source == null:
		return null
	for id in participants:
		var candidate: BattleParticipant = get_participant(str(id))
		if candidate != null and candidate.is_alive() and candidate.is_targetable and candidate.team_id != source.team_id:
			return candidate
	return null


func _bond_target_error(source_id: String, target_id: String, ability_id: String) -> String:
	if battle_bond == null:
		return ""
	var guardian := get_participant(bond_guardian_id)
	var commander := get_participant(bond_commander_id)
	if source_id == bond_commander_id:
		if ability_id == battle_bond.heal_ability_id and (not bond_mounted or target_id != bond_guardian_id):
			return "Лечение доступно только своему спутнику в симбиозе"
		if ability_id == battle_bond.split_ability_id and not bond_mounted:
			return "Уже отделён"
		if ability_id == battle_bond.rejoin_ability_id and (bond_mounted or guardian == null or not guardian.is_alive()):
			return "Нельзя соединиться"
	if source_id == bond_guardian_id:
		if ability_id == battle_bond.mounted_attack_ability_id and not bond_mounted:
			return "Приём доступен только в объединённой форме"
		if ability_id == battle_bond.solo_attack_ability_id and bond_mounted:
			return "Приём доступен только после разделения"
	if source_id == bond_guardian_id and ability_id == battle_bond.protect_ability_id:
		if commander == null or not commander.is_alive():
			return "Некого прикрывать"
		if bond_mounted:
			return "Прикрытие доступно только после разделения"
	return ""
