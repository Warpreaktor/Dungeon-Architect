class_name AbilityMechanicsText
extends RefCounted

const STATUS_STAT_NAMES := {
	AbilityEffectDefinition.Stat.DODGE_PERCENT: "Уклонение",
	AbilityEffectDefinition.Stat.AGILITY: "Ловкость",
	AbilityEffectDefinition.Stat.ACCURACY: "Меткость",
	AbilityEffectDefinition.Stat.ATTACK_POWER: "Мощность атаки",
	AbilityEffectDefinition.Stat.MELEE_DODGE_PERCENT: "Уклонение от ближних атак",
	AbilityEffectDefinition.Stat.ARMOR_PIERCE_PERCENT: "Пробитие",
	AbilityEffectDefinition.Stat.ARMOR: "Броня"
}
const EFFECT_NAMES := {
	AbilityEffectDefinition.Kind.BLOCK: "Блок",
	AbilityEffectDefinition.Kind.WAIT: "Пропуск действия",
	AbilityEffectDefinition.Kind.DRAIN_ENERGY: "Истощение энергии",
	AbilityEffectDefinition.Kind.TRANSFER_ENERGY: "Передача энергии",
	AbilityEffectDefinition.Kind.BARRIER: "Барьер",
	AbilityEffectDefinition.Kind.DELAYED_DAMAGE: "Отложенный урон",
	AbilityEffectDefinition.Kind.MEDITATE: "Медитация",
	AbilityEffectDefinition.Kind.RESONANCE_SEAL: "Резонансная печать",
	AbilityEffectDefinition.Kind.HP_COST: "Расход HP",
	AbilityEffectDefinition.Kind.ENERGY_STRIKE: "Удар по энергии"
}


static func mechanics(ability: AbilityDefinition) -> PackedStringArray:
	var lines := PackedStringArray()
	if ability == null:
		return lines
	if ability.passive:
		lines.append("Пассивная способность")
		if ability.passive_health_threshold_percent > 0:
			lines.append("Пассивный бонус при потере HP: порог %s%%, максимум +%s%% урона" % [
				DescriptionTemplate.number(ability.passive_health_threshold_percent),
				DescriptionTemplate.number(ability.passive_max_damage_bonus_percent)
			])
	if ability.requires_full_fury:
		lines.append("Требуется полная ярость")
	if ability.fury_spend_after_cast > 0:
		lines.append("Расход ярости после применения: %s" % DescriptionTemplate.number(ability.fury_spend_after_cast))
	if ability.energy_at_most_percent >= 0:
		lines.append("Энергия не выше %s%%" % DescriptionTemplate.number(ability.energy_at_most_percent))
	if ability.heal_on_kill_percent > 0:
		lines.append("Лечение после убийства: %s%%" % DescriptionTemplate.number(ability.heal_on_kill_percent))
	if ability.cooldown_turns > 0:
		lines.append("Восстановление: %s" % DescriptionTemplate.phases(ability.cooldown_turns))
	if ability.maximum_range != AbilityDefinition.UNLIMITED_RANGE:
		lines.append("Дистанция: %s–%s" % [DescriptionTemplate.number(ability.minimum_range), DescriptionTemplate.number(ability.maximum_range)])
	for cost_id in ability.resource_costs:
		var amount := ability.resource_cost(str(cost_id))
		if amount > 0:
			lines.append("%s: %s" % ["Энергия" if cost_id == "energy" else str(cost_id), DescriptionTemplate.number(amount)])
	for requirement in ability.requirements:
		if requirement != null:
			lines.append(requirement.failure_reason())
	for effect in ability.effects:
		if effect == null:
			continue
		lines.append_array(_effect_mechanics(effect))
	return lines


