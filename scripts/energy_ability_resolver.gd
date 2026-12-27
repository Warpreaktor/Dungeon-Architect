class_name EnergyAbilityResolver
extends RefCounted


static func available_drain(target: BattleParticipant, effect: AbilityEffectDefinition) -> int:
	if not target.energy_enabled:
		return 0
	return maxi(target.current_energy() - maxi(effect.energy_floor, 0), 0)


static func resolve(context: BattleContext, actor: BattleParticipant, target: BattleParticipant,
		ability: AbilityDefinition, effect: AbilityEffectDefinition, _energy_before: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	match effect.kind:
		AbilityEffectDefinition.Kind.DRAIN_ENERGY:
			if _spell_missed(context, actor, target):
				events.append({"type": "miss", "actor_id": actor.participant_id,
					"target_id": target.participant_id, "ability_id": ability.ability_id})
			else:
				var amount: int = mini(effect.amount, available_drain(target, effect))
				target.change_energy(-amount)
				var drained_received: int = actor.change_energy(amount)
				events.append({"type": "energy_drained", "actor_id": actor.participant_id,
					"target_id": target.participant_id, "ability_id": ability.ability_id,
					"amount": amount, "restored": drained_received})
		AbilityEffectDefinition.Kind.TRANSFER_ENERGY:
			var given: int = ability.resource_cost("energy", actor)
			var transferred_received: int = target.change_energy(given)
			events.append({"type": "energy_restored", "actor_id": actor.participant_id,
				"target_id": target.participant_id, "ability_id": ability.ability_id,
				"amount": transferred_received, "remaining": target.current_energy()})
		AbilityEffectDefinition.Kind.BARRIER:
			target.energy_barrier_hp = effect.amount
			events.append({"type": "energy_barrier", "actor_id": actor.participant_id,
				"target_id": target.participant_id, "ability_id": ability.ability_id,
				"amount": effect.amount})
		AbilityEffectDefinition.Kind.DELAYED_DAMAGE:
			var damage_range := effect.effective_base_damage_range()
			actor.energy_delayed_attacks[target.participant_id] = {
				"turns": effect.duration_ticks, "damage_min": damage_range.minimum, "damage_max": damage_range.maximum,
				"ability_id": ability.ability_id
			}
			events.append({"type": "delayed_attack_prepared", "actor_id": actor.participant_id,
				"target_id": target.participant_id, "ability_id": ability.ability_id,
				"turns": effect.duration_ticks})
		AbilityEffectDefinition.Kind.MEDITATE:
			actor.energy_meditation_pending = effect.amount
			events.append({"type": "meditation_started", "actor_id": actor.participant_id,
				"target_id": actor.participant_id, "ability_id": ability.ability_id})
		AbilityEffectDefinition.Kind.RESONANCE_SEAL:
			if _spell_missed(context, actor, target):
				events.append({"type": "miss", "actor_id": actor.participant_id,
					"target_id": target.participant_id, "ability_id": ability.ability_id})
			else:
				target.energy_resonance_charges = effect.hit_count
				target.energy_resonance_turns = effect.duration_ticks
				target.energy_resonance_restore = effect.amount
				events.append({"type": "resonance_applied", "actor_id": actor.participant_id,
					"target_id": target.participant_id, "ability_id": ability.ability_id,
					"charges": effect.hit_count})
		AbilityEffectDefinition.Kind.HP_COST:
			var before: int = actor.health
			if actor._hero_snapshot != null:
				actor._hero_snapshot.health = maxi(actor._hero_snapshot.health - effect.amount, 0)
				actor.refresh_from_hero()
			else:
				actor.health = maxi(actor.health - effect.amount, 0)
			events.append({"type": "health_spent", "actor_id": actor.participant_id,
				"target_id": actor.participant_id, "ability_id": ability.ability_id,
				"damage": before - actor.health, "hp_after": actor.health, "hp_max": actor.max_health})
	return events


static func _spell_missed(context: BattleContext, actor: BattleParticipant, target: BattleParticipant) -> bool:
	var dodge: int = target.dodge_chance_against(actor)
	return context.rng != null and context.rng.randf() < float(dodge) / float(BattleMath.PERCENT_SCALE)


static func resolve_area(context: BattleContext, actor: BattleParticipant,
		ability: AbilityDefinition, energy_before: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var targets: Array[String] = context.target_ids(actor.participant_id, ability)
	var resonance_triggered: Dictionary = {}
	var counter_used: bool = false
	for target_id in targets:
		if not actor.is_alive():
			break
		var target: BattleParticipant = context.get_participant(target_id)
		if target == null or not target.is_alive():
			continue
		var last_hit: Dictionary = {}
		for effect in ability.effects:
			match effect.kind:
				AbilityEffectDefinition.Kind.DAMAGE:
					var raw: int = AbilityExecutor.preview_damage_range(actor, ability, effect, target, -1, energy_before).roll(context.rng)
					var stances: Dictionary = target.statuses.duplicate()
					last_hit = AbilityExecutor.apply_damage(actor, target, raw, ability.ability_id,
						context.rng, AbilityExecutor.attack_pierce(actor, effect), effect.accuracy_offset_percent, ability.damage_delivery, true, effect)
					result.append(last_hit)
					if not bool(last_hit.get("dodged", false)) and not resonance_triggered.has(target_id):
						var bonus: Dictionary = on_hit(actor, target)
						if not bonus.is_empty():
							resonance_triggered[target_id] = true
							result.append(bonus)
					if AbilityExecutor.resolve_stance_reaction(actor, target, stances, last_hit, ability.damage_delivery, context.rng, result, not counter_used):
						counter_used = true
					if not actor.is_alive():
						break
				AbilityEffectDefinition.Kind.APPLY_STATUS:
					if not target.is_alive():
						continue
					if effect.requires_health_damage and int(last_hit.get("damage", 0)) <= 0:
						continue
					if effect.requires_hit and (last_hit.is_empty() or bool(last_hit.get("dodged", false))):
						continue
					if effect.requires_unblocked_hit and (last_hit.is_empty() or bool(last_hit.get("dodged", false)) or bool(last_hit.get("was_blocking", false))):
						continue
					if effect.rolls_status_hit:
						var dodge := AbilityExecutor.status_dodge_chance(actor, target, ability, effect)
						var dodged: bool = context.rng != null and dodge > 0 and context.rng.randf() < float(dodge) / BattleMath.PERCENT_SCALE
						result.append({"type": "status_attempt", "actor_id": actor.participant_id, "target_id": target_id,
							"ability_id": ability.ability_id, "dodged": dodged, "dodge_chance": dodge})
						if dodged:
							continue
					if not BattleStatusRules.can_apply(target.statuses, effect):
						continue
					if not target.apply_status(effect, context.current_tick, actor.participant_id, context.round_number, context.rng):
						continue
					if effect.hold_combat_pose:
						target.statuses[effect.status_id]["ability_id"] = ability.ability_id
					result.append({"type": "status_applied", "actor_id": actor.participant_id,
						"target_id": target_id, "ability_id": ability.ability_id,
						"status_id": effect.status_id, "duration_ticks": effect.duration_ticks})
	if ability.effects.any(func(effect: AbilityEffectDefinition) -> bool: return effect.kind == AbilityEffectDefinition.Kind.DAMAGE):
		actor.block_armor = 0
		actor.block_attack_bonus_percent = 0
	return result


static func on_hit(actor: BattleParticipant, target: BattleParticipant) -> Dictionary:
	if not actor.energy_enabled or target.energy_resonance_charges <= 0:
		return {}
	target.energy_resonance_charges -= 1
	var gained: int = actor.change_energy(target.energy_resonance_restore)
	return {"type": "energy_restored", "actor_id": actor.participant_id,
		"target_id": actor.participant_id, "amount": gained,
		"remaining": actor.current_energy(), "charges": target.energy_resonance_charges}


static func at_turn_start(context: BattleContext, actor: BattleParticipant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if actor.energy_barrier_hp > 0:
		actor.energy_barrier_hp = 0
		result.append({"type": "energy_barrier_expired", "actor_id": actor.participant_id,
			"target_id": actor.participant_id})
	if not actor.energy_enabled:
		actor.energy_meditation_pending = 0
	if actor.energy_meditation_pending > 0:
		var restored: int = actor.change_energy(actor.energy_meditation_pending)
		actor.energy_meditation_pending = 0
		result.append({"type": "energy_restored", "actor_id": actor.participant_id,
			"target_id": actor.participant_id, "amount": restored,
			"remaining": actor.current_energy()})
	for target_id in actor.energy_delayed_attacks.keys():
		if not actor.is_alive():
			break
		var attack: Dictionary = actor.energy_delayed_attacks[target_id]
		attack["turns"] = int(attack.get("turns", 0)) - 1
		if int(attack["turns"]) > 0:
			actor.energy_delayed_attacks[target_id] = attack
			continue
		actor.energy_delayed_attacks.erase(target_id)
		var target: BattleParticipant = context.get_participant(str(target_id))
		if target == null or not target.is_alive():
			continue
		var stances: Dictionary = target.statuses.duplicate()
		var old_damage: int = int(attack.get("damage", 0))
		var damage_range := DamageRange.between(int(attack.get("damage_min", old_damage)), int(attack.get("damage_max", old_damage)))
		var hit: Dictionary = AbilityExecutor.apply_damage(actor, target, damage_range.roll(context.rng),
			str(attack.get("ability_id", "")), context.rng, 0.0, 0, AbilityDefinition.DamageDelivery.MAGIC)
		result.append(hit)
		if target.fury_rules != null:
			if int(hit.get("hp_damage", 0)) > 0:
				target.gain_fury(target.fury_rules.gain_on_health_damage)
			if bool(hit.get("fury_guard_triggered", false)):
				target.gain_fury(target.fury_rules.gain_on_guard_hit)
		AbilityExecutor.resolve_stance_reaction(actor, target, stances, hit, AbilityDefinition.DamageDelivery.MAGIC, context.rng, result)
	return result


static func at_turn_end(actor: BattleParticipant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key in actor.energy_cooldowns.keys():
		var remaining: int = int(actor.energy_cooldowns[key]) - 1
		if remaining <= 0:
			actor.energy_cooldowns.erase(key)
		else:
			actor.energy_cooldowns[key] = remaining
	if actor.energy_resonance_turns > 0:
		actor.energy_resonance_turns -= 1
		if actor.energy_resonance_turns == 0:
			actor.energy_resonance_charges = 0
			actor.energy_resonance_restore = 0
	return result
