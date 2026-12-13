class_name BattleCombatLog
extends RefCounted

## Короткие строки для существующей консоли. Только отображение уже
## рассчитанных событий: никаких изменений HP, повторных формул или RNG.


static func participant_name(participant_id: String, hero_name: String, enemy_name: String, support_name: String = "", names: Dictionary = {}) -> String:
	if names.has(participant_id):
		return str(names[participant_id])
	match participant_id:
		"hero":
			return hero_name
		"enemy":
			return enemy_name
		BattleState.SUPPORT_ENEMY_ID:
			return support_name if not support_name.is_empty() else enemy_name
	return participant_id


static func ability_name(ability_id: String) -> String:
	var definition: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
	return definition.display_name if definition != null else ability_id


static func format_event(event: Dictionary, hero_name: String, enemy_name: String, support_name: String = "", names: Dictionary = {}) -> String:
	var kind: String = str(event.get("type", ""))
	var actor: String = participant_name(str(event.get("actor_id", "")), hero_name, enemy_name, support_name, names)
	var target: String = participant_name(str(event.get("target_id", "")), hero_name, enemy_name, support_name, names)
	match kind:
		"bond_marked":
			return "    %s: указал цель %s" % [actor, target]
		"bond_protected":
			return "    %s: прикрывает %s" % [actor, target]
		"attack_intercepted":
			return "    %s: перехватил удар по %s" % [actor, target]
		"bond_form_changed":
			return "    %s: %s" % [actor, "соединился с Кадавром" if bool(event.get("mounted", false)) else "отделился от Кадавра"]
		"enemy_chain_changed":
			return "    %s: смена тактики" % actor
		"enemy_intermission_action":
			return "    %s: подготовка, %s" % [actor, ability_name(str(event.get("ability_id", "")))]
		"tick":
			return "  Такт %d" % int(event.get("tick", 0))
		"target_randomized":
			return "    %s: Хаос изменил цель на %s" % [actor, target]
		"status_attempt":
			return "    %s → %s: %s (%s)" % [actor, target, ability_name(str(event.get("ability_id", ""))), "промах" if bool(event.get("dodged", false)) else "попадание"]
		"grip":
			return "    %s → %s: %s (%s)" % [actor, target, ability_name(str(event.get("ability_id", ""))), "уклонение" if bool(event.get("dodged", false)) else "захват"]
		"attack", "counter":
			if BattleImpactProfile.is_miss(event):
				return "    %s → %s: %s, %s" % [actor, target,
					ability_name(str(event.get("ability_id", ""))), "уклонение" if bool(event.get("dodged", false)) else "промах"]
			if event.has("energy_loss"):
				return "    %s → %s: %s, %s" % [actor, target, ability_name(str(event.get("ability_id", ""))),
					"блок" if bool(event.get("energy_strike_blocked", false)) else "Энергия −%d" % int(event.energy_loss)]
			var parts: Array[String] = []
			parts.append("HP −%d (%d/%d)" % [BattleImpactProfile.hp_damage(event),
				int(event.get("hp_after", 0)), int(event.get("hp_max", 0))])
			if BattleImpactProfile.is_critical(event):
				parts.append("критический удар")
			if int(event.get("shield_wear", 0)) > 0:
				parts.append("прочность щита −%d" % int(event.shield_wear))
			var absorbed: int = BattleImpactProfile.block_damage(event)
			if absorbed > 0:
				parts.append("блок −%d" % absorbed)
			var armor: int = int(event.get("armor_after", 0))
			if armor > 0:
				parts.append("броня %d" % armor)
			var wear: Dictionary = event.get("armor_wear", {})
			if int(wear.get("amount", 0)) > 0:
				var item := ItemCatalog.get_item(str(wear.get("item_id", "")))
				parts.append("%s, прочность −%d (%s)" % [item.display_name if item != null else str(wear.get("item_id", "")), int(wear.amount), DescriptionTemplate.durability_amount(int(wear.durability_after), int(wear.durability_max))])
			var durability: int = int(event.get("shield_durability_after", -1))
			if event.has("shield_durability_max"):
				parts.append("прочность щита %s" % DescriptionTemplate.resource_amount(durability, int(event.shield_durability_max)))
			elif durability >= 0 and (not event.has("shield_blocked") or int(event.shield_blocked) > 0):
				parts.append("прочность щита %d" % durability)
			if not str(event.get("shield_broken", "")).is_empty():
				parts.append("щит разбит")
			return "    %s → %s: %s, %s" % [actor, target,
				ability_name(str(event.get("ability_id", ""))), ", ".join(parts)]
		"weapon_wear":
			if int(event.get("amount", 0)) <= 0:
				return ""
			var item := ItemCatalog.get_item(str(event.get("item_id", "")))
			return "    %s: %s, прочность −%d (%s)" % [actor, item.display_name if item != null else str(event.get("item_id", "")), int(event.get("amount", 0)), DescriptionTemplate.durability_amount(int(event.get("durability_after", 0)), int(event.get("durability_max", 0)))]
		"block":
			return "    %s: %s (защита %d, следующий удар +%d%%)" % [actor,
				ability_name(str(event.get("ability_id", ""))),
				int(event.get("armor", 0)), int(event.get("damage_bonus_percent", 0))]
		"item_used":
			var item := ItemCatalog.get_item(str(event.get("item_id", "")))
			return "    %s: %s · %s" % [actor, item.display_name if item != null else str(event.get("item_id", "")), str(event.get("message", ""))]
		"heal":
			return "    %s: %s, +%d HP (%d/%d)" % [actor,
				ability_name(str(event.get("ability_id", ""))), int(event.get("healed", 0)),
				int(event.get("hp_after", 0)), int(event.get("hp_max", 0))]
		"hp_limit_changed":
			return "    %s: предел здоровья %d/%d HP" % [target,
				int(event.get("hp_after", 0)), int(event.get("hp_max", 0))]
		"status_tick":
			var source: String = str(event.get("status_id", ""))
			var label: String = "Кровотечение" if source == "bleeding" else ("Горение" if source == "luma_burning" else source)
			return "    %s: %s −%d HP (%d/%d)" % [actor, label,
				int(event.get("damage", 0)), int(event.get("hp_after", 0)), int(event.get("hp_max", 0))]
		"failed":
			return "    %s: %s не сработал (%s)" % [actor,
				ability_name(str(event.get("ability_id", ""))), str(event.get("reason", "недоступно"))]
		"status_applied":
			return "    %s: %s → %s, эффект %s" % [actor,
				ability_name(str(event.get("ability_id", ""))), target,
				str(event.get("status_id", ""))]
		"status_removed":
			return "    %s: %s, снят эффект %s" % [actor,
				ability_name(str(event.get("ability_id", ""))), str(event.get("status_id", ""))]
		"resource_spent":
			return "    %s: расход %s −%d (осталось %d)" % [actor,
				str(event.get("resource_id", "")), int(event.get("amount", 0)),
				int(event.get("remaining", 0))]
		"block_expired":
			return "    %s: блок завершён" % actor
		"turn_skipped":
			return "    %s: пропуск хода" % actor
		"energy_restored":
			return "    %s: Энергия +%d (%d)" % [target,
				int(event.get("amount", 0)), int(event.get("remaining", 0))]
		"energy_drained":
			return "    %s → %s: высасывание %d Энергии" % [actor, target, int(event.get("amount", 0))]
		"health_spent":
			return "    %s: цена способности −%d HP (%d/%d)" % [actor,
				int(event.get("damage", 0)), int(event.get("hp_after", 0)), int(event.get("hp_max", 0))]
		"energy_barrier":
			return "    %s: барьер %d HP для %s" % [actor, int(event.get("amount", 0)), target]
		"delayed_attack_prepared":
			return "    %s: отложенный удар по %s" % [actor, target]
		"resonance_applied":
			return "    %s: Печать резонанса на %s" % [actor, target]
		"wait":
			return "    %s: пропуск действия" % actor
	return ""