static func damage_preview_lines(ability: AbilityDefinition, actor: BattleParticipant, effect: AbilityEffectDefinition, target: BattleParticipant = null, slot_index: int = AbilityExecutor.UNASSIGNED_PREVIEW_SLOT) -> PackedStringArray:
	var lines := PackedStringArray()
	if effect == null:
		return lines
	match effect.kind:
		AbilityEffectDefinition.Kind.DAMAGE:
			var title := "Мощность тарана" if effect.equipment_damage_only else "Урон до защиты"
			var hits := effect.hit_count_for(actor)
			if hits > 1:
				title += " за удар"
			if actor != null:
				var raw := AbilityExecutor.preview_damage_range(actor, ability, effect, target, slot_index)
				lines.append("%s: %s" % [title, DescriptionTemplate.damage_range(raw)])
				if slot_index == AbilityExecutor.UNASSIGNED_PREVIEW_SLOT and effect.first_slot_multiplier > 0.0:
					var first := AbilityExecutor.preview_damage_range(actor, ability, effect, target, 0)
					if first.minimum != raw.minimum or first.maximum != raw.maximum:
						lines.append("В первом слоте: %s" % DescriptionTemplate.damage_range(first))
				if effect.secondary_damage_percent != BattleMath.PERCENT_SCALE:
					var secondary := AbilityExecutor.preview_damage_range(actor, ability, effect, target, slot_index, -999999, false, effect.secondary_damage_percent)
					lines.append("По дополнительной цели: %s" % DescriptionTemplate.damage_range(secondary))
			else:
				lines.append("Базовый урон: %s" % DescriptionTemplate.damage_range(effect.effective_base_damage_range()))
			if hits > 1:
				lines.append("Ударов: %d" % hits)
			var wear := effect.effective_armor_wear_damage_range()
			if wear != null:
				lines.append("Износ при контакте с бронёй: %s" % DescriptionTemplate.damage_range(BattleEquipment.scaled_wear_range(wear, effect.equipment_wear_multiplier)))
		AbilityEffectDefinition.Kind.ENERGY_STRIKE:
			lines.append("Урон по энергии: %s" % DescriptionTemplate.damage_range(effect.effective_base_damage_range()))
		AbilityEffectDefinition.Kind.DELAYED_DAMAGE:
			lines.append("Отложенный урон: %s" % DescriptionTemplate.damage_range(effect.effective_base_damage_range()))
		AbilityEffectDefinition.Kind.APPLY_STATUS:
			var tick := effect.effective_tick_damage_range()
			if tick.maximum > 0:
				var label := effect.status_label if not effect.status_label.is_empty() else effect.status_id
				lines.append("%s: %s HP за тик, %s" % [label, DescriptionTemplate.damage_range(tick), effect.status_duration_description()])
			if actor != null and effect.counter_damage_multiplier > 0.0:
				var base := DamageRange.resolve(effect.counter_base_damage_range, 0)
				var counter := AbilityExecutor.counter_damage_range(actor, base, effect.counter_damage_multiplier, AbilityCatalog.passive_damage_multiplier(actor))
				lines.append("Контратака: %s" % DescriptionTemplate.damage_range(counter))
		AbilityEffectDefinition.Kind.WAIT:
			if actor != null and actor.team_id == "enemies":
				var owner := MonsterCatalog.bond_owner(actor.definition_id)
				if owner != null and owner.battle_bond != null and owner.battle_bond.protect_ability_id == ability.ability_id:
					var counter := AbilityExecutor.counter_damage_range(actor, effect.effective_base_damage_range(), owner.battle_bond.counter_multiplier)
					lines.append("Контратака: %s" % DescriptionTemplate.damage_range(counter))
	return lines


