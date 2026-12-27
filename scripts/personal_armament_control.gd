class_name PersonalArmamentControl
extends Button

@export var selected_style: StyleBox

@onready var _rank_badge: PanelContainer = %RankBadge
@onready var _rank: Label = %RankValue
@onready var _normal_style: StyleBox = get_theme_stylebox("normal")

var _style_margins: Dictionary = {}
var _has_single_rank := false


func _ready() -> void:
	for style_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		_remember_margins(get_theme_stylebox(style_name))
	_remember_margins(selected_style)
	set_selected(false)
	configure(null)


func _remember_margins(style: StyleBox) -> void:
	if style == null or _style_margins.has(style):
		return
	var margins := PackedFloat32Array()
	for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		margins.append(style.get_content_margin(edge))
	_style_margins[style] = margins


func configure(armament: PersonalArmamentState) -> void:
	var definition: PersonalArmamentDefinition = armament.definition if armament != null else null
	icon = definition.icon if definition != null else null
	var lines := PackedStringArray()
	var upgrades: Array[PersonalArmamentUpgradeDefinition] = []
	if definition != null:
		lines.append(definition.display_name)
		for upgrade in definition.allowed_upgrades:
			if upgrade == null:
				continue
			upgrades.append(upgrade)
			var level := int(armament.upgrade_levels.get(upgrade.upgrade_id, 0))
			lines.append("%s · %s" % [upgrade.display_name, DescriptionTemplate.upgrade_stage(level, upgrade.level_limit(), level)])
	_has_single_rank = upgrades.size() == 1
	_rank.text = DescriptionTemplate.upgrade_rank(int(armament.upgrade_levels.get(upgrades[0].upgrade_id, 0))) if _has_single_rank else ""
	_refresh_rank_visibility()
	tooltip_text = "\n".join(lines)
	accessibility_name = tooltip_text
	disabled = definition == null
	visible = definition != null


func _refresh_rank_visibility() -> void:
	var required := _rank_badge.get_combined_minimum_size()
	_rank_badge.visible = _has_single_rank and size.x >= maxf(required.x, _rank_badge.size.x) and size.y >= maxf(required.y, _rank_badge.size.y)


func set_control_size(side: float) -> void:
	for style: StyleBox in _style_margins:
		var margins: PackedFloat32Array = _style_margins[style]
		for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			style.set_content_margin(edge, minf(margins[edge], side * 0.1))
	custom_minimum_size = Vector2(side, side)
	size = Vector2(side, side)
	_refresh_rank_visibility()


func set_selected(value: bool) -> void:
	add_theme_stylebox_override("normal", selected_style if value and selected_style != null else _normal_style)
