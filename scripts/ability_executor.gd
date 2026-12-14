class_name AbilityExecutor
extends RefCounted

## Расчёт действия не зависит от сцены, а состояние и события принадлежат вызывающему бою.


static func execute(context: BattleContext, actor_id: String, target_id: String, ability_id: String) -> Dictionary:
	return execute_definition(context, actor_id, target_id, AbilityCatalog.get_ability(ability_id))


## Исполняет определение способности с проверкой владения и правил выбора цели.
static func execute_definition(context: BattleContext, actor_id: String, target_id: String, ability: AbilityDefinition) -> Dictionary:
	var actor: BattleParticipant = context.get_participant(actor_id)
	var target: BattleParticipant = context.get_participant(target_id)
	var ability_id: String = ability.ability_id if ability != null else ""
	if actor == null or not actor.is_alive():
		return _failure("Участник недоступен")
	if context.action_blocked(actor_id):
		return _failure("Участник связан захватом")
	if ability == null:
		return _failure("Неизвестный приём")
	if actor.team_id == "heroes" and (ability_id == AbilityCatalog.UNARMED_ABILITY_ID or MonsterWeaponStrike.is_weapon_strike(ability_id)):
		return _failure("Приём недоступен герою")
	var known := AbilityCatalog.knows_ability(actor, ability_id)
	if not actor.monster_loadout_selected or (ability_id != actor.monster_weapon_replaced_ability_id and not MonsterWeaponStrike.is_weapon_strike(ability_id)):
		known = known or ability_id in actor.personal_ability_ids or ability_id in actor.learned_ability_ids
	if not known:
		return _failure("Приём не изучен")
	if AbilityCatalog.is_personal_ability_locked(actor, ability_id):
		return _failure("Приём заблокирован")
	var ability_problem: String = ability.validation_error()
	if ability_problem.is_empty():
		ability_problem = ability.unavailable_reason(actor)
	if not ability_problem.is_empty():
		return _failure(ability_problem)
	var targeting_error: String = context.target_error(actor_id, target_id, ability)
	if not targeting_error.is_empty():
		return _failure(targeting_error)
	# Валидация всей операции до первого изменения HP, статуса или запаса.
	for effect in ability.effects:
		if effect == null or effect.validation_error() != "":
			return _failure("Некорректный эффект")
		if effect.recipient == AbilityEffectDefinition.Recipient.TARGET and target == null:
			return _failure("Нет цели эффекта")
	# Атомарное списание: одна стоимость на всё действие, а не на каждый эффект.
	var event_list: Array[Dictionary] = []
	var selected_target_id := target_id
	target_id = context.resolve_action_target_id(actor_id, target_id, ability)
	target = context.get_participant(target_id)
	if selected_target_id != target_id:
		event_list.append({"type": "target_randomized", "actor_id": actor_id, "ability_id": ability_id,
			"selected_target_id": selected_target_id, "target_id": target_id})
	var energy_before_cast: int = actor.current_energy()
	for resource_id in ability.resource_costs:
		var cost: int = ability.resource_cost(str(resource_id), actor)
		if cost == 0:
			continue
		var remaining: int
		if resource_id == "energy":
			actor.change_energy(-cost)
			remaining = actor.current_energy()
		else:
			remaining = int(actor.resource_amounts.get(resource_id, 0)) - cost
			actor.resource_amounts[resource_id] = remaining
		event_list.append({"type": "resource_spent", "actor_id": actor_id,
			"ability_id": ability_id, "resource_id": resource_id, "amount": cost, "remaining": remaining})
	if ability.cooldown_turns > 0:
		actor.energy_cooldowns[ability_id] = ability.cooldown_turns + 1
	if ability.affects_all_enemies:
		event_list.append_array(EnergyAbilityResolver.resolve_area(context, actor, ability, energy_before_cast))
		_finish_action(context, actor, ability, event_list)
		return {"success": true, "reason": "", "target_id": target_id, "events": event_list}
	var last_hit: Dictionary = {}
	var damaged_targets: Dictionary = {}
	var resonance_triggered: bool = false
	var stance_counter_used: bool = false
	for effect in ability.effects:
		if not actor.is_alive():
			break
		var recipient: BattleParticipant = actor if effect.recipient == AbilityEffectDefinition.Recipient.SELF else target
		if recipient == null:
			return _failure("Нет цели эффекта")
		match effect.kind:
			AbilityEffectDefinition.Kind.DAMAGE:
				var hit_count: int = effect.fury_hit_count if actor.is_fury_unleashed() and effect.fury_hit_count > 0 else effect.hit_count
				var attack_targets: Array[String] = _attack_targets(context, actor, recipient, ability, effect, hit_count)
				var resolved_targets: Dictionary = {}
				var raw_by_target: Dictionary = {}
				var intercepted_raw_by_target: Dictionary = {}
				var damage_target_ids: Array[String] = context.target_ids(actor_id, ability) if effect.repeat_targets else attack_targets
				for id in damage_target_ids:
					if not raw_by_target.has(id):
						var power_percent := effect.secondary_damage_percent if id != target_id else BattleMath.PERCENT_SCALE
						raw_by_target[id] = preview_damage(actor, ability, effect, context.get_participant(id), -1, energy_before_cast, false, power_percent)
						var interceptor := context.get_participant(str(context.redirects.get(id, "")))
						if interceptor != null and interceptor.is_alive():
							intercepted_raw_by_target[id] = preview_damage(actor, ability, effect, interceptor, -1, energy_before_cast, true, power_percent)
				# Атака опускает собственный поднятый блок, но не меняет
				# уклонение: оно тратится только при входящей атаке.
				if actor.block_armor > 0:
					event_list.append({"type": "block_consumed", "actor_id": actor_id,
						"target_id": actor_id, "ability_id": ability_id, "armor": 0})
				actor.block_armor = 0
				actor.block_attack_bonus_percent = 0
				actor.fury_guard_armed = false
				for hit_index in range(attack_targets.size()):
					if not actor.is_alive():
						break
					var original_target: BattleParticipant = context.get_participant(attack_targets[hit_index])
					if original_target == null or not original_target.is_alive():
						if not effect.repeat_targets:
							continue
						var living: Array[String] = context.target_ids(actor_id, ability)
						if living.is_empty():
							break
						original_target = context.get_participant(living[context.rng.randi_range(0, living.size() - 1)] if context.rng != null else living[0])
					if effect.include_source_neighbors and resolved_targets.has(original_target.participant_id):
						continue
					recipient = original_target
					var raw_damage: int = int(raw_by_target.get(original_target.participant_id, 0))
					var protector_id: String = str(context.redirects.get(recipient.participant_id, ""))
					var protector: BattleParticipant = context.get_participant(protector_id) if not protector_id.is_empty() else null
					if effect.include_source_neighbors and protector != null and (protector == actor or resolved_targets.has(protector.participant_id)):
						protector = null
					if protector != null and protector.is_alive():
						context.redirects.erase(original_target.participant_id)
						recipient = protector
						raw_damage = int(intercepted_raw_by_target.get(original_target.participant_id, raw_damage))
						event_list.append({"type": "attack_intercepted", "actor_id": protector.participant_id,
							"target_id": original_target.participant_id, "ability_id": ability_id})
					if effect.bonus_after_armor_damage_percent > 0 and bool(last_hit.get("armor_damaged", false)) and str(last_hit.get("target_id", "")) == recipient.participant_id:
						raw_damage = floori(float(raw_damage) * (1.0 + float(effect.bonus_after_armor_damage_percent) / BattleMath.PERCENT_SCALE))
					var accuracy_offset: int = effect.accuracy_offset_percent
					if actor_id == context.focused_attacker_id and original_target.participant_id == context.focused_target_id:
						accuracy_offset += context.focused_accuracy_bonus
					var saved_block: int = recipient.block_armor if protector != null and recipient == protector else 0
					if protector != null and recipient == protector:
						recipient.block_armor = 0
					var incoming_stances: Dictionary = recipient.statuses.duplicate()
					last_hit = apply_damage(actor, recipient, raw_damage, ability_id, context.rng,
						attack_pierce(actor, effect), accuracy_offset, ability.damage_delivery, true, effect)
					if protector != null and recipient == protector:
						recipient.block_armor = saved_block
					if effect.include_source_neighbors:
						resolved_targets[recipient.participant_id] = true
						last_hit["sweep_source_side"] = recipient.team_id == actor.team_id
					last_hit["hit_index"] = hit_index
					last_hit["hit_count"] = attack_targets.size()
					event_list.append(last_hit)
					if int(last_hit.get("hp_damage", 0)) > 0:
						damaged_targets[recipient.participant_id] = true
					if not resonance_triggered and not bool(last_hit.get("dodged", false)):
						var resonance: Dictionary = EnergyAbilityResolver.on_hit(actor, recipient)
						if not resonance.is_empty():
							resonance_triggered = true
							event_list.append(resonance)
					if not effect.target_status_id.is_empty() and effect.consume_target_status_on_hit and not bool(last_hit.get("dodged", false)):
						if recipient.remove_status(effect.target_status_id):
							event_list.append({"type": "status_removed", "actor_id": actor_id,
								"target_id": recipient.participant_id, "status_id": effect.target_status_id, "removed": true})
					if resolve_stance_reaction(actor, recipient, incoming_stances, last_hit, ability.damage_delivery, context.rng, event_list, not stance_counter_used and not context.action_blocked(recipient.participant_id)):
						stance_counter_used = true
					if protector != null and recipient == protector and protector.is_alive() and actor.is_alive() and context.counter_multiplier > 0.0 and not context.action_blocked(protector.participant_id):
						var counter_damage: int = floori(protector.melee_attack_value() * context.counter_multiplier)
						var counter_hit := apply_damage(protector, actor, counter_damage, context.counter_ability_id, context.rng)
						event_list.append(counter_hit)
						_append_weapon_wear(protector, context.counter_ability_id, AbilityDefinition.DamageDelivery.MELEE, [counter_hit], context.rng, event_list)
					if not recipient.is_alive() and effect.distinct_targets == 0 and effect.adjacent_targets_each_side == 0:
						break
			AbilityEffectDefinition.Kind.ENERGY_STRIKE:
				event_list.append(_energy_strike(context, actor, recipient, ability, effect))
			AbilityEffectDefinition.Kind.BLOCK:
				var cleared: Array[String] = []
				for status_id in recipient.statuses:
					if int((recipient.statuses[status_id] as Dictionary).get("next_block_penalty", 0)) > 0:
						cleared.append(str(status_id))
				recipient.prepare_block(effect.amount, effect.block_attack_bonus_percent, effect.block_duration_turns)
				recipient.fury_guard_armed = ability.arms_fury_guard and recipient.fury_rules != null
				for status_id in cleared:
					event_list.append({"type": "status_removed", "actor_id": actor_id,
							"target_id": recipient.participant_id, "status_id": status_id, "removed": true})
				event_list.append({"type": "block", "actor_id": actor_id, "target_id": recipient.participant_id,
					"ability_id": ability_id, "armor": recipient.block_armor,
					"damage_bonus_percent": recipient.block_attack_bonus_percent,
					"hp_after": recipient.health, "hp_max": recipient.max_health})
			AbilityEffectDefinition.Kind.HEAL:
				var healing: int = effect.healing_amount(recipient)
				var healed: int = recipient.restore_health(healing) if healing > 0 else 0
				event_list.append({"type": "heal", "actor_id": actor_id, "target_id": recipient.participant_id,
					"ability_id": ability_id, "healed": healed,
					"hp_after": recipient.health, "hp_max": recipient.max_health})
			AbilityEffectDefinition.Kind.APPLY_STATUS:
				if effect.requires_hit and effect.recipient == AbilityEffectDefinition.Recipient.TARGET and not last_hit.is_empty():
					recipient = context.get_participant(str(last_hit.get("target_id", "")))
				if recipient == null or not recipient.is_alive():
					continue
				if effect.requires_any_health_damage and not damaged_targets.has(recipient.participant_id):
					continue
				if effect.requires_health_damage and int(last_hit.get("damage", 0)) <= 0:
					continue
				if effect.requires_hit and (last_hit.is_empty() or bool(last_hit.get("dodged", false))):
					continue
				if effect.requires_unblocked_hit and (last_hit.is_empty() or bool(last_hit.get("dodged", false)) or bool(last_hit.get("was_blocking", false))):
					continue
				if effect.rolls_status_hit:
					var dodge: int = status_dodge_chance(actor, recipient, ability, effect)
					var dodged: bool = context.rng != null and dodge > 0 and context.rng.randf() < float(dodge) / BattleMath.PERCENT_SCALE
					event_list.append({"type": "status_attempt", "actor_id": actor_id, "target_id": recipient.participant_id,
						"ability_id": ability_id, "dodged": dodged, "dodge_chance": dodge})
					if dodged:
						continue
				if effect.immobilizes:
					var dodge: int = attack_dodge_chance(actor, recipient, effect.accuracy_offset_percent, ability.damage_delivery)
					var dodged: bool = context.rng != null and dodge > 0 and context.rng.randf() < float(dodge) / BattleMath.PERCENT_SCALE
					event_list.append({"type": "grip", "actor_id": actor_id, "target_id": recipient.participant_id,
						"ability_id": ability_id, "status_id": effect.status_id, "dodged": dodged, "dodge_chance": dodge})
					if dodged:
						continue
				if effect.interrupt_preparation:
					recipient.block_armor = 0
					recipient.block_attack_bonus_percent = 0
					recipient.fury_guard_armed = false
					event_list.append({"type": "block_consumed", "actor_id": actor_id,
						"target_id": recipient.participant_id, "ability_id": ability_id, "armor": 0})
				var before_health: int = recipient.health
				var before_max_health: int = recipient.max_health
				if not BattleStatusRules.can_apply(recipient.statuses, effect):
					continue
				if not recipient.apply_status(effect, context.current_tick, actor_id, context.round_number, context.rng):
					continue
				if effect.blocks_random_active_slot and not event_list.is_empty() and event_list.back().get("type") == "status_attempt":
					event_list.back()["status_applied"] = true
				if effect.immobilizes or effect.hold_combat_pose:
					recipient.statuses[effect.status_id]["ability_id"] = ability_id
				event_list.append({"type": "status_applied", "actor_id": actor_id,
					"target_id": recipient.participant_id, "ability_id": ability_id, "status_id": effect.status_id,
					"duration_ticks": effect.duration_ticks, "hp_after": recipient.health, "hp_max": recipient.max_health,
					"dodge_after": recipient.dodge_percent(),
					"effective_dodge_after": recipient.dodge_chance_against(
						context.opponent_for(recipient.participant_id)),
					"accuracy_after": recipient.accuracy_percent()})
				if recipient.max_health != before_max_health:
					event_list.append({"type": "hp_limit_changed", "actor_id": actor_id,
						"target_id": recipient.participant_id, "status_id": effect.status_id,
						"hp_after": recipient.health, "hp_max": recipient.max_health,
						"hp_difference": recipient.health - before_health})
			AbilityEffectDefinition.Kind.REMOVE_STATUS:
				var before_health: int = recipient.health
				var before_max_health: int = recipient.max_health
				var removed: bool = recipient.remove_status(effect.status_id)
				event_list.append({"type": "status_removed", "actor_id": actor_id,
					"target_id": recipient.participant_id, "ability_id": ability_id, "status_id": effect.status_id,
					"removed": removed})
				if recipient.max_health != before_max_health:
					event_list.append({"type": "hp_limit_changed", "actor_id": actor_id,
						"target_id": recipient.participant_id, "hp_after": recipient.health,
						"hp_max": recipient.max_health, "hp_difference": recipient.health - before_health})
			AbilityEffectDefinition.Kind.WAIT:
				event_list.append({"type": "wait", "actor_id": actor_id, "target_id": recipient.participant_id,
					"ability_id": ability_id})
			_:
				event_list.append_array(EnergyAbilityResolver.resolve(context, actor, recipient, ability, effect, energy_before_cast))
	_finish_action(context, actor, ability, event_list)
	return {"success": true, "reason": "", "target_id": target_id, "events": event_list}