static func _effect_mechanics(effect: AbilityEffectDefinition) -> PackedStringArray:
	var lines := PackedStringArray()
	var target := "На себя" if effect.recipient == AbilityEffectDefinition.Recipient.SELF else "На цель"
	match effect.kind:
		AbilityEffectDefinition.Kind.DAMAGE:
			lines.append("%s · Урон: база %s ×%s" % [target, DescriptionTemplate.damage_range(effect.effective_base_damage_range()), DescriptionTemplate.number(effect.effective_damage_multiplier())])
			if effect.hit_count > 1:
				lines.append("Попаданий: %s" % DescriptionTemplate.number(effect.hit_count))
			if effect.include_source_neighbors:
				lines.append("Соседи цели и атакующего: %s%% мощности, всего до %s целей" % [DescriptionTemplate.number(effect.secondary_damage_percent), DescriptionTemplate.number(effect.maximum_adjacent_targets())])
			elif effect.adjacent_targets_each_side > 0:
				lines.append("Выбранная цель и ближайшие бойцы по обе стороны: по %s с каждой стороны" % DescriptionTemplate.number(effect.adjacent_targets_each_side))
			if effect.armor_pierce_fraction > 0.0:
				lines.append("Пробитие блока: %s%%" % DescriptionTemplate.number(effect.armor_pierce_fraction * BattleMath.PERCENT_SCALE))
			if effect.target_health_below_percent > 0 and effect.vs_low_health_multiplier > 0.0:
				lines.append("HP цели строго ниже %s%%: урон ×%s" % [DescriptionTemplate.number(effect.target_health_below_percent), DescriptionTemplate.number(effect.vs_low_health_multiplier)])
			if effect.bonus_vs_damaged_armor_percent > 0:
				lines.append("По повреждённой броне: +%s%%" % DescriptionTemplate.number(effect.bonus_vs_damaged_armor_percent))
			if effect.vs_block_multiplier > 0.0:
				lines.append("По блокирующей цели: ×%s" % DescriptionTemplate.number(effect.vs_block_multiplier))
			if effect.vs_undead_multiplier > 0.0:
				lines.append("По нежити: ×%s" % DescriptionTemplate.number(effect.vs_undead_multiplier))
			if effect.vs_target_status_multiplier > 0.0:
				lines.append("При состоянии %s: ×%s" % [effect.target_status_id if not effect.target_status_id.is_empty() else effect.actor_status_id, DescriptionTemplate.number(effect.vs_target_status_multiplier)])
			if effect.first_slot_multiplier > 0.0:
				lines.append("В первом слоте: ×%s" % DescriptionTemplate.number(effect.first_slot_multiplier))
			if effect.equipment_damage_only:
				lines.append("Повреждает только снаряжение")
		AbilityEffectDefinition.Kind.ENERGY_STRIKE:
			lines.append("%s · Урон по энергии: %s" % [target, DescriptionTemplate.damage_range(effect.effective_base_damage_range())])
		AbilityEffectDefinition.Kind.DELAYED_DAMAGE:
			lines.append("%s · Отложенный урон: %s" % [target, DescriptionTemplate.damage_range(effect.effective_base_damage_range())])
		AbilityEffectDefinition.Kind.HEAL:
			lines.append("%s · Восстановление HP" % target)
			if effect.heal_if_health_at_most_percent > 0:
				lines.append("При HP не выше %s%%" % DescriptionTemplate.number(effect.heal_if_health_at_most_percent))
		AbilityEffectDefinition.Kind.APPLY_STATUS:
			var status_name := effect.status_label if not effect.status_label.is_empty() else effect.status_id
			lines.append("%s · %s %s" % [target, status_name, effect.status_duration_description()])
			if effect.effective_status_stat() != AbilityEffectDefinition.Stat.NONE:
				var stat_name: String = str(STATUS_STAT_NAMES.get(effect.effective_status_stat(), AbilityEffectDefinition.Stat.keys()[effect.effective_status_stat()]))
				var modifier := effect.effective_status_modifier()
				lines.append("%s: %s%s" % [stat_name, "+" if modifier > 0 else "", DescriptionTemplate.number(modifier)])
			if effect.effective_tick_damage_range().maximum > 0:
				lines.append("Урон за тик: %s" % DescriptionTemplate.damage_range(effect.effective_tick_damage_range()))
			if effect.max_health_reduction_percent > 0:
				lines.append("Уменьшение максимума HP: %s%%, предел стеков: %s" % [DescriptionTemplate.number(effect.max_health_reduction_percent), DescriptionTemplate.number(effect.max_stacks)])
			if effect.armor_penalty > 0:
				lines.append("Ослабление брони: %s" % DescriptionTemplate.number(effect.armor_penalty))
			if effect.incoming_damage_reduction_percent > 0:
				lines.append("Снижение входящего урона: %s%%" % DescriptionTemplate.number(effect.incoming_damage_reduction_percent))
			lines.append_array(BattleStatusRules.incoming_damage_description(effect.incoming_physical_damage_multiplier, effect.incoming_magic_damage_multiplier))
			if effect.requires_hit:
				lines.append("Требует попадания")
			lines.append(effect.stack_description())
		AbilityEffectDefinition.Kind.REMOVE_STATUS:
			lines.append("%s · Снятие состояния: %s" % [target, effect.status_id])
		_:
			lines.append("%s · %s" % [target, str(EFFECT_NAMES.get(effect.kind, AbilityEffectDefinition.Kind.keys()[effect.kind]))])
			if effect.amount != 0:
				lines.append("Величина: %s" % DescriptionTemplate.number(effect.amount))
	return lines
