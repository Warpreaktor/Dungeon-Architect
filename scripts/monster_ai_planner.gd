class_name MonsterAiPlanner
extends RefCounted


static func choose_profile(definition: MonsterDefinition, participant: BattleParticipant, current_id: String, rng: RandomNumberGenerator) -> MonsterTacticProfile:
	if definition == null or participant == null or rng == null:
		return null
	var best_priority: int = 0
	var candidates: Array[MonsterTacticProfile] = []
	for profile in definition.ai_profiles:
		if profile == null or not profile.accepts(participant) or not BattleChainPlanner.validate(profile.card_ids, participant).is_empty():
			continue
		if candidates.is_empty() or profile.priority > best_priority:
			best_priority = profile.priority
			candidates.clear()
		if profile.priority == best_priority:
			candidates.append(profile)
	if candidates.is_empty():
		return null
	if not definition.reconsider_tactics_each_phase:
		for profile in candidates:
			if profile.profile_id == current_id:
				return profile
	var total_weight: int = 0
	for profile in candidates:
		total_weight += maxi(profile.weight, 1)
	var draw: int = rng.randi_range(1, total_weight)
	for profile in candidates:
		draw -= maxi(profile.weight, 1)
		if draw <= 0:
			return profile
	return candidates.back()


static func planned_chain(profile: MonsterTacticProfile, participant: BattleParticipant, rng: RandomNumberGenerator) -> Array[String]:
	if profile == null or participant == null or rng == null or not profile.accepts(participant):
		return []
	var chain: Array[String] = profile.card_ids.duplicate()
	if profile.shuffle_cards:
		for index in range(chain.size() - 1, 0, -1):
			var swap_index: int = rng.randi_range(0, index)
			var entry: String = chain[index]
			chain[index] = chain[swap_index]
			chain[swap_index] = entry
	return chain if BattleChainPlanner.validate(chain, participant).is_empty() else []