static func _energy_strike(context: BattleContext, actor: BattleParticipant, target: BattleParticipant,
		ability: AbilityDefinition, effect: AbilityEffectDefinition) -> Dictionary:
	actor.block_armor = 0
	actor.block_attack_bonus_percent = 0
	actor.fury_guard_armed = false
	var offset: int = effect.accuracy_offset_percent
	if actor.participant_id == context.focused_attacker_id and target.participant_id == context.focused_target_id:
		offset += context.focused_accuracy_bonus
	var dodge := attack_dodge_chance(actor, target, offset, ability.damage_delivery)
	var dodged: bool = context.rng != null and dodge > 0 and context.rng.randf() < float(dodge) / BattleMath.PERCENT_SCALE
	var blocked: bool = not dodged and effect.requires_unblocked_hit and target.block_armor > 0
	target.advance_status_clock(AbilityEffectDefinition.Clock.INCOMING_ATTACK)
	if ability.damage_delivery == AbilityDefinition.DamageDelivery.MELEE:
		target.advance_status_clock(AbilityEffectDefinition.Clock.MELEE_INCOMING_ATTACK)
	var loss: int = 0 if dodged or blocked else -target.change_energy(-effect.amount)
	return {"type": "attack", "actor_id": actor.participant_id, "target_id": target.participant_id,
		"ability_id": ability.ability_id, "energy_loss": loss, "energy_after": target.current_energy(),
		"energy_strike_blocked": blocked, "dodged": dodged, "dodge_chance": dodge,
		"damage": 0, "hp_damage": 0, "hp_after": target.health, "hp_max": target.max_health,
		"active_block_after": target.block_armor, "dodge_after": target.dodge_percent(),
		"effective_dodge_after": target.dodge_chance_against(actor), "accuracy_after": target.accuracy_percent()}


