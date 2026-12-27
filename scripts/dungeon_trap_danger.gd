class_name DungeonTrapDanger
extends RefCounted


static func estimate(trap: TrapDefinition, baseline: GameSession, hidden: bool, cancellation: GenerationCancellation = null) -> Dictionary:
	if trap == null or baseline == null or baseline.party.is_empty() or trap.check_die_sides < 1 or GenerationCancellation.requested(cancellation):
		return {}
	var detected := not hidden
	var crossing := _zero()
	var best_disarm := 0.0
	var options: Array[Dictionary] = []
	var targets := 0
	for index in range(baseline.party.size()):
		if GenerationCancellation.requested(cancellation):
			return {}
		var member := baseline.party[index]
		if member.health <= 0:
			continue
		detected = detected or trap.can_detect(member)
		var effect := _failure_effect(trap, baseline, index, cancellation)
		if effect.is_empty():
			return {}
		var avoid := trap.check_probability(member)
		var disarm := trap.check_probability(member, true)
		best_disarm = maxf(best_disarm, disarm)
		if trap.target_policy != "actor" or targets == 0:
			_add(crossing, effect, 1.0 - avoid)
			targets += 1
		options.append({"hero_id": member.definition.hero_id, "avoid_probability": avoid, "disarm_probability": disarm, "failure": effect})
	var disarm_options: Array[Dictionary] = []
	if detected:
		for option in options:
			var expected := _zero()
			var failure_probability: float = 1.0 - float(option.disarm_probability)
			if trap.effects_on_failed_disarm:
				_add(expected, option.failure, failure_probability)
			if trap.target_policy == "actor":
				_add(expected, option.failure, failure_probability * (1.0 - float(option.avoid_probability)))
			else:
				_add(expected, crossing, failure_probability)
			disarm_options.append({"hero_id": option.hero_id, "expected": expected})
	return {"detected": detected, "targets": targets, "best_disarm_probability": best_disarm, "crossing": crossing,
		"members": options, "disarm_options": disarm_options, "repeatable": not trap.disarm_on_trigger}


static func _failure_effect(trap: TrapDefinition, baseline: GameSession, index: int, cancellation: GenerationCancellation) -> Dictionary:
	var session := baseline.copy_for_forecast()
	if session == null:
		return {}
	var target := session.party[index]
	# Оценивается отдельное срабатывание без накопленных периодических эффектов.
	target.overworld_statuses.clear()
	var initial_hp := target.health
	var initial_durability := DungeonCombatLoad._durability(target)
	TrapExecutor.apply(session, trap, target, {}, 1.0, true)
	var direct := initial_hp - target.health
	var periodic := 0
	if trap.applies_overworld_status():
		for tick in range(trap.overworld_status_ticks):
			if GenerationCancellation.requested(cancellation):
				return {}
			if target.health <= 0 or not target.overworld_statuses.has(trap.overworld_status_id):
				break
			target.overworld_statuses[trap.overworld_status_id]["steps_until_tick"] = 1
			var before := target.health
			target.advance_overworld_statuses()
			periodic += before - target.health
	var result := {"hp_loss": float(direct + periodic), "direct_hp_loss": float(direct), "periodic_hp_loss": float(periodic),
		"durability_loss": float(maxi(initial_durability - DungeonCombatLoad._durability(target), 0)), "casualties": float(target.health <= 0)}
	var extra := trap.forecast_modifier(target)
	for key in extra:
		if not result.has(key) or not DungeonTrapParameters._number(extra[key]) or extra[key] < 0:
			return {}
		result[key] += extra[key]
	return result


static func _zero() -> Dictionary:
	return {"hp_loss": 0.0, "direct_hp_loss": 0.0, "periodic_hp_loss": 0.0, "durability_loss": 0.0, "casualties": 0.0}


static func _add(target: Dictionary, source: Dictionary, probability: float) -> void:
	for key in target:
		target[key] += float(source[key]) * probability