static func choose_intermission(definition: MonsterDefinition, participant: BattleParticipant, usage: Dictionary, rng: RandomNumberGenerator) -> MonsterIntermissionAction:
	if definition == null or participant == null or rng == null:
		return null
	var highest: int = 0
	var candidates: Array[MonsterIntermissionAction] = []
	for action in definition.intermission_actions:
		if action == null or not action.accepts(participant, int(usage.get(action.identity(), 0))) or not AbilityCatalog.can_prepare(participant, action.ability_id):
			continue
		if action.chance_percent < BattleMath.PERCENT_SCALE and rng.randi_range(1, BattleMath.PERCENT_SCALE) > action.chance_percent:
			continue
		if candidates.is_empty() or action.priority > highest:
			highest = action.priority
			candidates.clear()
		if action.priority == highest:
			candidates.append(action)
	return candidates[rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else null


static func uses_round_selection(definition: MonsterDefinition) -> bool:
	return definition != null and not _basic_ability_id(definition).is_empty()


static func _basic_ability_id(definition: MonsterDefinition) -> String:
	if not definition.basic_ability_id.is_empty():
		return definition.basic_ability_id
	return definition.ai_policy.basic_ability_id if definition.ai_policy != null else definition.ai_basic_ability_id


static func _fallback_ability_id(definition: MonsterDefinition) -> String:
	return definition.ai_policy.fallback_ability_id if definition.ai_policy != null else ""


static func _rule_for(definition: MonsterDefinition, _actor: BattleParticipant, ability_id: String) -> MonsterAiAbilityRule:
	if definition.ai_policy == null:
		return null
	return definition.ai_policy.rule_for(ability_id)


static func choose_round_action(definition: MonsterDefinition, context: BattleContext, actor_id: String, round_number: int = 0) -> Dictionary:
	if not uses_round_selection(definition) or context == null or context.rng == null:
		return {}
	var actor: BattleParticipant = context.get_participant(actor_id)
	if actor == null or not actor.is_alive() or context.action_blocked(actor_id):
		return {}
	var ai := MonsterAiContext.new(context, actor_id, round_number, context.current_tick + 1, definition)
	var modifiers := _modifiers(definition)
	var candidates: Array[String] = []
	var weights: Array[float] = []
	var known := AbilityCatalog.known_ability_ids(actor)
	for ability_id in known:
		if not candidates.has(ability_id) and _selection_weight(definition, actor, ability_id) > 0.0:
			candidates.append(ability_id)
	for modifier in modifiers:
		var proposed := modifier.modify_abilities(ai, candidates.duplicate())
		candidates.clear()
		for ability_id in proposed:
			if known.has(ability_id) and not candidates.has(ability_id) and _selection_weight(definition, actor, ability_id) > 0.0:
				candidates.append(ability_id)
	for ability_id in candidates:
		weights.append(_selection_weight(definition, actor, ability_id))
	var attempted: Array[String] = []
	if not candidates.is_empty():
		attempted.append(_weighted_ability(candidates, weights, context.rng))
	var fallback_ids: Array[String] = [_basic_ability_id(definition), _fallback_ability_id(definition)]
	for ability_id in fallback_ids:
		if not ability_id.is_empty() and not attempted.has(ability_id):
			attempted.append(ability_id)
	for ability_id in attempted:
		var candidate_index := candidates.find(ability_id)
		if candidate_index >= 0:
			candidates.remove_at(candidate_index)
			weights.remove_at(candidate_index)
	while not attempted.is_empty() or not candidates.is_empty():
		var ability_id: String
		if not attempted.is_empty():
			ability_id = attempted.pop_front()
		else:
			ability_id = _weighted_ability(candidates, weights, context.rng)
			var candidate_index := candidates.find(ability_id)
			candidates.remove_at(candidate_index)
			weights.remove_at(candidate_index)
		if not AbilityCatalog.can_prepare(actor, ability_id):
			continue
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		var rule := _rule_for(definition, actor, ability_id)
		var targets := _modified_targets(ai, ability, rule, modifiers)
		var target_id: String = _choose_policy_target(context, actor_id, targets, rule, ability)
		if target_id.is_empty():
			continue
		var decision := {"ability_id": ability_id, "target_id": target_id}
		for modifier in modifiers:
			var proposed := modifier.before_execute(ai, decision.duplicate(true))
			if _valid_decision(definition, ai, proposed):
				decision = {"ability_id": proposed.ability_id, "target_id": proposed.target_id}
		if _valid_decision(definition, ai, decision):
			return decision
	return {}


static func _modifiers(definition: MonsterDefinition) -> Array[MonsterAiModifier]:
	var result: Array[MonsterAiModifier] = []
	if definition != null and definition.ai_policy != null:
		for modifier in definition.ai_policy.modifiers:
			if modifier != null:
				result.append(modifier)
	return result


static func _selection_weight(definition: MonsterDefinition, actor: BattleParticipant, ability_id: String) -> float:
	if not AbilityCatalog.can_prepare(actor, ability_id):
		return 0.0
	var rule := _rule_for(definition, actor, ability_id)
	var weight: float = rule.weight if rule != null else 1.0
	return weight if is_finite(weight) and weight > 0.0 else 0.0


static func _valid_decision(definition: MonsterDefinition, ai: MonsterAiContext, decision: Dictionary) -> bool:
	if typeof(decision.get("ability_id")) != TYPE_STRING or typeof(decision.get("target_id")) != TYPE_STRING:
		return false
	var ability_id: String = decision.ability_id
	var target_id: String = decision.target_id
	var actor := ai.battle_context.get_participant(ai.actor_id)
	if actor == null or not actor.is_alive() or not AbilityCatalog.can_prepare(actor, ability_id):
		return false
	var ability := AbilityCatalog.get_ability(ability_id)
	return useful_target_ids(ai.battle_context, ai.actor_id, ability, _rule_for(definition, actor, ability_id)).has(target_id)


static func after_round_action(definition: MonsterDefinition, context: BattleContext, actor_id: String, decision: Dictionary, result: Dictionary, round_number: int) -> void:
	var ai := MonsterAiContext.new(context, actor_id, round_number, context.current_tick, definition)
	if ai.memory == null:
		return
	ai.memory.record_action(decision, result)
	for modifier in _modifiers(definition):
		modifier.after_execute(ai, decision.duplicate(true), result.duplicate(true))


static func _weighted_ability(candidates: Array[String], weights: Array[float], rng: RandomNumberGenerator) -> String:
	var largest: float = weights.max()
	var smallest: float = weights.min()
	if largest == smallest:
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	var total: float = 0.0
	for weight in weights:
		total += weight / largest
	var draw: float = rng.randf() * total
	for index in range(candidates.size()):
		draw -= weights[index] / largest
		if draw < 0.0:
			return candidates[index]
	return candidates.back()


static func _choose_policy_target(context: BattleContext, actor_id: String, candidates: Array[String], rule: MonsterAiAbilityRule, ability: AbilityDefinition = null) -> String:
	if candidates.is_empty():
		return ""
	if ability != null and ability.ai_pattern_id == "random_unaffected_target":
		return candidates[context.rng.randi_range(0, candidates.size() - 1)] if candidates.size() > 1 and context.rng != null else candidates[0]
	if actor_id == context.focused_attacker_id and candidates.has(context.focused_target_id):
		return context.focused_target_id
	var strategy: int = rule.target_strategy if rule != null else MonsterAiAbilityRule.TargetStrategy.RANDOM
	if ability != null:
		match ability.ai_pattern_id:
			"random_valid_target": strategy = MonsterAiAbilityRule.TargetStrategy.RANDOM
			"lowest_hp_target": strategy = MonsterAiAbilityRule.TargetStrategy.LOWEST_HP
			"highest_hp_target": strategy = MonsterAiAbilityRule.TargetStrategy.HIGHEST_HP
			"lowest_energy_target": strategy = MonsterAiAbilityRule.TargetStrategy.LOWEST_ENERGY
			"highest_energy_target": strategy = MonsterAiAbilityRule.TargetStrategy.HIGHEST_ENERGY
	if strategy == MonsterAiAbilityRule.TargetStrategy.RANDOM:
		return context.choose_from_target_ids(actor_id, candidates)
	var best: Array[String] = []
	var best_score: int = 0
	for target_id in candidates:
		var target := context.get_participant(target_id)
		var score: int = 0
		match strategy:
			MonsterAiAbilityRule.TargetStrategy.LOWEST_HP:
				score = -target.health
			MonsterAiAbilityRule.TargetStrategy.HIGHEST_HP:
				score = target.health
			MonsterAiAbilityRule.TargetStrategy.LOWEST_ENERGY:
				score = -target.current_energy() if target.energy_enabled else 0
			MonsterAiAbilityRule.TargetStrategy.HIGHEST_ENERGY:
				score = target.current_energy() if target.energy_enabled else 0
		if best.is_empty() or score > best_score:
			best_score = score
			best.clear()
		if score == best_score:
			best.append(target_id)
	return context.choose_from_target_ids(actor_id, best)


static func useful_target_ids(context: BattleContext, actor_id: String, ability: AbilityDefinition, rule: MonsterAiAbilityRule = null) -> Array[String]:
	var result: Array[String] = []
	if context == null or ability == null:
		return result
	var actor: BattleParticipant = context.get_participant(actor_id)
	for target_id in context.target_ids(actor_id, ability):
		if _has_useful_effect(actor, context.get_participant(target_id), ability, rule):
			result.append(target_id)
	return context.preferred_target_ids(ability, result)


static func _has_useful_effect(actor: BattleParticipant, target: BattleParticipant, ability: AbilityDefinition, rule: MonsterAiAbilityRule) -> bool:
	var target_status_effects: Array[AbilityEffectDefinition] = []
	var self_status_effects: Array[AbilityEffectDefinition] = []
	var support_effects: Array[AbilityEffectDefinition] = []
	var has_regular_action: bool = false
	var has_damage: bool = false
	for effect in ability.effects:
		match effect.kind:
			AbilityEffectDefinition.Kind.APPLY_STATUS, AbilityEffectDefinition.Kind.REMOVE_STATUS, AbilityEffectDefinition.Kind.BARRIER, AbilityEffectDefinition.Kind.RESONANCE_SEAL, AbilityEffectDefinition.Kind.DELAYED_DAMAGE:
				if effect.recipient == AbilityEffectDefinition.Recipient.TARGET or ability.affects_all_enemies:
					target_status_effects.append(effect)
				else:
					self_status_effects.append(effect)
			AbilityEffectDefinition.Kind.HEAL, AbilityEffectDefinition.Kind.TRANSFER_ENERGY, AbilityEffectDefinition.Kind.DRAIN_ENERGY, AbilityEffectDefinition.Kind.ENERGY_STRIKE, AbilityEffectDefinition.Kind.MEDITATE:
				support_effects.append(effect)
			AbilityEffectDefinition.Kind.DAMAGE:
				if not effect.equipment_damage_only or _equipment_target_useful(target):
					has_damage = true
					has_regular_action = true
			AbilityEffectDefinition.Kind.BLOCK, AbilityEffectDefinition.Kind.WAIT:
				has_regular_action = true
	# Целевой статус определяет пригодность цели даже у комбинированного удара.
	var status_effects: Array[AbilityEffectDefinition] = target_status_effects if not target_status_effects.is_empty() else self_status_effects
	if not status_effects.is_empty():
		for effect in status_effects:
			if _effect_useful(actor, target, ability, effect, rule):
				return true
		return has_damage and rule != null and rule.allow_redundant_effects
	if has_regular_action:
		return true
	for effect in support_effects:
		if _effect_useful(actor, target, ability, effect, rule):
			return true
	return false


static func _equipment_target_useful(target: BattleParticipant) -> bool:
	if target == null:
		return false
	return not ItemDurabilityService.equipped_armor_slot(target._hero_snapshot).is_empty()


static func _effect_useful(actor: BattleParticipant, target: BattleParticipant, ability: AbilityDefinition, effect: AbilityEffectDefinition, rule: MonsterAiAbilityRule) -> bool:
	var recipient: BattleParticipant = actor if effect.recipient == AbilityEffectDefinition.Recipient.SELF and not ability.affects_all_enemies else target
	match effect.kind:
		AbilityEffectDefinition.Kind.APPLY_STATUS:
			if effect.blocks_random_active_slot and (recipient.team_id != "heroes" or AbilityCatalog.round_hero_ability_ids(recipient).is_empty()):
				return false
			if ability.ai_pattern_id == "random_unaffected_target" and recipient.statuses.has(effect.status_id):
				return false
			return BattleStatusRules.can_apply(recipient.statuses, effect, rule != null and rule.allow_status_refresh)
		AbilityEffectDefinition.Kind.REMOVE_STATUS:
			return recipient.statuses.has(effect.status_id)
		AbilityEffectDefinition.Kind.HEAL:
			return recipient.health < recipient.max_health and effect.healing_amount(recipient) > 0
		AbilityEffectDefinition.Kind.TRANSFER_ENERGY:
			return recipient.energy_enabled and recipient.current_energy() < recipient.max_energy and ability.resource_cost("energy", actor) > 0
		AbilityEffectDefinition.Kind.ENERGY_STRIKE:
			return effect.effective_base_damage_range().maximum > 0 and recipient.energy_enabled and recipient.current_energy() > 0 and (not effect.requires_unblocked_hit or recipient.block_armor <= 0)
		AbilityEffectDefinition.Kind.DRAIN_ENERGY:
			return effect.amount > 0 and EnergyAbilityResolver.available_drain(recipient, effect) > 0
		AbilityEffectDefinition.Kind.BARRIER:
			return effect.amount > 0 and recipient.energy_barrier_hp <= 0
		AbilityEffectDefinition.Kind.DELAYED_DAMAGE:
			return not actor.energy_delayed_attacks.has(recipient.participant_id)
		AbilityEffectDefinition.Kind.MEDITATE:
			return actor.energy_enabled and effect.amount > 0 and actor.current_energy() < actor.max_energy and actor.energy_meditation_pending <= 0
		AbilityEffectDefinition.Kind.RESONANCE_SEAL:
			return recipient.energy_resonance_charges <= 0
	return false


static func decision_for_ability(ai: MonsterAiContext, ability_id: String, allowed_targets: Array[String] = []) -> Dictionary:
	var actor := ai.battle_context.get_participant(ai.actor_id)
	if not AbilityCatalog.can_prepare(actor, ability_id):
		return {}
	var ability := AbilityCatalog.get_ability(ability_id)
	var rule := _rule_for(ai.definition, actor, ability_id) if ai.definition != null else null
	var targets := _modified_targets(ai, ability, rule, _modifiers(ai.definition))
	if not allowed_targets.is_empty():
		var filtered: Array[String] = []
		for target_id in targets:
			if allowed_targets.has(target_id):
				filtered.append(target_id)
		targets = filtered
	var target_id := _choose_policy_target(ai.battle_context, ai.actor_id, targets, rule, ability)
	return {"ability_id": ability_id, "target_id": target_id} if not target_id.is_empty() else {}


static func _modified_targets(ai: MonsterAiContext, ability: AbilityDefinition, rule: MonsterAiAbilityRule, modifiers: Array[MonsterAiModifier]) -> Array[String]:
	var targets := useful_target_ids(ai.battle_context, ai.actor_id, ability, rule)
	for modifier in modifiers:
		var proposed := modifier.modify_targets(ai, ability, targets.duplicate())
		var filtered: Array[String] = []
		for target_id in proposed:
			if targets.has(target_id) and not filtered.has(target_id):
				filtered.append(target_id)
		targets = filtered
	return targets