## Общий расчёт мощности до защиты для исполнения и подсказок.
static func preview_damage(actor: BattleParticipant, ability: AbilityDefinition, effect: AbilityEffectDefinition, target: BattleParticipant = null, slot_index: int = -1, energy_before: int = -999999, ignore_target_block: bool = false, target_power_percent: int = BattleMath.PERCENT_SCALE) -> int:
	if actor == null or ability == null or effect == null or effect.kind != AbilityEffectDefinition.Kind.DAMAGE:
		return 0
	var source_power: int = 0
	var stat_power: float = 0.0
	if ability.damage_delivery == AbilityDefinition.DamageDelivery.MAGIC:
		if ability.damage_source == AbilityDefinition.DamageSource.MAGIC and ability.uses_personal_magic_bonus:
			source_power = actor.personal_armament_damage(true)
	else:
		var ranged: bool = ability.damage_delivery == AbilityDefinition.DamageDelivery.RANGED
		var weapon_kind: int = ItemDefinition.WeaponKind.RANGED if ranged else ItemDefinition.WeaponKind.MELEE
		stat_power = actor.ranged_attack_value(false) if ranged else actor.melee_attack_value(false)
		if ability.uses_weapon_damage(actor):
			source_power = actor.personal_armament_damage(false, ranged) if ability.is_personal_armament_action(actor) else actor.weapon_damage(weapon_kind)
	var base: float = stat_power + float(source_power) + float(effect.effective_base_damage())
	if actor.energy_enabled and effect.energy_damage_factor > 0.0:
		var current: int = actor.current_energy() if energy_before == -999999 else energy_before
		base += minf(float(maxi(current, 0)) * effect.energy_damage_factor, float(effect.energy_damage_cap))
	var multiplier: float = effect.effective_damage_multiplier()
	if effect.first_slot_multiplier > 0.0:
		# В редакторе раскладки пользуемся позицией предпросмотра.
		# В ходе исполнения курсор уже сдвинут на следующий слот.
		var first_in_draft: bool = slot_index == 0
		var first_in_execution: bool = slot_index < 0 and actor.action_cursor == 1 \
			and not actor.action_chain.is_empty() and actor.action_chain[0] == ability.ability_id
		if first_in_draft or first_in_execution:
			multiplier = effect.first_slot_multiplier
	if target != null:
		var target_blocking: bool = not ignore_target_block and target.block_armor > 0
		if effect.vs_protected_multiplier > 0.0 and (target.effective_defense() > 0 or (target_blocking and target.has_serviceable_shield())):
			multiplier = effect.vs_protected_multiplier
		if effect.vs_undead_multiplier > 0.0 and target.creature_type == MonsterDefinition.CreatureType.UNDEAD:
			multiplier = effect.vs_undead_multiplier
		if effect.vs_target_status_multiplier > 0.0 and ((not effect.target_status_id.is_empty() and target.statuses.has(effect.target_status_id)) or (not effect.actor_status_id.is_empty() and actor.statuses.has(effect.actor_status_id))):
			multiplier = effect.vs_target_status_multiplier
		if effect.target_health_below_percent > 0 and effect.vs_low_health_multiplier > 0.0 and target.health * BattleMath.PERCENT_SCALE < target.max_health * effect.target_health_below_percent:
			multiplier = effect.vs_low_health_multiplier
		if target_blocking and effect.vs_block_multiplier > 0.0:
			multiplier = effect.vs_block_multiplier
	if actor.is_fury_unleashed() and effect.fury_hit_multiplier > 0.0:
		multiplier = effect.fury_hit_multiplier
	var scale: float = multiplier + float(actor.block_attack_bonus_percent) / float(BattleMath.PERCENT_SCALE)
	var target_factor: float = 1.0
	if target != null and effect.bonus_vs_damaged_armor_percent > 0 and target.has_damaged_armor():
		target_factor += float(effect.bonus_vs_damaged_armor_percent) / float(BattleMath.PERCENT_SCALE)
	var attack_modifier: int = actor.status_modifier(AbilityEffectDefinition.Stat.ATTACK_POWER)
	var fury_factor: float = 1.0
	if actor.is_fury_unleashed() and ability.damage_delivery != AbilityDefinition.DamageDelivery.MAGIC:
		fury_factor += actor.fury_rules.physical_bonus
	var passive_factor: float = AbilityCatalog.passive_damage_multiplier(actor) * maxf(actor.outgoing_damage_multiplier, 0.0)
	var total: float = _damage_power(base, scale, target_factor, attack_modifier, fury_factor, passive_factor)
	return maxi(floori(total * float(target_power_percent) / BattleMath.PERCENT_SCALE), 0)


