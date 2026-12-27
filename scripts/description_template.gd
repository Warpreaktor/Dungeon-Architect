class_name DescriptionTemplate
extends RefCounted

const QUALITY_COLOR: Color = Color("#e6c99a")


static func numeric_values(resource: Resource, prefix: String = "") -> Dictionary:
	var values: Dictionary = {}
	if resource == null:
		return values
	for property in resource.get_property_list():
		if not (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (int(property["usage"]) & PROPERTY_USAGE_STORAGE):
			continue
		var name: String = str(property["name"])
		var value: Variant = resource.get(name)
		if value is int or value is float:
			values[prefix + name] = value
	return values


static func number(value: Variant) -> String:
	if value is DamageRange:
		return damage_range(value)
	if value is float:
		if is_equal_approx(value, roundf(value)):
			return str(roundi(value))
		return str(value).replace(".", ",")
	return str(value)


static func damage_range(value: DamageRange) -> String:
	if value.minimum == value.maximum:
		return number(value.minimum)
	return "%d–%d" % [value.minimum, value.maximum]


static func render(template: String, values: Dictionary) -> String:
	var formatted: Dictionary = {}
	for key in values:
		formatted[key] = number(values[key])
	return template.format(formatted)


static func unresolved_tokens(text: String) -> PackedStringArray:
	var pattern := RegEx.new()
	pattern.compile("\\{[a-zA-Z_][a-zA-Z_0-9]*\\}")
	var result := PackedStringArray()
	for token in pattern.search_all(text):
		result.append(token.get_string())
	return result


static func escape_bbcode(value: String) -> String:
	return value.replace("[", "[lb]")


static func colored(value: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), escape_bbcode(value)]


static func equipment_value(item: ItemDefinition, instance: ItemInstance, field: String, value: String, rich: bool = false) -> String:
	if rich and ItemMagicCatalog.quality_value(item, instance, field) > ItemMagicCatalog.quality_value(item, null, field):
		return colored(value, QUALITY_COLOR)
	return value


static func resource_amount(current: int, maximum: int) -> String:
	return "%d/%d" % [current, maximum]


static func durability_amount(current: int, maximum: int) -> String:
	return "%s%s" % [resource_amount(current, maximum), " · Сломано" if current <= 0 else ""]


static func durability_text(item: ItemDefinition, instance: ItemInstance = null, rich: bool = false) -> String:
	if not ItemDurabilityService.tracks(item):
		return ""
	var maximum := ItemDurabilityService.maximum(item, instance)
	var current := instance.durability if instance != null else maximum
	var result := "Прочность: %d / %s" % [current, equipment_value(item, instance, "max_durability", number(maximum), rich)]
	if ItemDurabilityService.is_broken(instance, item):
		result += " · " + (colored("Сломано", Color("#ef8a81")) if rich else "Сломано")
	return result


static func equipment_properties(item: ItemDefinition, instance: ItemInstance = null, rich: bool = false) -> PackedStringArray:
	var lines := PackedStringArray()
	if item == null:
		return lines
	if ItemDurabilityService.is_broken(instance, item):
		lines.append(durability_text(item, instance, rich))
		return lines
	for key in CharacterStats.EQUIPMENT_FIELDS:
		var value: int = ItemMagicCatalog.effective_value(item, instance, key)
		if value == 0:
			continue
		var suffix: String = " п.п." if key in ["dodge_bonus_percent", "accuracy_bonus_percent"] else ("%" if key == "poison_resistance_percent" else "")
		var formatted: String = ("+" if value > 0 else "") + number(value) + suffix
		lines.append("%s: %s" % [CharacterStats.EQUIPMENT_LABELS[key], equipment_value(item, instance, key, formatted, rich)])
	var condition := durability_text(item, instance, rich)
	if not condition.is_empty():
		lines.append(condition)
	return lines


