class_name BattleAttackIcons
extends HFlowContainer

const ICON_SCENE: PackedScene = preload("res://scenes/ui/common/ability_icon.tscn")
var _actor: BattleParticipant
var _ability_ids: Array[String] = []
var _width: float = 150.0


func _ready() -> void:
	name = "EnemyAttackIcons"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = FlowContainer.ALIGNMENT_CENTER
	add_theme_constant_override("h_separation", 3)
	add_theme_constant_override("v_separation", 2)
	hide()


func configure(actor: BattleParticipant) -> void:
	var ids: Array[String] = []
	if actor != null and actor.team_id == "enemies":
		for id in AbilityCatalog.known_ability_ids(actor):
			var ability := AbilityCatalog.get_ability(id)
			if ability != null and not ability.passive:
				ids.append(id)
	visible = not ids.is_empty()
	if actor == _actor and ids == _ability_ids:
		for index in get_child_count():
			var icon := get_child(index) as AbilityIcon
			icon.tooltip_text = BattleAbilityTooltip.describe(AbilityCatalog.get_ability(ids[index]), actor)
		return
	_actor = actor
	_ability_ids = ids
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for id in ids:
		var ability := AbilityCatalog.get_ability(id)
		var icon := ICON_SCENE.instantiate() as AbilityIcon
		add_child(icon)
		icon.configure_ability(ability, actor)
		icon.tooltip_text = BattleAbilityTooltip.describe(ability, actor)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
	fit(_width)


func fit(width: float) -> void:
	_width = maxf(width, 1.0)
	var side := clampf(floorf((_width - 3.0 * (get_child_count() - 1)) / maxf(get_child_count(), 1)), 14.0, 30.0)
	for child in get_children():
		(child as Control).custom_minimum_size = Vector2.ONE * side
