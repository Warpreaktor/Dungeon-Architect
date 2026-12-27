class_name BattleStatusRules
extends RefCounted


static func health_limit(base_maximum: int, statuses: Dictionary) -> int:
	var reduction_percent: int = 0
	for status in statuses.values():
		reduction_percent += int(status.get("max_health_reduction_percent", 0)) * int(status.get("stacks", 1))
	var reduction: int = ceili(float(base_maximum) * float(reduction_percent) / float(BattleMath.PERCENT_SCALE))
	return maxi(base_maximum - reduction, 1)


static func modifier(statuses: Dictionary, stat: int) -> int:
	var total: int = 0
	for active in statuses.values():
		if stat == AbilityEffectDefinition.Stat.ARMOR:
			total -= int(active.get("armor_penalty", 0)) * int(active.get("stacks", 1))
		if int(active.get("stat", AbilityEffectDefinition.Stat.NONE)) == stat:
			total += int(active.get("modifier", 0)) * int(active.get("stacks", 1))
	return total


static func incoming_damage_multiplier(statuses: Dictionary, delivery: int) -> float:
	var key: String
	match delivery:
		AbilityDefinition.DamageDelivery.MELEE, AbilityDefinition.DamageDelivery.RANGED:
			key = "incoming_physical_damage_multiplier"
		AbilityDefinition.DamageDelivery.MAGIC:
			key = "incoming_magic_damage_multiplier"
		_:
			return 1.0
	var result: float = 1.0
	for status in statuses.values():
		result *= pow(float(status.get(key, 1.0)), maxi(int(status.get("stacks", 1)), 1))
	return result


static func incoming_damage_description(physical: float, magic: float) -> PackedStringArray:
	var parts := PackedStringArray()
	if not is_equal_approx(physical, 1.0):
		parts.append("Получаемый физический урон: ×%s" % DescriptionTemplate.number(physical))
	if not is_equal_approx(magic, 1.0):
		parts.append("Получаемый магический урон: ×%s" % DescriptionTemplate.number(magic))
	return parts


static func can_apply(statuses: Dictionary, effect: AbilityEffectDefinition, allow_refresh: bool = true) -> bool:
	var previous: Dictionary = statuses.get(effect.status_id, {})
	if previous.is_empty():
		return true
	match effect.effective_stack_policy():
		AbilityEffectDefinition.Stack.ADD:
			return int(previous.get("stacks", 1)) < effect.max_stacks
		AbilityEffectDefinition.Stack.REFRESH:
			return allow_refresh
	return false


static func apply(statuses: Dictionary, effect: AbilityEffectDefinition, tick: int, partial_phase: bool, source_id: String = "", round_number: int = -1) -> void:
	if not can_apply(statuses, effect):
		return
	var previous: Dictionary = statuses.get(effect.status_id, {})
	var policy: int = effect.effective_stack_policy()
	var damage_range := effect.effective_tick_damage_range()
	var stacks: int = int(previous.get("stacks", 0)) + 1 if policy == AbilityEffectDefinition.Stack.ADD else 1
	var instance_ticks: Array = previous.get("instance_ticks", []).duplicate(true) if policy == AbilityEffectDefinition.Stack.ADD else []
	if effect.max_health_reduction_percent > 0 or effect.independent_stack_duration:
		instance_ticks.append({"ticks": effect.duration_ticks, "applied_tick": tick,
			"skip_partial_phase": partial_phase})
		if damage_range.maximum > 0 and not source_id.is_empty():
			instance_ticks.back()["source_id"] = source_id
	statuses[effect.status_id] = {
		"label": previous.get("label", effect.status_label if not effect.status_label.is_empty() else effect.status_id),
		"amount": effect.amount,
		"modifier": effect.effective_status_modifier(),
		"armor_penalty": effect.armor_penalty,
		"marks_damaged_armor": effect.marks_damaged_armor,
		"stat": effect.effective_status_stat(),
		"clock": effect.effective_status_clock(),
		"ticks": effect.duration_ticks,
		"stacks": stacks,
		"applied_tick": tick,
		"tick_damage_min": damage_range.minimum,
		"tick_damage_max": damage_range.maximum,
		"next_block_penalty": effect.next_block_penalty,
		"counter_damage_multiplier": effect.counter_damage_multiplier,
		"incoming_damage_reduction_percent": effect.incoming_damage_reduction_percent,
		"incoming_physical_damage_multiplier": effect.incoming_physical_damage_multiplier,
		"incoming_magic_damage_multiplier": effect.incoming_magic_damage_multiplier,
		"counter_melee_only": effect.counter_melee_only,
		"counter_requires_hit": effect.counter_requires_hit,
		"counter_ability_id": effect.status_id,
		"battle_only": effect.battle_only,
		"max_health_reduction_percent": effect.max_health_reduction_percent,
		"instance_ticks": instance_ticks,
		"skip_partial_phase": damage_range.maximum <= 0
			and effect.effective_status_clock() == AbilityEffectDefinition.Clock.OWNER_PHASE
			and partial_phase
	}
	if effect.counter_base_damage_range != null:
		statuses[effect.status_id]["counter_damage_min"] = effect.counter_base_damage_range.minimum
		statuses[effect.status_id]["counter_damage_max"] = effect.counter_base_damage_range.maximum
	if effect.effective_status_clock() == AbilityEffectDefinition.Clock.ROUND:
		statuses[effect.status_id]["applied_round"] = round_number
	if effect.randomizes_target:
		statuses[effect.status_id]["randomizes_target"] = true
	if effect.hold_combat_pose:
		statuses[effect.status_id]["hold_combat_pose"] = true
	if effect.immobilizes:
		statuses[effect.status_id]["immobilizes"] = true
		statuses[effect.status_id]["source_id"] = source_id
	if damage_range.maximum > 0 and (not source_id.is_empty() or previous.has("damage_sources")):
		var prior: Variant = previous.get("damage_sources", [])
		var sources: Array = prior.duplicate() if policy == AbilityEffectDefinition.Stack.ADD and prior is Array else []
		if sources.size() != stacks - 1:
			sources.resize(stacks - 1)
			for index in sources.size():
				if sources[index] == null:
					sources[index] = ""
		sources.append(source_id)
		statuses[effect.status_id]["damage_sources"] = sources
	if previous.has("interval_steps"):
		statuses[effect.status_id]["interval_steps"] = previous["interval_steps"]


