class_name BattleActiveHeroCard
extends PanelContainer

const NORMAL_VALUE_COLOR: Color = Color("#ead3a5")
const BUFF_VALUE_COLOR: Color = Color("#8fc79a")
const DEBUFF_VALUE_COLOR: Color = Color("#cf8573")
const MUTED_TEXT_COLOR: Color = Color("#c5b28d")
const TITLE_COLOR: Color = Color("#f4e4c2")
const POSITIVE_BG: Color = Color(0.12, 0.22, 0.17, 0.88)
const NEGATIVE_BG: Color = Color(0.27, 0.15, 0.14, 0.88)
const NEUTRAL_BG: Color = Color(0.13, 0.16, 0.21, 0.88)
const LEFT_ZONE_TINT: Color = Color(0.30, 0.56, 0.72, 0.72)
const CENTER_ZONE_TINT: Color = Color(0.74, 0.61, 0.33, 0.72)
const RIGHT_ZONE_TINT: Color = Color(0.63, 0.39, 0.33, 0.72)
const ZONE_GAP: float = 12.0
const MIN_ZONE_WIDTH: float = 188.0
const LAYOUT_TWO_COLUMNS_WIDTH: float = 860.0
const LAYOUT_ONE_COLUMN_WIDTH: float = 560.0
const DEFAULT_SUBTITLE: String = "Боевые данные появятся здесь"
const STAT_ICON_KEYS := {
	"melee_attack": "attack",
	"ranged_attack": "attack",
	"strength": "strength",
	"agility": "agility",
	"defense": "defense",
	"dodge_percent": "evasion",
	"accuracy_percent": "accuracy",
	"block_armor": "defense"
}

@onready var _zones: HFlowContainer = %Zones
@onready var _left_zone: PanelContainer = %LeftZone
@onready var _center_zone: PanelContainer = %CenterZone
@onready var _right_zone: PanelContainer = %RightZone
@onready var _portrait: TextureRect = %Portrait
@onready var _name: Label = %HeroName
@onready var _subtitle: Label = %HeroSubtitle
@onready var _resource_bars: VBoxContainer = %ResourceBars
@onready var _stats_flow: HFlowContainer = %StatsFlow
@onready var _state_list: VBoxContainer = %StateList
@onready var _positive_title: Label = %PositiveEffectsTitle
@onready var _positive_effects: HFlowContainer = %PositiveEffects
@onready var _negative_title: Label = %NegativeEffectsTitle
@onready var _negative_effects: HFlowContainer = %NegativeEffects
@onready var _no_effects_label: Label = %NoEffectsLabel
@onready var _portrait_holder: Control = %PortraitHolder

var _health_bar: BattleResourceBar
var _energy_bar: BattleResourceBar


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_root_style()
	_apply_zone_style(_left_zone, LEFT_ZONE_TINT)
	_apply_zone_style(_center_zone, CENTER_ZONE_TINT)
	_apply_zone_style(_right_zone, RIGHT_ZONE_TINT)
	_build_resource_bars()
	for label in [_name, _subtitle, _positive_title, _negative_title]:
		label.clip_text = true
	_name.add_theme_color_override("font_color", TITLE_COLOR)
	_subtitle.add_theme_color_override("font_color", MUTED_TEXT_COLOR)
	for label in [_positive_title, _negative_title]:
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", MUTED_TEXT_COLOR)
	resized.connect(_adapt_layout)
	clear()
	call_deferred("_adapt_layout")


func clear() -> void:
	_portrait.texture = null
	_name.text = "Нет активного героя"
	_subtitle.text = DEFAULT_SUBTITLE
	_health_bar.set_caption("HP —")
	_health_bar.set_fraction(0.0)
	_reset_bar_caption_color(_health_bar)
	_energy_bar.hide()
	_clear_children(_stats_flow)
	_clear_children(_state_list)
	_clear_children(_positive_effects)
	_clear_children(_negative_effects)
	_positive_title.hide()
	_negative_title.hide()
	_no_effects_label.text = "Нет активных эффектов"
	_no_effects_label.show()