static func _damage_power(base: float, scale: float, target_factor: float, attack_modifier: int, fury_factor: float, passive_factor: float) -> float:
	return (maxf(base * scale, 0.0) * target_factor + attack_modifier) * fury_factor * passive_factor


static func attack_pierce(actor: BattleParticipant, effect: AbilityEffectDefinition) -> float:
	return clampf(effect.armor_pierce_fraction + float(actor.status_modifier(AbilityEffectDefinition.Stat.ARMOR_PIERCE_PERCENT)) / float(BattleMath.PERCENT_SCALE), 0.0, 1.0)


static func status_dodge_chance(actor: BattleParticipant, target: BattleParticipant, ability: AbilityDefinition, effect: AbilityEffectDefinition) -> int:
	var accuracy := roundi(float(actor.accuracy_percent() + BattleMath.PERCENT_SCALE) * effect.accuracy_multiplier) + effect.accuracy_offset_percent
	var melee_dodge: int = target.status_modifier(AbilityEffectDefinition.Stat.MELEE_DODGE_PERCENT) if ability.damage_delivery == AbilityDefinition.DamageDelivery.MELEE else 0
	return clampi(BattleMath.PERCENT_SCALE + target.dodge_percent() + melee_dodge - accuracy, 0, BattleMath.PERCENT_SCALE)