static func tick_range(status: Dictionary) -> DamageRange:
	var legacy := int(status.get("tick_damage", 0))
	return DamageRange.between(int(status.get("tick_damage_min", legacy)), int(status.get("tick_damage_max", legacy)))


static func ticking_entries(statuses: Dictionary, clock: int, rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for status_id in statuses:
		var status: Dictionary = statuses[status_id]
		if int(status.get("clock", -1)) != clock or bool(status.get("skip_partial_phase", false)):
			continue
		var damage_range := tick_range(status)
		if damage_range.maximum <= 0:
			continue
		var damage := 0
		var rolls: Array[int] = []
		for stack_index in range(maxi(int(status.get("stacks", 1)), 1)):
			var rolled := damage_range.roll(rng)
			damage += rolled
			rolls.append(rolled)
		if damage > 0:
			entries.append({"status_id": str(status_id), "damage": damage,
				"damage_sources": status.get("damage_sources", []) if status.get("damage_sources", []) is Array else [],
				"damage_rolls": rolls})
	return entries


static func advance(statuses: Dictionary, clock: int, current_tick: int = -1) -> Array[String]:
	var expired: Array[String] = []
	for status_id in statuses.keys():
		var status: Dictionary = statuses[status_id]
		if int(status.get("clock", AbilityEffectDefinition.Clock.LEGACY_HERO_PHASE)) != clock:
			continue
		if clock == AbilityEffectDefinition.Clock.ROUND and current_tick <= int(status.get("applied_round", -1)):
			continue
		var instances: Array = status.get("instance_ticks", [])
		if not instances.is_empty():
			var remaining: Array = []
			for item in instances:
				var instance: Dictionary = item.duplicate()
				if bool(instance.get("skip_partial_phase", false)):
					instance["skip_partial_phase"] = false
				elif current_tick < 0 or int(instance.get("applied_tick", -1)) != current_tick:
					instance["ticks"] = int(instance["ticks"]) - 1
				if int(instance["ticks"]) > 0:
					remaining.append(instance)
			if remaining.is_empty():
				statuses.erase(status_id)
				expired.append(str(status_id))
			else:
				status["instance_ticks"] = remaining
				status["stacks"] = remaining.size()
				if status.has("damage_sources"):
					status["damage_sources"] = remaining.map(func(instance: Dictionary) -> String: return str(instance.get("source_id", "")))
				status["ticks"] = int(remaining[0]["ticks"])
				statuses[status_id] = status
			continue
		if clock != AbilityEffectDefinition.Clock.ROUND and current_tick >= 0 and int(status.get("applied_tick", -1)) == current_tick and tick_range(status).maximum <= 0:
			continue
		if clock == AbilityEffectDefinition.Clock.OWNER_PHASE and bool(status.get("skip_partial_phase", false)):
			status["skip_partial_phase"] = false
			statuses[status_id] = status
			continue
		status["ticks"] = int(status.get("ticks", 0)) - 1
		if int(status["ticks"]) <= 0:
			statuses.erase(status_id)
			expired.append(str(status_id))
		else:
			statuses[status_id] = status
	return expired


static func describe(status: Dictionary) -> String:
	var parts: Array[String] = []
	var stacks: int = maxi(int(status.get("stacks", 1)), 1)
	if bool(status.get("immobilizes", false)):
		parts.append("Не может действовать до освобождения")
	if bool(status.get("randomizes_target", false)):
		parts.append("Выбранная цель заменяется случайной допустимой целью той же стороны")
	var blocked_id := str(status.get("blocked_ability_id", ""))
	if not blocked_id.is_empty():
		var ability := AbilityCatalog.get_ability(blocked_id)
		parts.append("Заблокирован приём: %s" % (ability.display_name if ability != null else blocked_id))
	var damage_range := tick_range(status).scaled(stacks)
	if damage_range.maximum > 0:
		parts.append("Урон за фазу: %s HP" % DescriptionTemplate.damage_range(damage_range))
	var hp_reduction: int = int(status.get("max_health_reduction_percent", 0))
	if hp_reduction > 0:
		parts.append("Максимум HP: −%d%% за стек; стеков: %d" % [hp_reduction, stacks])
	var block_penalty: int = int(status.get("next_block_penalty", 0))
	if block_penalty > 0:
		parts.append("Следующий блок: −%d" % block_penalty)
	var armor_penalty: int = int(status.get("armor_penalty", 0)) * stacks
	if armor_penalty > 0:
		parts.append("Броня: −%d" % armor_penalty)
	var reduction: int = int(status.get("incoming_damage_reduction_percent", 0))
	if reduction > 0:
		parts.append("Урон следующей входящей атаки: −%d%%" % reduction)
	for line in incoming_damage_description(pow(float(status.get("incoming_physical_damage_multiplier", 1.0)), stacks), pow(float(status.get("incoming_magic_damage_multiplier", 1.0)), stacks)):
		parts.append(line)
	var counter: float = float(status.get("counter_damage_multiplier", 0.0))
	if counter > 0.0:
		parts.append("Контратака: ×%s" % DescriptionTemplate.number(counter))
	var value: int = int(status.get("modifier", 0)) * stacks
	if value != 0:
		var label: String = "Модификатор"
		match int(status.get("stat", AbilityEffectDefinition.Stat.NONE)):
			AbilityEffectDefinition.Stat.AGILITY: label = "Ловкость"
			AbilityEffectDefinition.Stat.ACCURACY: label = "Меткость"
			AbilityEffectDefinition.Stat.DODGE_PERCENT: label = "Уклонение"
			AbilityEffectDefinition.Stat.ATTACK_POWER: label = "Атака"
			AbilityEffectDefinition.Stat.MELEE_DODGE_PERCENT: label = "Уклонение от ближней атаки, п.п."
			AbilityEffectDefinition.Stat.ARMOR_PIERCE_PERCENT: label = "Пробитие брони и блока, %"
			AbilityEffectDefinition.Stat.ARMOR: label = "Броня"
		parts.append("%s: %+d" % [label, value])
	if int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.SKIPPED_TURN:
		parts.append("Осталось ходов: %d" % int(status.get("ticks", 0)))
	elif int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.MELEE_INCOMING_ATTACK:
		parts.append("До следующей входящей ближней атаки")
	elif int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.OUTGOING_ATTACK:
		parts.append("До следующей собственной атаки")
	elif int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.BATTLE:
		parts.append("До конца боя")
	elif int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.INCOMING_ATTACK:
		parts.append("Осталось входящих атак: %d" % int(status.get("ticks", 0)))
	elif bool(status.get("randomizes_target", false)):
		parts.append("Осталось собственных ходов: %d" % int(status.get("ticks", 0)))
	elif not blocked_id.is_empty():
		parts.append("Осталось собственных ходов: %d" % int(status.get("ticks", 0)))
	elif int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.ROUND:
		parts.append("До начала хода носителя: %s" % DescriptionTemplate.quantity(int(status.get("ticks", 0)), "раунд", "раунда", "раундов"))
	else:
		var instances: Array = status.get("instance_ticks", [])
		if instances.is_empty():
			parts.append("Осталось фаз: %d" % int(status.get("ticks", 0)))
		else:
			var remaining: Array[String] = []
			for instance in instances:
				remaining.append(str(int(instance.get("ticks", 0))))
			var unit: String = "собственных ходов" if int(status.get("clock", -1)) == AbilityEffectDefinition.Clock.OWNER_PHASE else "фаз"
			parts.append("Осталось %s по накоплениям: %s" % [unit, ", ".join(remaining)])
	return ". ".join(parts)