func show_actor(actor: BattleParticipant, hero: HeroState, baseline: Dictionary = {}, state: Dictionary = {}) -> void:
	if actor == null:
		clear()
		return
	_portrait.texture = hero.definition.portrait if hero != null and hero.definition != null else null
	_name.text = hero.definition.display_name if hero != null and hero.definition != null else actor.participant_id
	_subtitle.text = _subtitle_for(actor, state)
	_health_bar.configure(BattleResourceBar.Kind.HERO_HEALTH)
	_health_bar.set_amount(actor.health, actor.max_health)
	_set_bar_caption_color(_health_bar, _comparison_color("health", actor.health, baseline))
	var show_energy: bool = actor.energy_enabled and actor.max_energy > 0
	_energy_bar.visible = show_energy
	if show_energy:
		_energy_bar.configure(BattleResourceBar.Kind.HERO_ENERGY)
		_energy_bar.set_amount(actor.current_energy(), actor.max_energy, "Эн. ")
		_set_bar_caption_color(_energy_bar, _comparison_color("energy", actor.current_energy(), baseline))
	_clear_children(_stats_flow)
	for stat in _stat_entries(actor):
		_stats_flow.add_child(_make_stat_cell(stat, baseline))
	_clear_children(_state_list)
	for row in _state_entries(actor, state):
		_state_list.add_child(_make_info_row(str(row.get("label", "")), str(row.get("value", ""))))
	_populate_effects(actor)
	_adapt_layout()


func _build_resource_bars() -> void:
	_health_bar = BattleResourceBar.new()
	_resource_bars.add_child(_health_bar)
	_energy_bar = BattleResourceBar.new()
	_resource_bars.add_child(_energy_bar)


func _apply_root_style() -> void:
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel", empty)


func _apply_zone_style(zone: PanelContainer, border: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.08, 0.72)
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 12.0
	style.content_margin_top = 10.0
	style.content_margin_right = 12.0
	style.content_margin_bottom = 10.0
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 4
	zone.add_theme_stylebox_override("panel", style)


func _adapt_layout() -> void:
	var available: float = maxf(size.x - 36.0, 220.0)
	var columns: int = 3
	if available < LAYOUT_ONE_COLUMN_WIDTH:
		columns = 1
	elif available < LAYOUT_TWO_COLUMNS_WIDTH:
		columns = 2
	var zone_width: float = maxf((available - ZONE_GAP * float(columns - 1)) / float(columns), MIN_ZONE_WIDTH)
	for zone in [_left_zone, _center_zone, _right_zone]:
		zone.custom_minimum_size.x = zone_width
	var portrait_side: float = 110.0 if columns >= 3 else (96.0 if columns == 2 else 84.0)
	_portrait_holder.custom_minimum_size = Vector2(portrait_side, portrait_side)
	_portrait.custom_minimum_size = Vector2(portrait_side - 18.0, portrait_side - 18.0)
	var bar_width: float = clampf(zone_width - 24.0, 168.0, 360.0)
	_health_bar.fit(bar_width, 14, 40.0)
	_energy_bar.fit(bar_width, 14, 40.0)


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _stat_entries(actor: BattleParticipant) -> Array[Dictionary]:
	var values: Dictionary = CharacterStats.participant_values(actor)
	var entries: Array[Dictionary] = []
	var weapon: ItemDefinition = actor.serviceable_weapon_with_grip()
	if weapon != null and weapon.weapon_kind == ItemDefinition.WeaponKind.RANGED:
		entries.append({"id": "ranged_attack", "label": "Дальний урон", "value": int(values.get("ranged_attack", 0)), "suffix": ""})
	else:
		entries.append({"id": "melee_attack", "label": "Ближний урон", "value": int(values.get("melee_attack", 0)), "suffix": ""})
	entries.append({"id": "strength", "label": "Сила", "value": int(values.get("strength", 0)), "suffix": ""})
	entries.append({"id": "agility", "label": "Ловкость", "value": int(values.get("agility", 0)), "suffix": ""})
	entries.append({"id": "defense", "label": "Броня", "value": int(values.get("defense", 0)), "suffix": ""})
	entries.append({"id": "dodge_percent", "label": "Уклонение", "value": int(values.get("dodge_percent", 0)), "suffix": "%"})
	entries.append({"id": "accuracy_percent", "label": "Меткость", "value": int(values.get("accuracy_percent", 0)), "suffix": "%"})
	if actor.block_armor > 0 or actor.has_serviceable_shield():
		entries.append({"id": "block_armor", "label": "Блок", "value": actor.block_armor, "suffix": ""})
	return entries