static func comparison(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var changes := PackedStringArray()
	for key in CharacterStats.COMPARISON_FIELDS:
		if key in CharacterStats.DAMAGE_FIELDS:
			var change := _range_comparison(before, after, key)
			if not change.is_empty():
				changes.append(change)
			continue
		var delta: float = float(after.get(key, 0)) - float(before.get(key, 0))
		if is_zero_approx(delta):
			continue
		var suffix: String = " п.п." if key in CharacterStats.PERCENT_FIELDS else ""
		changes.append("%s: %s%s%s" % [CharacterStats.COMPARISON_LABELS[key], "+" if delta > 0 else "", number(delta), suffix])
	return changes


static func comparison_details(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var changes := PackedStringArray()
	for key in CharacterStats.COMPARISON_FIELDS:
		if key in CharacterStats.DAMAGE_FIELDS:
			var change := _range_comparison(before, after, key)
			if not change.is_empty():
				changes.append(change)
			continue
		var previous: float = float(before.get(key, 0))
		var proposed: float = float(after.get(key, 0))
		var delta: float = proposed - previous
		if is_zero_approx(delta):
			continue
		var suffix: String = " п.п." if key in CharacterStats.PERCENT_FIELDS else ""
		changes.append("%s: %s%s → %s%s (%s%s%s)" % [
			CharacterStats.COMPARISON_LABELS[key], number(previous), suffix,
			number(proposed), suffix, "+" if delta > 0 else "", number(delta), suffix
		])
	return changes


static func _range_comparison(before: Dictionary, after: Dictionary, key: String) -> String:
	var previous := CharacterStats.attack_range(before, key)
	var proposed := CharacterStats.attack_range(after, key)
	if previous.minimum == proposed.minimum and previous.maximum == proposed.maximum:
		return ""
	return "%s: %s → %s" % [CharacterStats.COMPARISON_LABELS[key], damage_range(previous), damage_range(proposed)]


static func quantity(value: int, singular: String, few: String, many: String) -> String:
	var last: int = absi(value) % 10
	var last_pair: int = absi(value) % 100
	var word: String = many
	if last_pair < 11 or last_pair > 14:
		if last == 1:
			word = singular
		elif last >= 2 and last <= 4:
			word = few
	return "%d %s" % [value, word]


static func phases(value: int) -> String:
	return quantity(value, "фазу", "фазы", "фаз")


static func configure_durability_badge(badge: Label, icon: TextureRect, item: ItemDefinition, instance: ItemInstance, side: float) -> void:
	var tracked := instance != null and ItemDurabilityService.tracks(item)
	var broken := ItemDurabilityService.is_broken(instance, item)
	badge.visible = tracked
	badge.text = resource_amount(instance.durability, ItemDurabilityService.maximum(item, instance)) if tracked else ""
	badge.add_theme_font_size_override("font_size", clampi(roundi(side * 0.22), 8, 13))
	badge.add_theme_color_override("font_color", Color("#ff8c85") if broken else Color("#e4e9ef"))
	if broken:
		icon.modulate = Color(0.48, 0.48, 0.48)


static func make_durability_badge(parent: Control) -> Label:
	var badge := Label.new()
	badge.name = "Durability"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.clip_text = true
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	badge.add_theme_color_override("font_outline_color", Color.BLACK)
	badge.add_theme_constant_override("outline_size", 5)
	parent.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	badge.hide()
	return badge


static func upgrade_rank(level: int) -> String:
	const RANKS := ["0", "I", "II", "III", "IV", "V"]
	return RANKS[level] if level >= 0 and level < RANKS.size() else str(level)


static func upgrade_stage(current: int, maximum: int, target: int) -> String:
	var progress := upgrade_rank(current)
	if target != current:
		progress += " → " + upgrade_rank(target)
	return "Ступень: %s / %s" % [progress, upgrade_rank(maximum)]


static func armament_upgrade_damage(hero: HeroState, upgrade: PersonalArmamentUpgradeDefinition, target_level: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var current_level := int(hero.personal_armament.upgrade_levels.get(upgrade.upgrade_id, 0))
	var before := CharacterStats.hero_values(hero)
	var after := CharacterStats.preview_armament_upgrade(hero, upgrade.upgrade_id, target_level) if target_level != current_level else before
	if after.is_empty():
		return lines
	for magical in [false, true]:
		var bonus := upgrade.damage_bonus(target_level, magical)
		if current_level != target_level:
			bonus -= upgrade.damage_bonus(current_level, magical)
		if bonus == 0:
			continue
		var field := "magical_attack" if magical else str(before.preferred_attack)
		var label := "Маг. урон" if magical else ("Дальн. урон" if field == "ranged_attack" else "Ближ. урон")
		var value := damage_range(CharacterStats.attack_range(after, field))
		if target_level != current_level:
			value = damage_range(CharacterStats.attack_range(before, field)) + " → " + value
		lines.append("%s: %s (%+d)" % [label, value, bonus])
	return lines


static func armament_damage_summary(state: PersonalArmamentState) -> PackedStringArray:
	var lines := PackedStringArray()
	if state == null or state.definition == null:
		return lines
	var armament := state.definition
	for magical in [false, true]:
		var base := armament.magical_damage_range_with_components(state.installed_components) if magical else armament.physical_damage_range_with_components(state.installed_components)
		var total := armament.magical_damage_range_with_components(state.installed_components, state.upgrade_levels) if magical else armament.physical_damage_range_with_components(state.installed_components, state.upgrade_levels)
		var bonus := armament.damage_from_upgrades(state.upgrade_levels, magical)
		var label := "Магический урон орудия" if magical else "Физический урон орудия"
		var value := damage_range(total)
		if bonus != 0:
			value = "%s → %s (%+d)" % [damage_range(base), value, bonus]
		lines.append("%s: %s" % [label, value])
	return lines
