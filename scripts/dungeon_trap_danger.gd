class_name DungeonTrapDanger
extends RefCounted


static func estimate(trap: TrapDefinition, baseline: GameSession, hidden: bool, cancellation: GenerationCancellation = null) -> Dictionary:
	if trap == null or baseline == null or baseline.party.is_empty() or trap.check_die_sides < 1 or GenerationCancellation.requested(cancellation):
		return {}
	var forecast_traps := _mean_traps(trap)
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
		var effect := _failure_effect(forecast_traps, baseline, index, cancellation)
		if effect.is_empty():
			return {}
		var avoid := trap.check_probability(member)
		var disarm := trap.check_probability(member, true)
		best_disarm = maxf(best_disarm, disarm)
		if trap.target_policy != "actor" or targets == 0:
			_add(crossing, effect, 1.0 - avoid)
			targets += 1
		var failed_disarm := _zero()
		if trap.effects_on_failed_disarm:
			failed_disarm = _failure_effect(forecast_traps, baseline, index, cancellation, TrapDefinition.FAILED_DISARM_DAMAGE_SCALE)
			if failed_disarm.is_empty():
				return {}
		options.append({"hero_id": member.definition.hero_id, "avoid_probability": avoid,
			"disarm_probability": disarm, "failure": effect, "failed_disarm": failed_disarm})
	var disarm_options: Array[Dictionary] = []
	if detected:
		for option in options:
			var expected := _zero()
			var failure_probability: float = 1.0 - float(option.disarm_probability)
			if trap.effects_on_failed_disarm:
				var failed: Dictionary = option.failed_disarm
				_add(expected, failed, failure_probability)
			if trap.target_policy == "actor":
				_add(expected, option.failure, failure_probability * (1.0 - float(option.avoid_probability)))
			else:
				_add(expected, crossing, failure_probability)
			disarm_options.append({"hero_id": option.hero_id, "expected": expected})
	return {"detected": detected, "targets": targets, "best_disarm_probability": best_disarm, "crossing": crossing,
		"members": options, "disarm_options": disarm_options, "repeatable": not trap.disarm_on_trigger}


static func _mean_traps(trap: TrapDefinition) -> Array[TrapDefinition]:
	var direct := trap.effective_direct_damage_range().average()
	var armor := trap.effective_armor_durability_damage_range().average()
	var periodic := trap.effective_overworld_status_damage_range().average()
	if direct == floorf(direct) and armor == floorf(armor) and periodic == floorf(periodic):
		return [trap]
	var result: Array[TrapDefinition] = []
	for upper in [false, true]:
		var forecast := trap.duplicate() as TrapDefinition
		forecast.direct_damage_range = DamageRange.fixed(ceili(direct) if upper else floori(direct))
		forecast.armor_durability_damage_range = DamageRange.fixed(ceili(armor) if upper else floori(armor))
		forecast.overworld_status_damage_range = DamageRange.fixed(ceili(periodic) if upper else floori(periodic))
		result.append(forecast)
	return result


static func _failure_effect(traps: Array[TrapDefinition], baseline: GameSession, index: int, cancellation: GenerationCancellation, damage_scale: float = 1.0) -> Dictionary:
	var result := _zero()
	for trap in traps:
		if GenerationCancellation.requested(cancellation):
			return {}
		var effect := _failure_trial(trap, baseline, index, cancellation, damage_scale)
		if effect.is_empty():
			return {}
		_add(result, effect, 1.0 / traps.size())
	return result


static func _failure_trial(trap: TrapDefinition, baseline: GameSession, index: int, cancellation: GenerationCancellation, damage_scale: float) -> Dictionary:
	var session := baseline.copy_for_forecast()
	if session == null:
		return {}
	var target := session.party[index]
	# Оценивается отдельное срабатывание без накопленных периодических эффектов.
	target.overworld_statuses.clear()
	var initial_hp := target.health
	var initial_durability := DungeonCombatLoad._durability(target)
	TrapExecutor.apply(session, trap, target, {}, damage_scale, true)
	var direct := initial_hp - target.health
	var periodic := 0
	if damage_scale >= 1.0 and trap.applies_overworld_status():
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
	var extra := trap.forecast_modifier(target) if damage_scale >= 1.0 else {}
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
