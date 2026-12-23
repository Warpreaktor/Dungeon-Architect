class_name ShopUpgradeTile
extends Button

var member: HeroState
var upgrade: PersonalArmamentUpgradeDefinition
var quote: Dictionary = {}
var owned := false


func configure(hero: HeroState, definition: PersonalArmamentUpgradeDefinition, current_quote: Dictionary, acquired: bool, selectable: bool) -> void:
	member = hero
	upgrade = definition
	quote = current_quote.duplicate(true)
	owned = acquired
	var level := int(member.personal_armament.upgrade_levels.get(upgrade.upgrade_id, 0))
	var shown_level := level if owned else level + 1
	icon = member.personal_armament.definition.icon
	text = "%s\n%s · %d / %d" % [upgrade.display_name, member.definition.display_name, shown_level, upgrade.level_limit()]
	if not owned:
		text += " · %d монет" % int(quote.get("price", 0))
	tooltip_text = "%s\n%s" % [upgrade.display_name, member.definition.display_name]
	if not owned and (not selectable or not quote.get("available", false)):
		modulate = Color(0.72, 0.72, 0.72)
		tooltip_text += "\n" + (str(quote.get("reason", "")) if selectable else "Выберите героя в фильтрах предметов")