static func attack_dodge_chance(actor: BattleParticipant, target: BattleParticipant, accuracy_offset_percent: int, delivery: int) -> int:
	var melee_dodge: int = target.status_modifier(AbilityEffectDefinition.Stat.MELEE_DODGE_PERCENT) if delivery == AbilityDefinition.DamageDelivery.MELEE else 0
	return clampi(target.dodge_chance_against(actor) + melee_dodge - accuracy_offset_percent, 0, BattleMath.PERCENT_SCALE)


static func apply_damage(actor: BattleParticipant, target: BattleParticipant, amount: int, ability_id: String = "", rng: RandomNumberGenerator = null, armor_pierce_fraction: float = 0.0, accuracy_offset_percent: int = 0, delivery: int = AbilityDefinition.DamageDelivery.MELEE, allow_dodge: bool = true, effect: AbilityEffectDefinition = null) -> Dictionary:
	var raw: int = maxi(amount, 0)
	# Снимок делаем непосредственно в момент удара. В конце фазы HP и
	# прочность уже могут быть другими после следующих действий.
	var shield_before: String = target.equipped_shield_id
	var shield_durability_before: int = target.shield_durability(shield_before)
	var was_blocking: bool = target.block_armor > 0
	var dodge_percent: int = attack_dodge_chance(actor, target, accuracy_offset_percent, delivery)
	var dodged: bool = allow_dodge and rng != null and dodge_percent > 0 and rng.randf() < float(dodge_percent) / float(BattleMath.PERCENT_SCALE)
	var reduction: int = 0
	for status in target.statuses.values():
		var clock: int = int(status.get("clock", -1))
		if clock == AbilityEffectDefinition.Clock.INCOMING_ATTACK or (clock == AbilityEffectDefinition.Clock.MELEE_INCOMING_ATTACK and delivery == AbilityDefinition.DamageDelivery.MELEE):
			reduction += int(status.get("incoming_damage_reduction_percent", 0))
	var incoming_multiplier: float = BattleStatusRules.incoming_damage_multiplier(target.statuses, delivery)
	var typed_raw: int = floori(float(raw) * incoming_multiplier)
	var reduced_raw: int = floori(float(raw) * incoming_multiplier * (1.0 - float(clampi(reduction, 0, 100)) / BattleMath.PERCENT_SCALE))
	# Even an avoided attack spends 'next incoming attack' dodge bonuses.
	target.advance_status_clock(AbilityEffectDefinition.Clock.INCOMING_ATTACK)
	if delivery == AbilityDefinition.DamageDelivery.MELEE:
		target.advance_status_clock(AbilityEffectDefinition.Clock.MELEE_INCOMING_ATTACK)
	var hp_before: int = target.health
	var equipment_only: bool = effect != null and effect.equipment_damage_only
	var wear_multiplier: float = effect.equipment_wear_multiplier if effect != null else 1.0
	var taken: int = 0 if dodged else target.receive_damage(reduced_raw, armor_pierce_fraction, equipment_only, wear_multiplier)
	var guard_triggered: bool = not dodged and target.fury_guard_armed
	if guard_triggered:
		target.fury_guard_armed = false
	var shield_durability_after: int = 0 if not dodged and not target.last_shield_broken.is_empty() else target.shield_durability(shield_before)
	var physical_contact: bool = not dodged and delivery != AbilityDefinition.DamageDelivery.MAGIC and target.last_physical_contact
	var result := {"type": "attack", "actor_id": actor.participant_id, "target_id": target.participant_id,
		"ability_id": ability_id, "raw_damage": raw, "damage": taken,
		"damage_delivery": delivery, "incoming_damage_multiplier": incoming_multiplier,
		"hp_damage": 0 if equipment_only else maxi(hp_before - target.health, 0), "fury_guard_triggered": guard_triggered,
		"dodged": dodged, "dodge_chance": dodge_percent,
		"attacker_accuracy": actor.accuracy_percent(), "target_dodge": target.dodge_percent(),
		"dodge_after": target.dodge_percent(),
		"effective_dodge_after": target.dodge_chance_against(actor),
		"accuracy_after": target.accuracy_percent(),
		"physical_contact": physical_contact,
		"armor_contact": physical_contact and target.last_armor_contact,
		"armor_absorbed": 0 if dodged else target.last_armor_absorbed,
		"was_blocking": was_blocking, "armor_damaged": not dodged and target.last_shield_blocked > 0,
		"blocked": 0 if dodged else (target.last_block_absorbed + target.last_armor_absorbed if equipment_only else maxi(typed_raw - taken, 0)), "hp_after": target.health,
		"hp_max": target.max_health, "armor_after": target.effective_defense(),
		"active_block_after": target.block_armor,
		"shield_durability_after": shield_durability_after,
		"shield_blocked": 0 if dodged else target.last_shield_blocked,
		"block_absorbed": 0 if dodged else target.last_block_absorbed,
		"shield_broken": "" if dodged else target.last_shield_broken}
	var source_ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
	var personal := actor.personal_armament_state()
	if personal != null and source_ability != null:
		var armament: PersonalArmamentDefinition = personal.definition
		if armament != null and (source_ability.is_personal_armament_action(actor) or (delivery == AbilityDefinition.DamageDelivery.MAGIC and source_ability.uses_personal_magic_bonus)):
			result["personal_armament_id"] = armament.armament_id
	if int(result.shield_blocked) > 0 and target._hero_snapshot != null:
		var shield_instance := CharacterStats._slot_instance(target._hero_snapshot, "off_hand", shield_before)
		if shield_instance != null:
			result["shield_durability_max"] = ItemDurabilityService.maximum(ItemCatalog.get_item(shield_before), shield_instance)
	var zone: HitZoneDefinition
	var profile := effect.hit_zones_override if effect != null and effect.hit_zones_override != null else BattleMath.RULES.hit_zones
	if bool(result.physical_contact) and profile != null:
		zone = profile.choose_zone(rng)
		if zone != null:
			result["hit_zone_id"] = zone.zone_id
	if zone != null and bool(result.armor_contact):
		var wear := target._equipment.wear_armor(zone, effect.armor_wear_damage_override if effect != null else -1, wear_multiplier)
		if not wear.is_empty():
			result["armor_wear"] = wear
			if int(wear.amount) > 0 and int(wear.durability_after) == 0:
				target.refresh_from_hero()
				result["hp_after"] = target.health
				result["hp_max"] = target.max_health
				result["armor_after"] = target.effective_defense()
				result["dodge_after"] = target.dodge_percent()
				result["effective_dodge_after"] = target.dodge_chance_against(actor)
				result["accuracy_after"] = target.accuracy_percent()
	if equipment_only:
		result["equipment_damage_only"] = true
		result["shield_wear"] = maxi(0, shield_durability_before - shield_durability_after) if not dodged and shield_durability_before >= 0 else 0
		result["armor_damaged"] = int(result.shield_blocked) > 0 or int(result.get("armor_wear", {}).get("amount", 0)) > 0
	return result


