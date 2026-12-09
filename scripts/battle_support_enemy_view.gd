class_name BattleSupportEnemyView
extends PanelContainer

signal info_requested(content: String)

const PORTRAIT_SIZE: Vector2 = Vector2(112.0, 120.0)
const SLOT_SIZE: Vector2 = Vector2(40.0, 40.0)
const ABILITY_ICON_SCENE: PackedScene = preload("res://scenes/ability_icon.tscn")
const SLOT_SEPARATION: int = 3
const CONTENT_MARGIN: int = 10
const CONTENT_SEPARATION: int = 7
const ROW_SEPARATION: int = 14
const STAT_SEPARATION: int = 5
const STAT_ICON_SIZE: Vector2 = Vector2(24.0, 24.0)
const PRECISION_SEPARATION: int = 5
const NAME_FONT_SIZE: int = 18
const STAT_FONT_SIZE: int = 13
const PRECISION_FONT_SIZE: int = 12
const ATTACK_FONT_SIZE: int = 18
const MUTED_COLOR: Color = Color("#8d9ba9")
const STAT_COLOR: Color = Color(0.91, 0.76, 0.53, 1.0)
const DODGE_COLOR: Color = Color(0.52, 0.89, 0.76, 1.0)
const DEFENSE_IDLE_COLOR: Color = Color(0.55, 0.60, 0.67, 0.65)
const HEALTH_METER_SCENE: PackedScene = preload("res://scenes/health_meter.tscn")
const ATTACK_ICON: Texture2D = preload("res://assets/icons/stats/24x24/attack.png")
const DEFENSE_ICON: Texture2D = preload("res://assets/icons/stats/24x24/defense.png")

var _margin: MarginContainer
var _portrait: TextureRect
var _name: Label
var _energy: Label
var _energy_bar: BattleResourceBar
var _attack_icons: BattleAttackIcons
var _durability: Label
var _health: HealthMeter
var _attack: Label
var _strength: Label
var _agility: Label
var _defense: Label
var _defense_icon: TextureRect
var _dodge: Label
var _accuracy: Label
var _slots: HBoxContainer
var _revealed: Dictionary = {}
var _played: Dictionary = {}
var _participant: BattleParticipant


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size.x = 202.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	_margin = margin
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, CONTENT_MARGIN)
	add_child(margin)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(row)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = PORTRAIT_SIZE
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_portrait)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	row.add_child(column)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
	column.add_child(_name)
	BattleResourceBar.style_name(_name)
	_health = HEALTH_METER_SCENE.instantiate() as HealthMeter
	column.add_child(_health)
	_health.set_heart_visible(false)
	_health.set_battle_style(BattleResourceBar.Kind.MONSTER_HEALTH)
	_energy_bar = BattleResourceBar.new()
	column.add_child(_energy_bar)
	_energy_bar.hide()
	_energy = Label.new()
	_energy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_energy.add_theme_color_override("font_color", Color("#66c9e8"))
	column.add_child(_energy)
	_durability = Label.new()
	_durability.name = "Durability"
	_durability.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_durability.clip_text = true
	_durability.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(_durability)
	_durability.hide()
	_health.get_node("HealthColumn/HealthBar").custom_minimum_size.x = 0.0
	var stats := HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", STAT_SEPARATION)
	column.add_child(stats)
	stats.hide()
	_add_icon(stats, ATTACK_ICON)
	_attack = _add_label(stats, ATTACK_FONT_SIZE)
	_add_icon(stats, StatIconCatalog.icon("strength"))
	_strength = _add_label(stats, STAT_FONT_SIZE, STAT_COLOR)
	_add_icon(stats, StatIconCatalog.icon("agility"))
	_agility = _add_label(stats, STAT_FONT_SIZE, STAT_COLOR)
	_strength.tooltip_text = BattleAttributeTooltip.strength_description()
	_agility.tooltip_text = BattleAttributeTooltip.agility_description()
	_defense_icon = _add_icon(stats, DEFENSE_ICON)
	_defense = _add_label(stats, ATTACK_FONT_SIZE)
	var precision := HBoxContainer.new()
	precision.alignment = BoxContainer.ALIGNMENT_CENTER
	precision.add_theme_constant_override("separation", PRECISION_SEPARATION)
	column.add_child(precision)
	precision.hide()
	_add_icon(precision, StatIconCatalog.icon("evasion"))
	_dodge = _add_label(precision, PRECISION_FONT_SIZE, DODGE_COLOR)
	_add_icon(precision, StatIconCatalog.icon("accuracy"))
	_accuracy = _add_label(precision, PRECISION_FONT_SIZE, STAT_COLOR)
	_accuracy.tooltip_text = BattleAttributeTooltip.accuracy_description()
	_slots = HBoxContainer.new()
	_slots.alignment = BoxContainer.ALIGNMENT_CENTER
	_slots.add_theme_constant_override("separation", SLOT_SEPARATION)
	column.add_child(_slots)
	_attack_icons = BattleAttackIcons.new()
	column.add_child(_attack_icons)


