class_name BattleActiveHeroCard
extends HBoxContainer

signal stat_info_requested(content: String)

const MIN_PORTRAIT_WIDTH: float = 48.0
const STAT_BUTTON_SCENE = preload("res://scenes/ui/battle/components/battle_stat_button.tscn")
const NORMAL_VALUE_COLOR: Color = Color("#ead3a5")
const BUFF_VALUE_COLOR: Color = Color("#8fc79a")
const DEBUFF_VALUE_COLOR: Color = Color("#cf8573")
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

@onready var _portrait: TextureRect = %Portrait
@onready var _stats_grid: GridContainer = %StatsGrid
@onready var preferred_portrait_size: Vector2 = _portrait.custom_minimum_size


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear()


func clear() -> void:
	_portrait.texture = null
	_portrait.tooltip_text = ""
	_clear_stats()


func show_actor(actor: BattleParticipant, hero: HeroState, baseline: Dictionary = {}) -> void:
	if actor == null:
		clear()
		return
	show_participant(actor, hero.definition.portrait if hero != null and hero.definition != null else null, hero.definition.display_name if hero != null and hero.definition != null else actor.participant_id, baseline)


func show_participant(actor: BattleParticipant, texture: Texture2D, caption: String, baseline: Dictionary = {}) -> void:
	if actor == null:
		clear()
		return
	_portrait.texture = texture
	_portrait.tooltip_text = caption
	_clear_stats()
	for stat in _stat_entries(actor):
		_stats_grid.add_child(_make_stat_button(stat, baseline))


func minimum_width_without_portrait() -> float:
	return _stats_grid.get_combined_minimum_size().x + get_theme_constant("separation")


func fit_portrait_width(width: float) -> void:
	var scale_factor := clampf(width / preferred_portrait_size.x, MIN_PORTRAIT_WIDTH / preferred_portrait_size.x, 1.0)
	_portrait.custom_minimum_size = preferred_portrait_size * scale_factor


func reserve_stat_space() -> void:
	var sample := STAT_BUTTON_SCENE.instantiate() as Button
	var stat_button_size := sample.custom_minimum_size
	sample.free()
	var columns := _stats_grid.columns
	var rows := ceili(float(STAT_ICON_KEYS.size() - 2) / columns)
	_stats_grid.custom_minimum_size = Vector2(
		stat_button_size.x * columns + _stats_grid.get_theme_constant("h_separation") * (columns - 1),
		stat_button_size.y * rows + _stats_grid.get_theme_constant("v_separation") * (rows - 1))


func mirror_portrait() -> void:
	move_child(_portrait, get_child_count() - 1)


func _clear_stats() -> void:
	for child in _stats_grid.get_children():
		_stats_grid.remove_child(child)
		child.queue_free()


func _stat_entries(actor: BattleParticipant) -> Array[Dictionary]:
	var values: Dictionary = CharacterStats.participant_values(actor)
	var entries: Array[Dictionary] = []
	var attack_key := str(values["preferred_attack"])
	entries.append({"id": attack_key, "label": CharacterStats.COMPARISON_LABELS[attack_key], "value": CharacterStats.attack_range(values), "suffix": ""})
	entries.append({"id": "strength", "label": "Сила", "value": int(values.get("strength", 0)), "suffix": ""})
	entries.append({"id": "agility", "label": "Ловкость", "value": int(values.get("agility", 0)), "suffix": ""})
	entries.append({"id": "defense", "label": "Броня", "value": int(values.get("defense", 0)), "suffix": ""})
	entries.append({"id": "dodge_percent", "label": "Уклонение", "value": int(values.get("dodge_percent", 0)), "suffix": "%"})
	entries.append({"id": "accuracy_percent", "label": "Меткость", "value": int(values.get("accuracy_percent", 0)), "suffix": "%"})
	if actor.block_armor > 0:
		entries.append({"id": "block_armor", "label": "Блок", "value": actor.block_armor, "suffix": ""})
	return entries


func _make_stat_button(stat: Dictionary, baseline: Dictionary) -> Button:
	var button := STAT_BUTTON_SCENE.instantiate() as Button
	button.icon = StatIconCatalog.icon(str(STAT_ICON_KEYS.get(stat["id"], "attack")))
	button.text = "%s%s" % [DescriptionTemplate.number(stat.get("value", 0)), str(stat.get("suffix", ""))]
	button.tooltip_text = _stat_tooltip(stat)
	button.add_theme_color_override("font_color", _comparison_color(str(stat.get("id", "")), stat.get("value", 0), baseline))
	button.pressed.connect(_on_stat_pressed.bind(button))
	return button


func _on_stat_pressed(button: Button) -> void:
	stat_info_requested.emit(button.tooltip_text)


func _stat_tooltip(stat: Dictionary) -> String:
	var label: String = str(stat.get("label", ""))
	var amount: String = "%s%s" % [DescriptionTemplate.number(stat.get("value", 0)), str(stat.get("suffix", ""))]
	var detail: String = ""
	match str(stat.get("id", "")):
		"strength":
			detail = BattleAttributeTooltip.strength_description()
		"agility":
			detail = BattleAttributeTooltip.agility_description()
		"accuracy_percent":
			detail = BattleAttributeTooltip.accuracy_description()
		"dodge_percent":
			detail = "Собственное уклонение без учёта меткости противника"
		"block_armor":
			detail = "Защита действующего блока"
	return "%s\n%s" % [label, amount + ("\n" + detail if not detail.is_empty() else "")]


func _comparison_color(key: String, current: Variant, baseline: Dictionary) -> Color:
	if not baseline.has(key):
		return NORMAL_VALUE_COLOR
	if current is DamageRange:
		var previous_range := CharacterStats.attack_range(baseline, key)
		if current.minimum >= previous_range.minimum and current.maximum >= previous_range.maximum and (current.minimum > previous_range.minimum or current.maximum > previous_range.maximum):
			return BUFF_VALUE_COLOR
		if current.minimum <= previous_range.minimum and current.maximum <= previous_range.maximum and (current.minimum < previous_range.minimum or current.maximum < previous_range.maximum):
			return DEBUFF_VALUE_COLOR
		return NORMAL_VALUE_COLOR
	var previous: int = int(baseline.get(key, current))
	if current > previous:
		return BUFF_VALUE_COLOR
	if current < previous:
		return DEBUFF_VALUE_COLOR
	return NORMAL_VALUE_COLOR
