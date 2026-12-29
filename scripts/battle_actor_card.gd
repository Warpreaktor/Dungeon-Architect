@tool
class_name BattleActorCard
extends Control

signal info_requested(content: String)

const SLOT_SIZE: Vector2 = Vector2(40.0, 40.0)
const ABILITY_ICON_SCENE: PackedScene = preload("res://scenes/ui/common/ability_icon.tscn")
const MUTED_COLOR: Color = Color("#8d9ba9")
const DEFENSE_IDLE_COLOR: Color = Color(0.55, 0.60, 0.67, 0.65)

var actor_id: String = ""
@export var preview_profile: CombatVisualProfile:
	set(value):
		preview_profile = value
		if Engine.is_editor_hint() and is_node_ready():
			_show_preview.call_deferred()
var _portrait: TextureRect
var _energy: Label
@export var show_equipment_durability: bool = false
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
	if Engine.is_editor_hint():
		_show_preview.call_deferred()
		return
	%ActorSlot.setup_visual_nodes()
	_portrait = %ActorSlot/Figure
	_health = %ActorSlot/ResourceMeter
	_energy = %Energy
	_durability = %Durability if show_equipment_durability else null
	_attack = %AttackValue
	_strength = %StrengthValue
	_agility = %AgilityValue
	_defense = %DefenseValue
	_defense_icon = %DefenseIcon
	_dodge = %EvasionValue
	_accuracy = %AccuracyValue
	_slots = %Slots
	_health.set_battle_style(BattleResourceBar.Kind.HERO_HEALTH if show_equipment_durability else BattleResourceBar.Kind.MONSTER_HEALTH)
	%ActorSlot._fit_resources()
	_strength.tooltip_text = BattleAttributeTooltip.strength_description()
	_agility.tooltip_text = BattleAttributeTooltip.agility_description()
	_accuracy.tooltip_text = BattleAttributeTooltip.accuracy_description()


func _show_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	var slot := %ActorSlot as BattleActorView
	slot.setup_visual_nodes()
	if preview_profile == null:
		slot.portrait.texture = null
	if slot.apply_figure(preview_profile, show_equipment_durability):
		BattleFigureLayout.set_idle_rig_playing(slot.portrait, true)
		BattleFigureLayout.set_idle_rig_playing(slot.portrait, false)
	slot.resource_meter.set_battle_style(BattleResourceBar.Kind.HERO_HEALTH if show_equipment_durability else BattleResourceBar.Kind.MONSTER_HEALTH)
	slot._fit_resources()


func set_energy_text(value: String, amount: int = -1) -> void:
	_energy.text = BattleResourceBar.extra_energy_caption(_participant, value)
	_energy.visible = not _energy.text.is_empty()
	if _participant != null:
		_health.set_battle_energy(_participant, _participant.current_energy() if amount < 0 else amount)


func set_hud_rank(definition: MonsterDefinition) -> void:
	_health.set_battle_style(BattleResourceBar.health_kind(_participant, definition))


func resource_meter() -> HealthMeter:
	return _health


func portrait_node() -> TextureRect:
	return _portrait


func configure(participant: BattleParticipant, portrait: Texture2D, flip_h: bool = false) -> void:
	_participant = participant
	visible = participant != null
	if participant == null:
		return
	set_hud_rank(null)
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
	if _durability != null:
		_durability.text = participant.compact_durability_text()
		_durability.visible = not _durability.text.is_empty()
		_durability.tooltip_text = "\n".join(participant.durability_details())
		_durability.add_theme_color_override("font_color", Color("#ef8a81") if participant.has_broken_equipment() else Color("#d9bc86"))
	var values := CharacterStats.participant_values(participant)
	BattleAttributeTooltip.set_attack_value(_attack, CharacterStats.attack_range(values), str(values["preferred_attack"]))
	_strength.text = "%d" % participant.effective_strength()
	_agility.text = "%d" % participant.effective_agility()
	set_block(participant.block_armor)
	_dodge.text = "%d%%" % participant.dodge_percent()
	_accuracy.text = "%d%%" % (BattleParticipant.PERCENT_SCALE + participant.accuracy_percent())
	for index in _revealed:
		if int(index) < _slots.get_child_count():
			var slot := _slots.get_child(int(index)) as Button
			slot.tooltip_text = BattleAbilityTooltip.describe(AbilityCatalog.get_ability(str(_revealed[index])), participant, int(index))


func attach_durability_info(overlay: TouchInfoOverlay) -> void:
	if _durability == null:
		return
	overlay.attach_tap(_durability, func() -> String: return "Прочность\n" + _durability.tooltip_text if _durability.visible and is_visible_in_tree() else "", true)


func set_block(amount: int) -> void:
	var armor: int = _participant.effective_defense() if _participant != null else 0
	_defense.text = "%d / %d" % [armor, amount] if amount > 0 else str(armor)
	_defense.tooltip_text = "Броня: %d\nАктивный блок: %d" % [armor, amount]
	_defense_icon.modulate = Color.WHITE if armor > 0 or amount > 0 else DEFENSE_IDLE_COLOR


func apply_event_stats(event: Dictionary) -> void:
	BattleAttributeTooltip.apply_event_stats(event, _agility, _dodge, _accuracy, _attack)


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
