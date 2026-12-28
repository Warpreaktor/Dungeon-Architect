class_name BattleAttributeTooltip
extends RefCounted


static func strength_description() -> String:
	return "Сила: +%s урона ближнего боя за очко" % DescriptionTemplate.number(BattleMath.RULES.melee_strength_factor)


static func agility_description() -> String:
	return "Ловкость: +%s урона дальнего боя за очко" % DescriptionTemplate.number(BattleMath.RULES.ranged_agility_factor)


static func accuracy_description() -> String:
	var per_point: int = BattleMath.accuracy_total(1, 0, 0) - BattleMath.accuracy_total(0, 0, 0)
	return "Меткость: +%d п.п. за каждое очко Ловкости" % per_point


static func set_attack_value(label: Label, damage: DamageRange, field: String) -> void:
	label.text = DescriptionTemplate.damage_range(damage)
	label.tooltip_text = CharacterStats.COMPARISON_LABELS[field] + ": " + label.text


static func apply_event_stats(event: Dictionary, agility: Label, dodge: Label, accuracy: Label, attack: Label) -> void:
	if event.has("agility_after"):
		agility.text = "%d" % int(event["agility_after"])
	if event.has("dodge_after"):
		dodge.text = "%d%%" % int(event["dodge_after"])
	if event.has("accuracy_after"):
		accuracy.text = "%d%%" % (BattleMath.PERCENT_SCALE + int(event["accuracy_after"]))
	if event.has("attack_min_after") and event.has("attack_max_after") and event.has("attack_kind_after"):
		set_attack_value(attack, DamageRange.between(int(event["attack_min_after"]), int(event["attack_max_after"])), str(event["attack_kind_after"]))