func _make_stat_cell(stat: Dictionary, baseline: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(158.0, 42.0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.10, 0.14, 0.84)
	style.border_color = Color(0.37, 0.30, 0.20, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 9.0
	style.content_margin_top = 6.0
	style.content_margin_right = 9.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var icon: TextureRect = StatIconCatalog.add_icon(row, str(STAT_ICON_KEYS.get(stat["id"], "attack")), 18.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_col)
	var name := Label.new()
	name.text = str(stat.get("label", stat.get("id", "")))
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.add_theme_color_override("font_color", MUTED_TEXT_COLOR)
	name.add_theme_font_size_override("font_size", 11)
	text_col.add_child(name)
	var value := Label.new()
	value.text = "%s%s" % [str(stat.get("value", 0)), str(stat.get("suffix", ""))]
	value.add_theme_color_override("font_color", _comparison_color(str(stat.get("id", "")), int(stat.get("value", 0)), baseline))
	value.add_theme_font_size_override("font_size", 15)
	text_col.add_child(value)
	return panel


func _state_entries(actor: BattleParticipant, state: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	entries.append({"label": "Состояние", "value": _state_caption(actor, state)})
	if actor.block_armor > 0:
		entries.append({"label": "Активный блок", "value": str(actor.block_armor)})
	var next_action: String = _next_action_name(actor)
	if not next_action.is_empty():
		entries.append({"label": "Следующее действие", "value": next_action})
	var weapon: ItemDefinition = actor.serviceable_weapon_with_grip()
	if weapon != null:
		entries.append({"label": "Оружие", "value": weapon.display_name})
	var shield: ItemDefinition = ItemCatalog.get_item(actor.equipped_shield_id)
	if actor.has_serviceable_shield() and shield != null:
		entries.append({"label": "Щит", "value": shield.display_name})
	var durability: String = actor.compact_durability_text()
	if not durability.is_empty():
		entries.append({"label": "Прочность", "value": durability})
	return entries


func _state_caption(actor: BattleParticipant, state: Dictionary) -> String:
	if not actor.is_alive():
		return "Пал"
	if bool(state.get("battle_over", false)):
		return "Бой завершён"
	if bool(state.get("current_turn", false)):
		return "Ход героя"
	if bool(state.get("action_blocked", false)):
		return "Действие заблокировано"
	if bool(state.get("selected", false)):
		return "Выбран"
	return "Ожидает хода"


func _subtitle_for(actor: BattleParticipant, state: Dictionary) -> String:
	if not actor.is_alive():
		return "Герой выведен из боя"
	if bool(state.get("battle_over", false)):
		return "Итоги боя"
	if bool(state.get("current_turn", false)):
		return "Сейчас принимает решение"
	if bool(state.get("selected", false)):
		return "Открыта карточка бойца"
	return "Ожидает своей очереди"


func _next_action_name(actor: BattleParticipant) -> String:
	if actor == null or actor.action_cursor < 0 or actor.action_cursor >= actor.action_chain.size():
		return ""
	var ability: AbilityDefinition = AbilityCatalog.get_ability(actor.action_chain[actor.action_cursor])
	return ability.display_name if ability != null else ""


func _populate_effects(actor: BattleParticipant) -> void:
	_clear_children(_positive_effects)
	_clear_children(_negative_effects)
	var positive: Array[Dictionary] = []
	var negative: Array[Dictionary] = []
	for status_id in actor.statuses.keys():
		var status: Dictionary = actor.statuses[status_id]
		var entry := {
			"text": _status_summary(status_id, status),
			"tooltip": BattleStatusRules.describe(status),
			"kind": _status_polarity(status)
		}
		if int(entry["kind"]) < 0:
			negative.append(entry)
		else:
			positive.append(entry)
	if int(actor.effects.get("strength_phases", 0)) > 0 and int(actor.effects.get("strength_bonus", 0)) != 0:
		positive.append({"text": "Сила %+d · %d ф." % [int(actor.effects.get("strength_bonus", 0)), int(actor.effects.get("strength_phases", 0))], "tooltip": "Временный бонус Силы", "kind": 1})
	if int(actor.effects.get("vitality_phases", 0)) > 0 and int(actor.effects.get("vitality_percent", 0)) != 0:
		positive.append({"text": "Живучесть +%d%% · %d ф." % [int(actor.effects.get("vitality_percent", 0)), int(actor.effects.get("vitality_phases", 0))], "tooltip": "Временный бонус к запасу здоровья", "kind": 1})
	if actor.energy_barrier_hp > 0:
		positive.append({"text": "Барьер %d" % actor.energy_barrier_hp, "tooltip": "Поглощает входящий урон", "kind": 1})
	if actor.energy_meditation_pending > 0:
		positive.append({"text": "Медитация %d" % actor.energy_meditation_pending, "tooltip": "Энергия восстановится в конце фазы", "kind": 1})
	_positive_title.visible = not positive.is_empty()
	_negative_title.visible = not negative.is_empty()
	for entry in positive:
		_positive_effects.add_child(_make_effect_chip(str(entry.get("text", "")), 1, str(entry.get("tooltip", ""))))
	for entry in negative:
		_negative_effects.add_child(_make_effect_chip(str(entry.get("text", "")), -1, str(entry.get("tooltip", ""))))
	_no_effects_label.visible = positive.is_empty() and negative.is_empty()


func _status_summary(status_id: String, status: Dictionary) -> String:
	var label: String = str(status.get("label", status_id))
	var stacks: int = maxi(int(status.get("stacks", 1)), 1)
	if stacks > 1:
		label += " ×%d" % stacks
	var turns: String = _status_turns(status)
	if not turns.is_empty():
		label += " · " + turns
	return label


func _status_turns(status: Dictionary) -> String:
	var instances: Array = status.get("instance_ticks", [])
	if not instances.is_empty():
		var turns: Array[String] = []
		for instance in instances:
			turns.append(str(int((instance as Dictionary).get("ticks", 0))))
		return "/".join(turns) + " ф."
	var remaining: int = int(status.get("ticks", 0))
	if remaining > 0:
		return "%d ф." % remaining
	return ""


func _status_polarity(status: Dictionary) -> int:
	var score: int = 0
	if bool(status.get("immobilizes", false)):
		score -= 2
	if int(status.get("tick_damage", 0)) > 0:
		score -= 2
	if int(status.get("max_health_reduction_percent", 0)) > 0:
		score -= 2
	if int(status.get("next_block_penalty", 0)) > 0:
		score -= 1
	if int(status.get("armor_penalty", 0)) > 0:
		score -= 1
	var modifier: int = int(status.get("modifier", 0))
	if modifier > 0:
		score += 1
	elif modifier < 0:
		score -= 1
	if int(status.get("incoming_damage_reduction_percent", 0)) > 0:
		score += 1
	if float(status.get("counter_damage_multiplier", 0.0)) > 0.0:
		score += 1
	return -1 if score < 0 else 1


func _make_info_row(label_text: String, value_text: String) -> Control:
	var row := VBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 1)
	var label := Label.new()
	label.text = label_text
	label.add_theme_color_override("font_color", MUTED_TEXT_COLOR)
	label.add_theme_font_size_override("font_size", 11)
	row.add_child(label)
	var value := Label.new()
	value.text = value_text
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.add_theme_color_override("font_color", TITLE_COLOR)
	value.add_theme_font_size_override("font_size", 13)
	row.add_child(value)
	return row


func _make_effect_chip(text: String, polarity: int, tooltip: String = "") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = POSITIVE_BG if polarity > 0 else NEGATIVE_BG if polarity < 0 else NEUTRAL_BG
	style.border_color = Color(1.0, 1.0, 1.0, 0.08)
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 8.0
	style.content_margin_top = 4.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", style)
	panel.tooltip_text = tooltip
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("#f2e3c2"))
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return panel


func _comparison_color(key: String, current: int, baseline: Dictionary) -> Color:
	if not baseline.has(key):
		return NORMAL_VALUE_COLOR
	var previous: int = int(baseline.get(key, current))
	if current > previous:
		return BUFF_VALUE_COLOR
	if current < previous:
		return DEBUFF_VALUE_COLOR
	return NORMAL_VALUE_COLOR


func _set_bar_caption_color(bar: BattleResourceBar, color: Color) -> void:
	var caption := _bar_caption(bar)
	if caption != null:
		caption.add_theme_color_override("font_color", color)


func _reset_bar_caption_color(bar: BattleResourceBar) -> void:
	_set_bar_caption_color(bar, NORMAL_VALUE_COLOR)


func _bar_caption(bar: BattleResourceBar) -> Label:
	for child in bar.get_children():
		if child is Label:
			return child as Label
	return null