static func resolve_stance_reaction(actor: BattleParticipant, recipient: BattleParticipant,
		before: Dictionary, hit: Dictionary, delivery: int, rng: RandomNumberGenerator,
		events: Array[Dictionary], allow_counter: bool = true) -> bool:
	var candidates: Dictionary = recipient.statuses.duplicate()
	for status_id in before:
		var status: Dictionary = before[status_id]
		var clock: int = int(status.get("clock", -1))
		var consumed: bool = clock == AbilityEffectDefinition.Clock.MELEE_INCOMING_ATTACK and delivery == AbilityDefinition.DamageDelivery.MELEE
		if clock == AbilityEffectDefinition.Clock.INCOMING_ATTACK:
			consumed = float(status.get("counter_damage_multiplier", 0.0)) > 0.0 or int(status.get("incoming_damage_reduction_percent", 0)) > 0
		if not consumed:
			continue
		candidates[status_id] = status
		if not recipient.statuses.has(status_id):
			events.append({"type": "status_removed", "actor_id": recipient.participant_id,
				"target_id": recipient.participant_id, "status_id": status_id, "removed": true})
	if not allow_counter or not recipient.is_alive() or not actor.is_alive() or recipient == actor:
		return false
	var selected: Dictionary = {}
	var multiplier: float = 0.0
	for status in candidates.values():
		if (int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.MELEE_INCOMING_ATTACK or bool(status.get("counter_melee_only", false))) and delivery != AbilityDefinition.DamageDelivery.MELEE:
			continue
		if bool(status.get("counter_requires_hit", false)) and bool(hit.get("dodged", false)):
			continue
		var candidate: float = float(status.get("counter_damage_multiplier", 0.0))
		if candidate > multiplier:
			selected = status
			multiplier = candidate
	if selected.is_empty():
		return false
	var raw: int = floori(recipient.melee_attack_value() * multiplier * AbilityCatalog.passive_damage_multiplier(recipient))
	var counter: Dictionary = apply_damage(recipient, actor, raw, str(selected.get("counter_ability_id", "")), rng)
	counter["type"] = "counter"
	events.append(counter)
	_append_weapon_wear(recipient, str(counter.get("ability_id", "")), AbilityDefinition.DamageDelivery.MELEE, [counter], rng, events)
	return true