func _add_label(parent: Container, font_size: int, tint: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


func _add_icon(parent: Container, texture: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = STAT_ICON_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


func fit_card(font_size: int, width: float = 150.0, height_limit: float = 52.0) -> void:
	_health.fit_battle_style(width, font_size, height_limit)
	_energy_bar.fit(width, font_size, height_limit)
	_attack_icons.fit(width)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_margin.add_theme_constant_override(side, 4)
	for label in [_name, _energy, _durability]:
		label.clip_text = true
		label.add_theme_font_size_override("font_size", font_size)
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_health.get_node("HeartIcon").hide()
	_health.get_node("HealthColumn/HealthCaption/HealthTitle").hide()
	var value: Label = _health.get_node("HealthColumn/HealthCaption/HealthValue")
	value.add_theme_font_size_override("font_size", font_size)
	value.clip_text = true
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func set_energy_text(value: String, amount: int = -1) -> void:
	_energy.text = BattleResourceBar.extra_energy_caption(_participant, value)
	_energy.visible = not _energy.text.is_empty()
	if _participant != null:
		_energy_bar.update_energy(_participant, _participant.current_energy() if amount < 0 else amount)
	_attack_icons.configure(_participant)


func set_hud_rank(definition: MonsterDefinition) -> void:
	_health.set_battle_style(BattleResourceBar.health_kind(_participant, definition))


func portrait_node() -> TextureRect:
	return _portrait


func configure(participant: BattleParticipant, portrait: Texture2D, display_name: String, flip_h: bool = false) -> void:
	_participant = participant
	visible = participant != null
	if participant == null:
		_attack_icons.configure(null)
		_energy_bar.hide()
		return
	set_hud_rank(null)
	_name.text = display_name
	_portrait.texture = portrait
	_portrait.flip_h = flip_h
	_revealed.clear()
	_played.clear()
	_refresh_slots()
	refresh_health(participant)
	refresh_stats(participant)
	highlight_cursor(participant.action_cursor)


func refresh_health(participant: BattleParticipant) -> void:
	if participant == null:
		return
	_health.set_health(participant.health, participant.max_health)
	_portrait.modulate = Color.WHITE if participant.is_alive() else MUTED_COLOR


func set_health(health: int, maximum: int) -> void:
	_health.set_health(health, maximum, true)


func refresh_stats(participant: BattleParticipant) -> void:
	if participant == null:
		return
	set_energy_text(participant.energy_display_text())
	_durability.text = participant.compact_durability_text()
	_durability.visible = not _durability.text.is_empty()
	_durability.tooltip_text = "\n".join(participant.durability_details())
	_durability.add_theme_color_override("font_color", Color("#ef8a81") if participant.has_broken_equipment() else Color("#d9bc86"))
	_attack.text = str(participant.melee_attack())
	_strength.text = "%d" % participant.effective_strength()
	_agility.text = "%d" % participant.effective_agility()
	set_block(participant.block_armor)
	_dodge.text = "%d%%" % participant.dodge_percent()
	_accuracy.text = "%d%%" % (BattleParticipant.PERCENT_SCALE + participant.accuracy_percent())


func attach_durability_info(overlay: TouchInfoOverlay) -> void:
	overlay.attach_tap(_durability, func() -> String: return "Прочность\n" + _durability.tooltip_text if _durability.visible and is_visible_in_tree() else "", true)


func set_block(amount: int) -> void:
	var armor: int = _participant.effective_defense() if _participant != null else 0
	_defense.text = "%d / %d" % [armor, amount] if amount > 0 else str(armor)
	_defense.tooltip_text = "Броня: %d\nАктивный блок: %d" % [armor, amount]
	_defense_icon.modulate = Color.WHITE if armor > 0 or amount > 0 else DEFENSE_IDLE_COLOR


func set_precision(dodge: int, accuracy: int) -> void:
	_dodge.text = "%d%%" % dodge
	_accuracy.text = "%d%%" % (BattleParticipant.PERCENT_SCALE + accuracy)


func reveal(index: int, ability_id: String) -> void:
	if _participant == null or index < 0 or index >= _participant.action_chain.size():
		return
	_revealed[index] = ability_id
	_played[index] = true
	_render_slot(index)


func reveal_all() -> void:
	if _participant == null:
		return
	for index in range(_participant.action_chain.size()):
		_revealed[index] = _participant.action_chain[index]
		_render_slot(index)


func reset_played() -> void:
	_played.clear()
	for index in range(_slots.get_child_count()):
		_render_slot(index)


func hide_action_slots() -> void:
	_slots.hide()


func set_chain(participant: BattleParticipant) -> void:
	_participant = participant
	_revealed.clear()
	_played.clear()
	_refresh_slots()
	highlight_cursor(_participant.action_cursor if _participant != null else -1)


func _refresh_slots() -> void:
	for child in _slots.get_children():
		_slots.remove_child(child)
		child.queue_free()
	if _participant == null:
		return
	var count: int = _participant.action_chain.size()
	for index in range(count):
		var button := Button.new()
		button.custom_minimum_size = SLOT_SIZE
		button.disabled = true
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		_slots.add_child(button)
		var icon: AbilityIcon = ABILITY_ICON_SCENE.instantiate() as AbilityIcon
		icon.name = "AbilityIcon"
		button.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 3.0
		icon.offset_top = 3.0
		icon.offset_right = -3.0
		icon.offset_bottom = -3.0
		var info := Button.new()
		info.name = "Info"
		info.text = "ⓘ"
		info.custom_minimum_size = Vector2(24, 24)
		info.size = info.custom_minimum_size
		info.position = Vector2(SLOT_SIZE.x - info.size.x, 0.0)
		info.focus_mode = Control.FOCUS_NONE
		info.mouse_filter = Control.MOUSE_FILTER_STOP
		info.pressed.connect(_show_slot_info.bind(index))
		button.add_child(info)
		_render_slot(index)


func _render_slot(index: int) -> void:
	var slot: Button = _slots.get_child(index) as Button
	var icon: AbilityIcon = slot.get_node("AbilityIcon") as AbilityIcon
	if _participant == null or index >= _participant.action_chain.size():
		slot.text = ""
		icon.configure(null)
		slot.tooltip_text = ""
	elif _revealed.has(index):
		var ability: AbilityDefinition = AbilityCatalog.get_ability(str(_revealed[index]))
		icon.configure_ability(ability, _participant)
		slot.text = "" if icon.visible else (ability.display_name if ability != null else "?")
		slot.tooltip_text = BattleAbilityTooltip.describe(ability, _participant, index)
	else:
		slot.text = "?"
		icon.configure(null)
		slot.tooltip_text = ""
	slot.modulate = BattleAbilitySlot.SPENT_MODULATE if _played.has(index) else Color.WHITE
	var info: Button = slot.get_node("Info") as Button
	info.visible = not slot.tooltip_text.is_empty()


func _show_slot_info(index: int) -> void:
	var slot: Button = _slots.get_child(index) as Button
	if not slot.tooltip_text.is_empty():
		info_requested.emit(slot.tooltip_text)


func highlight_cursor(index: int) -> void:
	for slot_index in range(_slots.get_child_count()):
		var slot: Button = _slots.get_child(slot_index) as Button
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#3e3220") if slot_index == index else Color("#1c2530")
		style.border_color = Color("#f7c96b") if slot_index == index else Color("#455463")
		style.set_border_width_all(2)
		style.set_corner_radius_all(5)
		slot.add_theme_stylebox_override("disabled", style)