static func _attack_targets(context: BattleContext, actor: BattleParticipant, target: BattleParticipant,
		ability: AbilityDefinition, effect: AbilityEffectDefinition, hit_count: int) -> Array[String]:
	var result: Array[String] = []
	if effect.include_source_neighbors:
		return context.sweep_target_ids(actor.participant_id, target.participant_id, ability, effect.adjacent_targets_each_side)
	if effect.adjacent_targets_each_side > 0:
		return context.adjacent_target_ids(actor.participant_id, target.participant_id, ability, effect.adjacent_targets_each_side)
	if effect.distinct_targets <= 0:
		for _index in range(hit_count):
			result.append(target.participant_id)
		return result
	var remaining: Array[String] = context.target_ids(actor.participant_id, ability)
	remaining.erase(target.participant_id)
	result.append(target.participant_id)
	var unique_count: int = mini(effect.distinct_targets, hit_count) if effect.repeat_targets else effect.distinct_targets
	while result.size() < unique_count and not remaining.is_empty():
		var index: int = context.rng.randi_range(0, remaining.size() - 1) if context.rng != null and remaining.size() > 1 else 0
		result.append(remaining.pop_at(index))
	if effect.repeat_targets:
		var candidates: Array[String] = result.duplicate()
		while result.size() < hit_count:
			var index: int = context.rng.randi_range(0, candidates.size() - 1) if context.rng != null and candidates.size() > 1 else 0
			result.append(candidates[index])
	return result


static func _finish_action(context: BattleContext, actor: BattleParticipant, ability: AbilityDefinition,
		events: Array[Dictionary]) -> void:
	if ability.uses_weapon_damage(actor):
		_append_weapon_wear(actor, ability.ability_id, ability.damage_delivery, events, context.rng, events)
	var health_damage: Dictionary = {}
	var guard_hits: Dictionary = {}
	var outgoing_hits: int = 0
	var all_missed: bool = true
	var all_blocked: bool = true
	var dealt: int = 0
	var killed: bool = false
	for event in events:
		if str(event.get("type", "")) not in ["attack", "counter"]:
			continue
		var target_id: String = str(event.get("target_id", ""))
		var hp_damage: int = int(event.get("hp_damage", 0))
		if hp_damage > 0:
			health_damage[target_id] = true
		if bool(event.get("fury_guard_triggered", false)):
			guard_hits[target_id] = true
		if str(event.get("actor_id", "")) != actor.participant_id or str(event.get("ability_id", "")) != ability.ability_id:
			continue
		outgoing_hits += 1
		dealt += hp_damage
		killed = killed or (hp_damage > 0 and int(event.get("hp_after", -1)) == 0)
		var missed: bool = bool(event.get("dodged", false))
		all_missed = all_missed and missed
		if not missed:
			all_blocked = all_blocked and hp_damage == 0 and (int(event.get("block_absorbed", 0)) > 0 or bool(event.get("energy_strike_blocked", false)))
	if outgoing_hits > 0:
		for status_id in actor.advance_status_clock(AbilityEffectDefinition.Clock.OUTGOING_ATTACK):
			events.append({"type": "status_removed", "actor_id": actor.participant_id,
				"target_id": actor.participant_id, "status_id": status_id, "removed": true})
	for id in health_damage:
		var target: BattleParticipant = context.get_participant(str(id))
		if target != null and target.fury_rules != null:
			target.gain_fury(target.fury_rules.gain_on_health_damage)
	for id in guard_hits:
		var target: BattleParticipant = context.get_participant(str(id))
		if target != null and target.fury_rules != null:
			target.gain_fury(target.fury_rules.gain_on_guard_hit)
	if actor.fury_rules != null:
		if outgoing_hits > 0:
			if all_missed:
				actor.gain_fury(actor.fury_rules.gain_on_missed_action)
			elif all_blocked:
				actor.gain_fury(actor.fury_rules.gain_on_blocked_action)
		if ability.reset_fury_after_cast:
			actor.spend_fury(actor.fury())
		else:
			actor.spend_fury(ability.fury_spend_after_cast)
	if killed and ability.heal_on_kill_percent > 0 and actor.is_alive():
		var healed: int = actor.restore_health(ceili(float(actor.max_health) * float(ability.heal_on_kill_percent) / BattleMath.PERCENT_SCALE))
		events.append({"type": "heal", "actor_id": actor.participant_id, "target_id": actor.participant_id,
			"ability_id": ability.ability_id, "healed": healed, "hp_after": actor.health, "hp_max": actor.max_health})
	if ability.damage_heal_ratio > 0.0 and dealt > 0 and actor.is_alive():
		var amount: int = mini(floori(float(dealt) * ability.damage_heal_ratio), ability.damage_heal_cap)
		var healed: int = actor.restore_health(amount)
		events.append({"type": "heal", "actor_id": actor.participant_id, "target_id": actor.participant_id,
			"ability_id": ability.ability_id, "healed": healed, "hp_after": actor.health, "hp_max": actor.max_health})


static func _append_weapon_wear(actor: BattleParticipant, ability_id: String, delivery: int,
		hits: Array, rng: RandomNumberGenerator, events: Array[Dictionary]) -> void:
	if delivery == AbilityDefinition.DamageDelivery.MAGIC:
		return
	var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
	if ability != null and ability.is_personal_armament_action(actor):
		return
	var contact := false
	var armored := false
	for hit in hits:
		if str(hit.get("type", "")) not in ["attack", "counter"] or str(hit.get("actor_id", "")) != actor.participant_id or str(hit.get("ability_id", "")) != ability_id:
			continue
		if not bool(hit.get("physical_contact", false)):
			continue
		contact = true
		armored = armored or int(hit.get("armor_absorbed", 0)) > 0 or int(hit.get("shield_blocked", 0)) > 0
	if not contact:
		return
	var weapon_kind := ItemDefinition.WeaponKind.MELEE if delivery == AbilityDefinition.DamageDelivery.MELEE else ItemDefinition.WeaponKind.RANGED
	var wear := actor._equipment.wear_weapon(actor.equipped_weapon_id, weapon_kind, armored, rng)
	if not wear.is_empty():
		wear["actor_id"] = actor.participant_id
		wear["ability_id"] = ability_id
		if int(wear.amount) > 0 and int(wear.durability_after) == 0:
			actor.refresh_from_hero()
		events.append(wear)


static func _failure(reason: String) -> Dictionary:
	return {"success": false, "reason": reason, "events": []}
