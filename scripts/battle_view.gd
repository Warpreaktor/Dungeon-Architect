class_name BattleView
extends Control

## Боевая сцена использует ту же шкалу здоровья, что и экран исследования.
## Сведения о здоровье, атаке и блоке берутся из CombatSession/HeroState.
signal battle_won
signal battle_lost
signal combat_log_line(message: String)
signal item_use_requested(item_id: String)
signal prepared_item_use_requested(actor_id: String, slot_index: int, item_id: String)

var _hero_health_meter: HealthMeter
var _enemy_health_meter: HealthMeter
var _hero_portrait: TextureRect
var _hero_attack_value: Label
var _hero_strength_value: Label
var _hero_agility_value: Label
var _hero_dodge_value: Label
var _hero_accuracy_value: Label
var _hero_defense_icon: TextureRect
var _hero_defense_value: Label
var _enemy_attack_value: Label
var _enemy_strength_value: Label
var _enemy_agility_value: Label
var _enemy_dodge_value: Label
var _enemy_accuracy_value: Label
var _enemy_defense_value: Label
var _enemy_defense_icon: TextureRect
var _enemy_portrait: TextureRect
@onready var _prepared_potions: HFlowContainer = $OuterMargin/Main/BottomPanel.get_node("%PreparedPotions")
@onready var _prepared_potion_template: Button = _prepared_potions.get_node("PotionSlot")
const PREPARED_POTION_SLOT := preload("res://scenes/ui/battle/components/battle_prepared_potion_slot.tscn")
@onready var _combat_items_button: Button = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/Actions/CombatItemsButton
@onready var _result_text: Label = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/Actions/ResultText
@onready var _active_hero_card: BattleActiveHeroCard = $OuterMargin/Main/BottomPanel.get_node("%ActiveHeroCard")
@onready var _sequence_slots: BattleAbilityBar = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/SequenceSides/SequenceScroll/SequenceSlots
@onready var _sequence_scroll: ScrollContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/SequenceSides/SequenceScroll
@onready var _enemy_sequence_slots: HBoxContainer = $OuterMargin/Main/BottomPanel.get_node("%EnemySequenceSlots")
@onready var _enemy_sequence_scroll: ScrollContainer = $OuterMargin/Main/BottomPanel.get_node("%EnemySequenceScroll")
@onready var _active_enemy_card: BattleActiveHeroCard = $OuterMargin/Main/BottomPanel.get_node("%ActiveEnemyCard")
@onready var _enemy_abilities: HBoxContainer = $OuterMargin/Main/BottomPanel.get_node("%EnemyAbilities")
@onready var _screen_layout: BattleScreenLayout = $ScreenLayout
@onready var _close_up: BattleCloseUp = $BattleCloseUp
@onready var _area_close_up: BattleAreaCloseUp = $BattleAreaCloseUp
@onready var _environment: BattleEnvironment = $BattleEnvironment
@onready var _battlefield: Control = $OuterMargin/Main/Battlefield
@onready var _hero_party: Control = $OuterMargin/Main/Battlefield/HeroParty
@onready var _enemy_party: Control = $OuterMargin/Main/Battlefield/EnemyParty
var _main_enemy_card: BattleActorCard
var _main_hero_card: BattleActorCard

const ENEMY_ABILITY_SCENE := preload("res://scenes/ui/battle/components/battle_enemy_ability.tscn")
const ABILITY_SLOT_SCENE: PackedScene = preload("res://scenes/ui/battle/components/battle_ability_slot.tscn")
const MAX_CHAIN_SLOT_SIDE: float = 116.0
const MIN_CHAIN_SLOT_SIDE: float = 64.0

var _combat: CombatSession
var _defense_idle_color: Color = Color.WHITE
var _hero_chain: Array[String] = []
var _enemy_chain: Array[String] = []
## Карты врага раскрываются навсегда в рамках одной встречи.
var _enemy_revealed: Dictionary = {}
var _enemy_played: Dictionary = {}
var _playback: Tween
var _is_playing_back: bool = false
## Зафиксированная раскладка слотов, включая пропуски между приёмами.
var _committed_slots: Array[String] = []
var _items_session: GameSession
var _action_session: GameSession
var _completion_result: GameActionResult
var _item_picker: BattleItemPicker
## Временные портреты поверх поля: движение не меняет настоящие UI-узлы.
var _impact_layer: Control
var _environment_id: String = BattleEnvironmentCatalog.DEFAULT_ID
var _impact_reference_height: float = 0.0
var _action_emblem: BattleActionEmblem
var _impact_portraits: Dictionary = {}
var _impact_animators: Dictionary = {}
var _grip_visuals: Dictionary = {}
var _impact_shields: Dictionary = {}
var _attack_numbers: Dictionary = {}
var _area_effects: BattleCloseUpEffects
var _area_reactions: Dictionary = {}
var _area_damage_numbers: Dictionary = {}
var _shield_flash_tweens: Dictionary = {}
var _status_presenter: BattleStatusPresenter
var _support_enemy_view: BattleActorCard
var _extra_enemy_views: Dictionary = {}
var _extra_enemy_hp: Dictionary = {}
var _extra_enemy_max: Dictionary = {}
var _mounted_display: bool = false
var _mounted_defeated_display: bool = false
var _mounted_details: Label
var _mounted_commander_energy: String = ""
var _visible_energy: Dictionary = {}
var _impact_originals: Dictionary = {}
var _figure_profiles: Dictionary = {}
var _figure_shadows: BattleFigureShadows
var _figure_slots: Dictionary[TextureRect, BattleFigureSlot] = {}
var _impact_field_rect: Rect2
var _touch_info: TouchInfoOverlay
var _visible_hero_hp: int = 0
var _visible_enemy_hp: int = 0
var _visible_support_hp: int = 0
var _visible_hero_max: int = 0
var _visible_enemy_max: int = 0
var _visible_support_max: int = 0
var _manual_started: bool = false
var _selected_manual_slot: int = -2
var _target_portraits: Dictionary = {}
var _target_outlines: Dictionary = {}
var _target_preview_marks: Dictionary = {}
var _touch_target_preview: Dictionary = {}
var _touch_targeting: bool = false
var _turn_frame_actor_id: String = ""
var _support_hero_view: BattleActorCard
var _extra_hero_views: Dictionary = {}
var _turn_frame_overlays: Dictionary = {}
var _turn_frame_base_colors: Dictionary = {}
var _extra_hero_hp: Dictionary = {}
var _extra_hero_max: Dictionary = {}
var _hero_energy_label: Label
var _hero_durability_label: Label
var _hero_profile: BattleArsenalView
var _inspection_timer: Timer
var _target_touch_index: int = -1
var _target_touch_actor_id: String = ""
var _target_touch_selection: Dictionary = {}
var _active_touch_indices: Dictionary = {}
var _touch_press_position: Vector2 = Vector2.ZERO
var _touch_press_serial: int = 0
var _claimed_touch_press_serial: int = -1
var _inspection_triggered: bool = false
const LONG_PRESS_SECONDS: float = 0.55
const LONG_PRESS_MOVE_TOLERANCE: float = 24.0
var _enemy_energy_label: Label
var _selected_hero_id: String = "hero"
var _selected_enemy_id: String = ""
var _hovered_enemy_id: String = ""
var _round_turn_label: Label
var _round_skip_button: Button
var _round_mode: bool = false
var _round_event_cursor: int = 0
var _prepared_item_playback: bool = false
var _selected_round_ability_id: String = ""
var _round_slots_refresh_pending: bool = false
var _visible_support_hero_hp: int = 0
var _visible_support_hero_max: int = 0
var _hero_card_baselines: Dictionary = {}


# Длительность визуальной вспышки совпадает с паузой события «Блок».
# Эти параметры меняют только анимацию, не время действия защиты.
const SHIELD_FLASH_IN_SECONDS: float = 0.18
const SHIELD_FLASH_OUT_SECONDS: float = 1.00
const SHIELD_FLASH_START_SCALE: float = 0.25
const SHIELD_FLASH_PEAK_SCALE: float = 1.08
const SHIELD_FLASH_COLOR: Color = Color(0.40, 0.78, 1.0, 1.0)

@export_group("Target preview")
@export var attack_target_tint: Color = Color("#ff4545")
@export_range(0.0, 1.0, 0.05) var possible_target_alpha: float = 0.45

@export_group("Combat animation")
@export_range(0.0, 2.0, 0.01) var clash_tick_seconds: float = 0.20
@export_range(0.0, 2.0, 0.01) var clash_action_start_seconds: float = 0.08
@export_range(0.1, 2.0, 0.01) var action_emblem_seconds: float = 0.65
@export_range(0.0, 2.0, 0.01) var clash_impact_seconds: float = 0.13
@export_range(0.1, 3.0, 0.01, "or_greater") var close_up_seconds: float = 1.2
@export_range(0.0, 2.0, 0.01) var area_reaction_seconds: float = 0.73
@export_range(0.0, 2.0, 0.01) var bond_form_hold_seconds: float = 0.73
@export_range(0.0, 2.0, 0.01) var clash_idle_seconds: float = 0.40



func _ready() -> void:
	_environment.set_profile(BattleEnvironmentCatalog.get_profile(_environment_id))
	($OuterMargin/Main/BottomPanel as Control).item_rect_changed.connect(_layout_environment)
	resized.connect(_layout_environment)
	_layout_environment()
	_sequence_scroll.resized.connect(_resize_chain_slots)
	($OuterMargin/Main/BottomPanel as Control).resized.connect(_refresh_bottom_layout)
	_combat_items_button.pressed.connect(_on_combat_items_pressed)
	_combat_items_button.disabled = true
	_prepared_potion_template.hide()
	_prepared_potions.hide()
	_build_combat_item_picker()
	_touch_info = TouchInfoOverlay.new()
	add_child(_touch_info)
	_item_picker.info_requested.connect(_touch_info.show_text)
	_active_hero_card.stat_info_requested.connect(_touch_info.show_text)
	_active_enemy_card.stat_info_requested.connect(_touch_info.show_text)
	_active_enemy_card.reserve_stat_space()
	_status_presenter = BattleStatusPresenter.new(self)
	_status_presenter.info_requested.connect(_on_status_info_requested)
	for party in [_hero_party, _enemy_party]:
		for child in party.get_children():
			var card := child as BattleActorCard
			_setup_slot_input(card, party == _hero_party)
			card.hide()
	_assign_formation_slots()
	_screen_layout.setup()
	_layout_environment()
	_build_round_controls()
	_hero_profile = $HeroProfile
	_hero_profile.visibility_changed.connect(_refresh_target_outlines)
	_inspection_timer = Timer.new()
	_inspection_timer.one_shot = true
	_inspection_timer.wait_time = LONG_PRESS_SECONDS
	_inspection_timer.timeout.connect(_on_inspection_long_press)
	add_child(_inspection_timer)
	_battlefield.resized.connect(_refresh_formation_visuals)
	($OuterMargin/Main/BottomPanel as Control).resized.connect(_refresh_formation_visuals)
	resized.connect(_refresh_bottom_layout)
	resized.connect(_resize_chain_slots)
	resized.connect(_refresh_formation_visuals)
	visibility_changed.connect(_refresh_formation_visuals)
	visibility_changed.connect(_on_battle_visibility_changed)
	_refresh_bottom_layout()
	_refresh_formation_visuals()
	_result_text.text = ""
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.24)


func _refresh_equipment_status(label: Label, actor: BattleParticipant) -> void:
	label.text = actor.compact_durability_text()
	label.visible = not label.text.is_empty()
	label.tooltip_text = "\n".join(actor.durability_details())
	label.add_theme_color_override("font_color", Color("#ef8a81") if actor.has_broken_equipment() else Color("#d9bc86"))


func _refresh_energy_labels() -> void:
	if _combat == null:
		return
	for actor_id in _combat.battle_state.hero_ids() + _combat.battle_state.enemy_ids():
		var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
		_visible_energy[actor_id] = actor.current_energy()
		_set_display_energy(actor_id, actor.current_energy())
	_refresh_active_hero_card()


func _set_display_energy(actor_id: String, amount: int) -> void:
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	if actor == null:
		return
	_visible_energy[actor_id] = amount
	var lines: PackedStringArray = actor.energy_display_text().split("\n")
	if actor.energy_enabled:
		lines[0] = "Эн. %s" % DescriptionTemplate.resource_amount(amount, actor.max_energy)
	var caption: String = "\n".join(lines)
	if actor_id == "hero":
		_hero_health_meter.set_battle_energy(actor, amount)
		var extra := BattleResourceBar.extra_energy_caption(actor, caption)
		_hero_energy_label.text = caption if extra.is_empty() else extra
		_hero_energy_label.visible = not extra.is_empty()
	elif actor_id == "enemy":
		_enemy_health_meter.set_battle_energy(actor, amount)
		var extra := BattleResourceBar.extra_energy_caption(actor, caption)
		_enemy_energy_label.text = extra
		_enemy_energy_label.visible = not _enemy_energy_label.text.is_empty()
	else:
		var view: BattleActorCard = _extra_hero_views.get(actor_id, _extra_enemy_views.get(actor_id)) as BattleActorCard
		if view != null:
			view.set_energy_text(caption, amount)
	if _mounted_display and actor_id == _combat.battle_state.bond_commander_id:
		_mounted_commander_energy = caption
		_refresh_mounted_details()


func _setup_slot_input(card: BattleActorCard, hero_side: bool) -> void:
	card.info_requested.connect(_touch_info.show_text)
	if hero_side:
		card.attach_durability_info(_touch_info)
	var portrait := card.portrait_node()
	var slot := portrait.get_parent() as BattleActorView
	slot.gui_input.connect(func(event: InputEvent) -> void: _on_actor_slot_input(event, card.actor_id, slot))
	slot.mouse_entered.connect(_queue_target_preview_refresh)
	slot.mouse_exited.connect(_queue_target_preview_refresh)
	if not hero_side:
		for control in [portrait, slot]:
			control.mouse_entered.connect(func() -> void: _on_enemy_hover_entered(card.actor_id))
			control.mouse_exited.connect(func() -> void: _on_enemy_hover_exited(card.actor_id))
	for node_name in ["AttackValue", "StrengthValue", "AgilityValue", "EvasionValue", "AccuracyValue"]:
		var label := card.get_node("%" + node_name) as Label
		_touch_info.attach_tap(label, func() -> String: return label.tooltip_text)


func _assign_party(party: Control, ids: Array[String], positions: Dictionary) -> Dictionary:
	var slots: Array = party.get_children()
	var assigned: Dictionary = {}
	var remaining: Array[String] = []
	for actor_id in ids:
		var index := int(positions.get(actor_id, -1))
		if index >= 0 and index < slots.size() and slots[index] != null:
			assigned[actor_id] = slots[index]
			slots[index] = null
		else:
			remaining.append(actor_id)
	for actor_id in remaining:
		for index in range(slots.size()):
			if slots[index] != null:
				assigned[actor_id] = slots[index]
				slots[index] = null
				break
	return assigned


func _assign_formation_slots() -> void:
	var hero_ids: Array[String] = []
	var enemy_ids: Array[String] = []
	var positions: Dictionary = {}
	if _combat != null:
		hero_ids.assign(_combat.battle_state.hero_ids())
		enemy_ids.assign(_combat.battle_state.enemy_ids())
		positions = _combat.battle_state.formation_slots
	for index in range(1, HeroPartyRules.MAX_PARTY_SIZE + 1):
		var id := "hero" if index == 1 else "hero_%d" % index
		if not id in hero_ids:
			hero_ids.append(id)
	for index in range(1, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS + 1):
		var id := "enemy" if index == 1 else ("enemy_%d" % index if index > 2 else BattleState.SUPPORT_ENEMY_ID)
		if not id in enemy_ids:
			enemy_ids.append(id)
	var heroes := _assign_party(_hero_party, hero_ids, positions)
	var enemies := _assign_party(_enemy_party, enemy_ids, positions)
	_main_hero_card = heroes["hero"]
	_main_enemy_card = enemies["enemy"]
	_extra_hero_views = heroes.duplicate()
	_extra_hero_views.erase("hero")
	_extra_enemy_views = enemies.duplicate()
	_extra_enemy_views.erase("enemy")
	_support_hero_view = _extra_hero_views.get("hero_2")
	_support_enemy_view = _extra_enemy_views.get(BattleState.SUPPORT_ENEMY_ID)
	_hero_portrait = _main_hero_card.portrait_node()
	_enemy_portrait = _main_enemy_card.portrait_node()
	_hero_health_meter = _main_hero_card.resource_meter()
	_enemy_health_meter = _main_enemy_card.resource_meter()
	_hero_energy_label = _main_hero_card.get_node("%Energy")
	_enemy_energy_label = _main_enemy_card.get_node("%Energy")
	_hero_durability_label = _main_hero_card.get_node("%Durability")
	_mounted_details = _main_enemy_card.get_node("%MountedDetails")
	_hero_attack_value = _main_hero_card.get_node("%AttackValue")
	_enemy_attack_value = _main_enemy_card.get_node("%AttackValue")
	_hero_strength_value = _main_hero_card.get_node("%StrengthValue")
	_enemy_strength_value = _main_enemy_card.get_node("%StrengthValue")
	_hero_agility_value = _main_hero_card.get_node("%AgilityValue")
	_enemy_agility_value = _main_enemy_card.get_node("%AgilityValue")
	_hero_dodge_value = _main_hero_card.get_node("%EvasionValue")
	_enemy_dodge_value = _main_enemy_card.get_node("%EvasionValue")
	_hero_accuracy_value = _main_hero_card.get_node("%AccuracyValue")
	_enemy_accuracy_value = _main_enemy_card.get_node("%AccuracyValue")
	_hero_defense_icon = _main_hero_card.get_node("%DefenseIcon")
	_enemy_defense_icon = _main_enemy_card.get_node("%DefenseIcon")
	_hero_defense_value = _main_hero_card.get_node("%DefenseValue")
	_enemy_defense_value = _main_enemy_card.get_node("%DefenseValue")
	_target_portraits.clear()
	_target_outlines.clear()
	_target_preview_marks.clear()
	_touch_target_preview.clear()
	_turn_frame_overlays.clear()
	_figure_slots.clear()
	var portraits: Dictionary = {}
	for actor_id in heroes.keys() + enemies.keys():
		var card: BattleActorCard = heroes.get(actor_id, enemies.get(actor_id))
		card.actor_id = actor_id
		card.hide()
		card.get_node("%MountedDetails").hide()
		var portrait := card.portrait_node()
		_bind_target_portrait(portrait, actor_id)
		_register_turn_frame(actor_id, portrait)
		portraits[actor_id] = portrait
	_status_presenter.setup(portraits)


func set_environment_id(id: String) -> void:
	var profile := BattleEnvironmentCatalog.get_profile(id)
	_environment_id = profile.environment_id
	if is_instance_valid(_environment):
		_environment.set_profile(profile)
		_layout_environment()


func _layout_environment() -> void:
	_screen_layout.layout_environment()
	_sync_figure_shadows()


func _sync_figure_shadows() -> void:
	var floor := _environment.floor_clip()
	if floor == null or _environment.profile.figure_shadows == null:
		return
	if is_instance_valid(_figure_shadows) and _figure_shadows.get_parent() == floor:
		return
	_figure_shadows = BattleFigureShadows.new()
	_figure_shadows.name = "FigureShadows"
	_figure_shadows.configure(_environment, _figure_profiles, _impact_animators, _impact_originals)
	floor.add_child(_figure_shadows)


func _refresh_formation_visuals() -> void:
	_clear_grip_visuals()
	if is_instance_valid(_impact_layer):
		_fit_impact_layer()
	elif not _is_playing_back:
		_sync_grip_visuals()


func _held_ability_for(actor: BattleParticipant) -> String:
	if actor == null or not actor.is_alive():
		return ""
	for active in actor.statuses.values():
		if not bool(active.get("hold_combat_pose", false)):
			continue
		var ability_id: String = str(active.get("ability_id", ""))
		if not ability_id.is_empty():
			return ability_id
	return ""


func _visual_statuses(actor: BattleParticipant) -> Dictionary:
	var result := actor.statuses.duplicate()
	if actor.block_armor > 0:
		result["block"] = true
	return result


func _clear_grip_visuals() -> void:
	for animator in _grip_visuals.values():
		if is_instance_valid(animator.figure):
			animator.dispose()
			var slot := animator.figure.get_parent() as BattleActorView
			if slot != null:
				slot._place_portrait()
	_grip_visuals.clear()


func _sync_grip_visuals() -> void:
	if _combat == null or _is_playing_back:
		return
	var context := _combat.battle_state.create_context()
	for actor_id in context.participants:
		var grip := context.active_grip(actor_id)
		if grip.is_empty() or grip.source_id != actor_id:
			continue
		var source := _portrait_for_id(actor_id)
		var target := _portrait_for_id(grip.target_id)
		if source == null or target == null or source == target or not _figure_profiles.has(source):
			continue
		var animator := BattleFigureAnimator.new(source, _figure_profiles.get(source), source.get_node_or_null("CombatIdleViewport") as SubViewport)
		animator.hold_grip(grip.ability_id)
		_grip_visuals[actor_id] = animator
	var defeated_portraits: Dictionary = {}
	for actor_id in context.participants:
		var actor: BattleParticipant = context.get_participant(actor_id)
		if actor == null:
			continue
		var source := _portrait_for_id(actor_id)
		if source == null or not _figure_profiles.has(source):
			continue
		var profile: CombatVisualProfile = _figure_profiles.get(source)
		if profile == null:
			continue
		if not actor.is_alive():
			if _figure_visual_defeated(actor_id) and _has_death_pose(source) and not defeated_portraits.has(source):
				var defeated := BattleFigureAnimator.new(source, profile, source.get_node_or_null("CombatIdleViewport") as SubViewport)
				defeated.mark_defeated()
				_grip_visuals[actor_id] = defeated
				defeated_portraits[source] = true
			continue
		var held_ability_id := _held_ability_for(actor)
		var visual_statuses := _visual_statuses(actor)
		var has_status_pose := profile.resolve_status_pose(visual_statuses) != null
		var animator: BattleFigureAnimator = _grip_visuals.get(actor_id)
		if animator == null:
			if held_ability_id.is_empty() and not has_status_pose:
				continue
			animator = BattleFigureAnimator.new(source, profile, source.get_node_or_null("CombatIdleViewport") as SubViewport)
			_grip_visuals[actor_id] = animator
			if not held_ability_id.is_empty() and not has_status_pose:
				animator.hold_grip(held_ability_id)
		animator.set_status_poses(visual_statuses)


func _set_combat_figure(portrait: TextureRect, profile: CombatVisualProfile, faces_right: bool) -> void:
	_figure_profiles.erase(portrait)
	var slot := portrait.get_parent() as BattleActorView
	var has_figure := slot.apply_figure(profile, faces_right)
	if has_figure:
		_figure_profiles[portrait] = profile


func _register_turn_frame(actor_id: String, portrait: TextureRect) -> void:
	if portrait == null or actor_id.is_empty():
		return
	var slot := portrait.get_parent() as BattleActorView
	slot.turn_marker.hide()
	if not _turn_frame_base_colors.has(slot.turn_marker):
		_turn_frame_base_colors[slot.turn_marker] = slot.turn_marker.self_modulate
	_turn_frame_overlays[actor_id] = slot.turn_marker


func _refresh_active_turn_frame() -> void:
	if not _is_playing_back:
		_show_turn_frame(_round_next_actor())


func _show_turn_frame(actor_id: String) -> void:
	_turn_frame_actor_id = actor_id
	_refresh_turn_markers()


func _refresh_turn_markers() -> void:
	var active_id := _display_actor_id(_turn_frame_actor_id)
	for actor_id in _turn_frame_overlays:
		var frame: Control = _turn_frame_overlays[actor_id]
		var preview := _target_preview_marks.has(actor_id)
		frame.self_modulate = (_turn_frame_base_colors[frame] as Color) * (_target_preview_marks.get(actor_id, Color.WHITE) as Color)
		frame.visible = not _is_playing_back and (actor_id == active_id or preview)


func _build_round_controls() -> void:
	var actions: HBoxContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/Actions
	_round_turn_label = actions.get_node("RoundTurnLabel")
	_round_skip_button = actions.get_node("RoundSkipButton")
	_round_skip_button.pressed.connect(func() -> void: _execute_round_turn("", "", true))


func _hero_name_for_id(actor_id: String) -> String:
	var member: HeroState = _combat.hero_sources.get(actor_id) as HeroState
	return member.definition.display_name if member != null and member.definition != null else actor_id


func _refresh_bottom_layout() -> void:
	_screen_layout.refresh_bottom_layout()


func _capture_active_hero_baselines() -> void:
	_hero_card_baselines.clear()
	if _combat == null:
		return
	for actor_id in _combat.battle_state.hero_ids():
		var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
		if actor != null:
			_hero_card_baselines[actor_id] = _hero_card_baseline(actor)


func _hero_card_baseline(actor: BattleParticipant) -> Dictionary:
	var values: Dictionary = CharacterStats.participant_values(actor)
	values["health"] = actor.health
	values["energy"] = actor.current_energy()
	values["block_armor"] = actor.block_armor
	return values


func _refresh_active_hero_card() -> void:
	_refresh_active_enemy_card()
	if _active_hero_card == null:
		return
	if _combat == null:
		_active_hero_card.clear()
		return
	var actor_id: String = _selected_hero_id
	if actor_id.is_empty() or not _combat.battle_state.hero_ids().has(actor_id):
		var fallback: String = _round_next_actor()
		actor_id = fallback if _combat.battle_state.hero_ids().has(fallback) else ""
	if actor_id.is_empty():
		_active_hero_card.clear()
		return
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	var hero: HeroState = _combat.hero_sources.get(actor_id) as HeroState
	_active_hero_card.show_actor(actor, hero, _hero_card_baselines.get(actor_id, {}))


func _enemy_inspection_alive(actor_id: String) -> bool:
	if _combat == null or actor_id.is_empty() or not _combat.battle_state.enemy_ids().has(actor_id):
		return false
	var actor := _combat.battle_state.get_participant(actor_id)
	if actor == null:
		return false
	if _is_playing_back:
		return _visible_enemy_hp > 0 if actor_id == "enemy" else int(_extra_enemy_hp.get(actor_id, 0)) > 0
	return actor.is_alive()


func _on_enemy_hover_entered(actor_id: String) -> void:
	if not _enemy_inspection_alive(actor_id) or _hovered_enemy_id == actor_id:
		return
	_hovered_enemy_id = actor_id
	_refresh_active_enemy_card()


func _on_enemy_hover_exited(actor_id: String) -> void:
	if _hovered_enemy_id == actor_id:
		_finish_enemy_hover.call_deferred(actor_id)


func _finish_enemy_hover(actor_id: String) -> void:
	if _hovered_enemy_id != actor_id or not is_inside_tree():
		return
	var portrait := _portrait_for_id(actor_id)
	var slot := _figure_slots.get(portrait) as Control
	var hovered := get_viewport().gui_get_hovered_control()
	if is_instance_valid(slot) and is_instance_valid(hovered) and (hovered == slot or slot.is_ancestor_of(hovered)):
		return
	_hovered_enemy_id = ""
	_refresh_active_enemy_card()


func _pin_enemy_inspection(actor_id: String) -> void:
	if not _enemy_inspection_alive(actor_id):
		return
	_selected_enemy_id = actor_id
	_hovered_enemy_id = ""
	_refresh_active_enemy_card()


func _clear_enemy_inspection_on_death(actor_id: String, health: int) -> void:
	if health > 0:
		return
	var changed := false
	if _selected_enemy_id == actor_id:
		_selected_enemy_id = ""
		changed = true
	if _hovered_enemy_id == actor_id:
		_hovered_enemy_id = ""
		changed = true
	if changed:
		_refresh_active_enemy_card()


func _refresh_active_enemy_card() -> void:
	if _active_enemy_card == null:
		return
	if not _enemy_inspection_alive(_selected_enemy_id):
		_selected_enemy_id = ""
	if not _enemy_inspection_alive(_hovered_enemy_id):
		_hovered_enemy_id = ""
	var actor_id := _hovered_enemy_id if not _hovered_enemy_id.is_empty() else _selected_enemy_id
	for child in _enemy_abilities.get_children():
		_enemy_abilities.remove_child(child)
		child.queue_free()
	if actor_id.is_empty():
		_active_enemy_card.clear()
		return
	var state: BattleState = _combat.battle_state
	var actor: BattleParticipant = state.get_participant(actor_id)
	var definition: MonsterDefinition = state.enemy_definition_for(actor_id)
	_active_enemy_card.show_participant(actor, _enemy_texture(definition) if definition != null else null, _enemy_name_for_id(actor_id))
	for ability_id in AbilityCatalog.known_ability_ids(actor):
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		if ability == null:
			continue
		var button := ENEMY_ABILITY_SCENE.instantiate() as Button
		button.icon = BattleAbilitySlot.visual_icon(ability)
		button.tooltip_text = BattleAbilityTooltip.describe(ability, actor, -1)
		button.pressed.connect(_touch_info.show_text.bind(button.tooltip_text))
		_enemy_abilities.add_child(button)


func _select_hero_view(actor_id: String) -> void:
	if _combat == null or not _combat.battle_state.hero_ids().has(actor_id):
		return
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	if actor == null or not actor.is_alive():
		return
	_selected_hero_id = actor_id
	_touch_target_preview.clear()
	_hero_chain = AbilityCatalog.round_hero_ability_ids(actor)
	_selected_round_ability_id = ""
	_refresh_chain_slots()
	_refresh_round_controls()


func _round_next_actor() -> String:
	if _combat == null or not _round_mode:
		return ""
	return _combat.battle_state.next_round_actor_id()


func _selected_round_ability() -> AbilityDefinition:
	return AbilityCatalog.get_ability(_selected_round_ability_id) if not _selected_round_ability_id.is_empty() else null


func _refresh_round_controls() -> void:
	if not _round_mode or _combat == null:
		return
	var actor_id: String = _round_next_actor()
	var state: BattleState = _combat.battle_state
	_round_turn_label.text = "Раунд %d" % max(1, state.round_number)
	_refresh_target_outlines()
	_refresh_active_turn_frame()
	_refresh_combat_items_button()
	_round_skip_button.visible = actor_id in state.hero_ids() and state.get_participant(actor_id) != null and state.get_participant(actor_id).is_alive()
	_round_skip_button.disabled = _is_playing_back or _combat.is_victory or _combat.is_defeat
	_refresh_active_hero_card()


func _execute_round_turn(target_id: String = "", ability_id: String = "", voluntary_skip: bool = false) -> void:
	if _is_playing_back or _combat == null or _combat.is_victory or _combat.is_defeat:
		return
	_hide_combat_item_picker()
	_combat_items_button.disabled = true
	_prepared_potions.hide()
	_round_skip_button.hide()
	var action: GameAction = GameAction.battle_skip() if voluntary_skip else GameAction.battle_turn(target_id, ability_id)
	var result: Dictionary = _run_session_action(action).battle_result if _action_session != null else (_combat.skip_round_turn() if voluntary_skip else _combat.play_round_turn(target_id, ability_id))
	if _completion_result != null and not bool(result.get("success", false)):
		_is_playing_back = true
		_play_phase_events(_combat.battle_state.events.slice(_round_event_cursor))
		return
	if not bool(result.get("success", false)):
		_result_text.text = str(result.get("reason", ""))
		_refresh_combat_items_button()
		return
	_selected_round_ability_id = ""
	_is_playing_back = true
	_refresh_target_outlines()
	var phase_events: Array = result.get("events", [])
	var already_presented := maxi(0, _round_event_cursor - (_combat.battle_state.events.size() - phase_events.size()))
	_play_phase_events(phase_events.slice(already_presented))


func _continue_round() -> void:
	if not _round_mode or _combat == null or _is_playing_back:
		return
	var actor_id: String = _round_next_actor()
	var preparation_event_start: int = _combat.battle_state.events.size()
	if not (_combat.is_victory or _combat.is_defeat):
		actor_id = _run_session_action(GameAction.new(GameAction.Kind.BATTLE_NEXT)).battle_next_actor if _action_session != null else _combat.battle_state.prepare_next_round()
	for event in _combat.battle_state.events.slice(preparation_event_start):
		if str(event.get("type", "")) != "status_removed":
			continue
		_refresh_formation_visuals()
		_status_presenter.sync(_combat.battle_state.participants)
		_refresh_accuracy_and_dodge()
		_refresh_active_hero_card()
		break
	if _combat.is_victory or _combat.is_defeat:
		_is_playing_back = true
		_play_phase_events(_combat.battle_state.events.slice(_round_event_cursor))
		return
	if actor_id in _combat.battle_state.enemy_ids():
		_execute_round_turn()
	else:
		if actor_id in _combat.battle_state.hero_ids():
			_select_hero_view(actor_id)
			var state: BattleState = _combat.battle_state
			if state.create_context().action_blocked(actor_id):
				_execute_round_turn()
				return
		_refresh_round_controls()


func _enemy_name_for_id(actor_id: String) -> String:
	var state: BattleState = _combat.battle_state
	var definition: MonsterDefinition = state.enemy_definition_for(actor_id)
	if definition == null:
		return actor_id
	if state.battle_bond != null and actor_id == state.bond_commander_id and not state.battle_bond.commander_separated_name.is_empty():
		return state.battle_bond.commander_separated_name
	var ordinal: int = 0
	var total: int = 0
	for id in state.enemy_ids():
		if state.enemy_definition_for(id) == definition:
			total += 1
			if id == actor_id:
				ordinal = total
	return "%s (%d)" % [definition.display_name, ordinal] if total > 1 else definition.display_name


func _display_actor_id(actor_id: String) -> String:
	if _mounted_display and _combat != null and actor_id == _combat.battle_state.bond_commander_id:
		return _combat.battle_state.bond_guardian_id
	return actor_id


func _actor_visual_alive(actor_id: String) -> bool:
	var actor := _combat.battle_state.get_participant(actor_id)
	if actor == null:
		return false
	if not _is_playing_back:
		return actor.is_alive()
	if actor_id == "hero":
		return _visible_hero_hp > 0
	if actor_id == "enemy":
		return _visible_enemy_hp > 0
	if _extra_hero_hp.has(actor_id):
		return int(_extra_hero_hp[actor_id]) > 0
	return int(_extra_enemy_hp.get(actor_id, actor.health)) > 0


func _figure_visual_defeated(actor_id: String) -> bool:
	var state := _combat.battle_state
	if _mounted_display and actor_id in [state.bond_guardian_id, state.bond_commander_id]:
		return not _actor_visual_alive(state.bond_guardian_id) and not _actor_visual_alive(state.bond_commander_id)
	return not _actor_visual_alive(actor_id)


func _mark_displayed_defeat(actor_id: String) -> void:
	var animator: BattleFigureAnimator = _impact_animators.get(actor_id)
	if animator == null or not _figure_visual_defeated(actor_id):
		return
	if _mounted_display and actor_id in [_combat.battle_state.bond_guardian_id, _combat.battle_state.bond_commander_id]:
		if not animator.has_death_pose():
			return
		_mounted_defeated_display = true
	animator.mark_defeated()


func _has_death_pose(portrait: TextureRect) -> bool:
	var profile: CombatVisualProfile = _figure_profiles.get(portrait)
	return profile != null and profile.has_death_pose()


func _enemy_texture(definition: MonsterDefinition) -> Texture2D:
	return definition.portrait if definition.portrait != null else definition.icon


func _configure_enemy_cards() -> void:
	var state: BattleState = _combat.battle_state
	_extra_enemy_hp.clear()
	_extra_enemy_max.clear()
	for actor_id in _extra_enemy_views:
		var view: BattleActorCard = _extra_enemy_views[actor_id]
		var actor: BattleParticipant = state.get_participant(actor_id)
		var definition: MonsterDefinition = state.enemy_definition_for(actor_id)
		view.configure(actor, _enemy_texture(definition) if definition != null else null,
			definition.portrait_flip_h if definition != null else false)
		_set_combat_figure(view.portrait_node(), definition.combat_visual_profile if definition != null else null, false)
		view.hide_action_slots()
		if actor != null:
			view.set_hud_rank(definition)
			_extra_enemy_hp[actor_id] = actor.health
			_extra_enemy_max[actor_id] = actor.max_health
	_sync_enemy_formation()


func _sync_enemy_formation(mounted_override: int = -1) -> void:
	_clear_grip_visuals()
	var state: BattleState = _combat.battle_state
	_mounted_display = state.battle_bond != null and (_mounted_defeated_display or (state.bond_mounted if mounted_override < 0 else mounted_override == 1))
	var primary: MonsterDefinition = state.enemy_definition_for(state.enemy_id)
	var visual: MonsterDefinition = primary
	if _mounted_display:
		visual = state.enemy_definition_for(state.bond_commander_id)
	_enemy_health_meter.tooltip_text = primary.display_name if _mounted_display else ""
	_enemy_portrait.texture = _enemy_texture(visual)
	_enemy_portrait.flip_h = visual.portrait_flip_h
	_set_combat_figure(_enemy_portrait, visual.combat_visual_profile, false)
	var primary_actor := state.get_participant(state.enemy_id)
	_enemy_health_meter.set_battle_style(BattleResourceBar.health_kind(primary_actor, primary))
	BattleFigureLayout.set_idle_rig_playing(_enemy_portrait, primary_actor != null and primary_actor.is_alive())
	for actor_id in _extra_enemy_views:
		var card: BattleActorCard = _extra_enemy_views[actor_id]
		var actor: BattleParticipant = state.get_participant(actor_id)
		card.visible = actor != null and not (_mounted_display and actor_id == state.bond_commander_id)
		BattleFigureLayout.set_idle_rig_playing(card.portrait_node(), card.visible and actor.is_alive())
	if state.battle_bond != null:
		var commander: BattleParticipant = state.get_participant(state.bond_commander_id)
		var card: BattleActorCard = _extra_enemy_views[state.bond_commander_id]
		if commander != null:
			if state.battle_bond.commander_separated_portrait != null:
				card.portrait_node().texture = state.battle_bond.commander_separated_portrait
				_set_combat_figure(card.portrait_node(), state.battle_bond.commander_separated_visual, false)
			_status_presenter.move_markers(state.bond_commander_id, _enemy_portrait if _mounted_display else card.portrait_node(), _mounted_display)
			_mounted_commander_energy = commander.energy_display_text()
	_main_enemy_card.visible = true
	if state.battle_bond != null and not _mounted_display:
		var guardian: BattleParticipant = state.get_participant(state.bond_guardian_id)
		var commander: BattleParticipant = state.get_participant(state.bond_commander_id)
		if guardian != null and commander != null:
			_main_enemy_card.visible = _actor_visual_alive(state.bond_guardian_id) or not _actor_visual_alive(state.bond_commander_id) or _has_death_pose(_enemy_portrait)
			(_extra_enemy_views[state.bond_commander_id] as Control).visible = _actor_visual_alive(state.bond_commander_id) or not _actor_visual_alive(state.bond_guardian_id) or _has_death_pose(_extra_enemy_views[state.bond_commander_id].portrait_node())
	_mounted_details.visible = _mounted_display
	_refresh_mounted_details()
	_refresh_formation_visuals()


func _refresh_mounted_details() -> void:
	if not _mounted_display:
		return
	var state: BattleState = _combat.battle_state
	var commander_id: String = state.bond_commander_id
	_mounted_details.text = "Всадник: %d/%d HP" % [int(_extra_enemy_hp.get(commander_id, 0)), int(_extra_enemy_max.get(commander_id, 0))]
	if not _mounted_commander_energy.is_empty():
		_mounted_details.text += "\n" + _mounted_commander_energy


func _on_status_info_requested(actor_id: String, status_id: String) -> void:
	if _combat == null:
		return
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	if actor == null or not actor.statuses.has(status_id):
		return
	var status: Dictionary = actor.statuses[status_id]
	var title: String = "Кровотечение" if status_id == "bleeding" else str(status.get("label", status_id))
	if int(status.get("stat", -1)) == AbilityEffectDefinition.Stat.ACCURACY and int(status.get("modifier", 0)) < 0 and (title == status_id or title.ends_with("_accuracy_down")):
		title = "Снижение меткости"
	_touch_info.show_info(title, BattleStatusRules.describe(status))


func _refresh_attack_value(label: Label, actor: BattleParticipant) -> void:
	var values := CharacterStats.participant_values(actor)
	BattleAttributeTooltip.set_attack_value(label, CharacterStats.attack_range(values), str(values["preferred_attack"]))


func begin(combat: CombatSession, hero: HeroState, session: GameSession = null) -> void:
	var audio := GameAudioManager.instance(get_tree())
	if audio != null:
		audio.begin_battle_audio(self)
	_cancel_playback()
	_action_session = session
	_items_session = session
	_completion_result = null
	_disconnect_hero_refresh()
	_clear_grip_visuals()
	_combat = combat
	_mounted_defeated_display = false
	_status_presenter.configure_bond(combat.battle_state.battle_bond)
	for actor_id in combat.battle_state.hero_ids():
		var actor := combat.battle_state.get_participant(actor_id)
		actor.hero_state_refreshed.connect(_on_hero_state_refreshed.bind(actor_id))
	_capture_active_hero_baselines()
	for portrait in _figure_profiles.keys():
		if is_instance_valid(portrait):
			BattleFigureLayout.set_idle_rig(portrait, null)
	_figure_profiles.clear()
	_assign_formation_slots()
	_main_hero_card.show()
	_main_hero_card.configure(combat.battle_state.get_hero(), hero.definition.portrait if hero.definition != null else null)
	_main_hero_card.hide_action_slots()
	_main_enemy_card.configure(combat.battle_state.get_enemy(), null)
	_main_enemy_card.hide_action_slots()
	_manual_started = false
	_selected_manual_slot = -2
	_round_mode = true
	_round_event_cursor = combat.battle_state.events.size() if combat.battle_state.round_combat_active else 0
	_selected_hero_id = "hero"
	_selected_round_ability_id = ""
	_reset_touch_targeting()
	_selected_enemy_id = ""
	_hovered_enemy_id = ""
	_combat_items_button.show()
	_configure_enemy_cards()
	_extra_hero_hp.clear()
	_extra_hero_max.clear()
	for card in _extra_hero_views.values():
		var extra: BattleActorCard = card as BattleActorCard
		extra.hide()
		_set_combat_figure(extra.portrait_node(), null, true)
	for extra_id in combat.battle_state.hero_ids():
		if extra_id == "hero" or not _extra_hero_views.has(extra_id):
			continue
		var extra_actor: BattleParticipant = combat.battle_state.get_participant(extra_id)
		var extra_member: HeroState = combat.hero_sources.get(extra_id) as HeroState
		var extra_view: BattleActorCard = _extra_hero_views[extra_id] as BattleActorCard
		var texture: Texture2D = extra_member.definition.portrait if extra_member != null and extra_member.definition != null else null
		extra_view.configure(extra_actor, texture)
		_set_combat_figure(extra_view.portrait_node(), extra_member.definition.combat_visual_profile if extra_member != null and extra_member.definition != null else null, true)
		extra_view.reveal_all()
		_extra_hero_hp[extra_id] = extra_actor.health
		_extra_hero_max[extra_id] = extra_actor.max_health
	call_deferred("_refresh_formation_visuals")
	if hero.definition != null:
		_hero_portrait.texture = hero.definition.portrait
		_hero_portrait.flip_h = false
		_set_combat_figure(_hero_portrait, hero.definition.combat_visual_profile, true)
	_defense_idle_color = Color(0.55, 0.60, 0.67, 0.65)
	_refresh_attack_value(_hero_attack_value, _combat.battle_state.get_hero())
	_hero_strength_value.text = "%d" % _combat.battle_state.get_hero().effective_strength()
	_hero_agility_value.text = "%d" % _combat.battle_state.get_hero().effective_agility()
	_refresh_accuracy_and_dodge()
	_set_block_display("hero", _combat.battle_state.get_hero().block_armor)
	_refresh_attack_value(_enemy_attack_value, _combat.battle_state.get_enemy())
	_enemy_strength_value.text = "%d" % _combat.battle_state.get_enemy().effective_strength()
	_enemy_agility_value.text = "%d" % _combat.battle_state.get_enemy().effective_agility()
	_set_block_display("enemy", _combat.battle_state.get_enemy().block_armor)
	_enemy_portrait.modulate = Color.WHITE
	_hero_portrait.modulate = Color.WHITE
	_hero_health_meter.set_health(combat.battle_state.get_hero().health, combat.battle_state.get_hero().max_health)
	_refresh_energy_labels()
	_enemy_health_meter.set_health(combat.enemy_health, combat.enemy_max_health)
	_visible_hero_hp = combat.battle_state.get_hero().health
	_visible_support_hero_hp = int(_extra_hero_hp.get("hero_2", 0))
	_visible_support_hero_max = int(_extra_hero_max.get("hero_2", 0))
	_visible_enemy_hp = combat.enemy_health
	_visible_support_hp = int(_extra_enemy_hp.get(BattleState.SUPPORT_ENEMY_ID, 0))
	_visible_hero_max = combat.battle_state.get_hero().max_health
	_visible_enemy_max = combat.enemy_max_health
	_visible_support_max = int(_extra_enemy_max.get(BattleState.SUPPORT_ENEMY_ID, 0))
	_status_presenter.reset()
	_status_presenter.sync(_combat.battle_state.participants)
	_enemy_chain = _combat.battle_state.get_enemy().action_chain.duplicate()
	_enemy_revealed.clear()
	_enemy_played.clear()
	_refresh_enemy_slots()
	_result_text.text = ""
	_start_round_combat()


func _start_round_combat() -> void:
	var prepared := {"success": true}
	if not _combat.battle_state.round_combat_active:
		prepared = _run_session_action(GameAction.new(GameAction.Kind.BATTLE_PREPARE)).battle_result if _action_session != null else _combat.prepare_round_combat()
	if not bool(prepared.get("success", false)):
		_result_text.text = str(prepared.get("reason", "Не удалось подготовить бой"))
		return
	_manual_started = false
	_select_hero_view("hero")
	for extra_id in _extra_hero_views:
		var extra_view: BattleActorCard = _extra_hero_views[extra_id] as BattleActorCard
		if extra_view.visible:
			extra_view.hide_action_slots()
	_refresh_chain_slots()
	_refresh_round_controls()
	call_deferred("_continue_round_after_layout")


func _continue_round_after_layout() -> void:
	await get_tree().process_frame
	if is_inside_tree():
		_continue_round()


func _disconnect_hero_refresh() -> void:
	if _combat == null:
		return
	for actor_id in _combat.battle_state.hero_ids():
		var actor := _combat.battle_state.get_participant(actor_id)
		var callback := _on_hero_state_refreshed.bind(actor_id)
		if actor != null and actor.hero_state_refreshed.is_connected(callback):
			actor.hero_state_refreshed.disconnect(callback)


func _on_hero_state_refreshed(actor_id: String) -> void:
	if not _round_mode or actor_id != _selected_hero_id or _round_slots_refresh_pending:
		return
	_round_slots_refresh_pending = true
	call_deferred("_refresh_changed_round_slots")


func _refresh_changed_round_slots() -> void:
	_round_slots_refresh_pending = false
	if not is_inside_tree() or _combat == null or not _round_mode or _is_playing_back or _combat.is_victory or _combat.is_defeat:
		return
	_refresh_chain_slots()
	_refresh_accuracy_and_dodge()
	_refresh_energy_labels()
	_refresh_round_controls()
	_refresh_active_hero_card()


func _refresh_chain_slots() -> void:
	var actor: BattleParticipant = _combat.battle_state.get_participant(_selected_hero_id)
	if _round_mode:
		_hero_chain = AbilityCatalog.round_hero_ability_ids(actor)
		if not _selected_round_ability_id.is_empty() and not AbilityCatalog.round_hero_unavailable_reason(actor, _selected_round_ability_id).is_empty():
			_selected_round_ability_id = ""
	var available: Array[int] = []
	if _manual_started:
		available = _combat.battle_state.manual_available_slots()
	var capacity := BattleChainPlanner.capacity(actor) if _round_mode else _hero_chain.size()
	_sequence_slots.prepare_slots(capacity)
	for index in range(capacity):
		var ability_id: String = _hero_chain[index] if index < _hero_chain.size() else ""
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		var slot: BattleAbilitySlot = _sequence_slots.slot_at(index)
		slot.modulate = Color.WHITE
		slot.set_slot_number_visible(true)
		var can_use: bool = _round_mode and actor != null and actor.is_alive() and AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty()
		if _round_mode and ability_id.is_empty():
			slot.configure_empty(index, actor)
		else:
			slot.configure(index, ability, can_use if _round_mode else available.has(index), actor, not _round_mode)
		if _round_mode and not can_use and (ability == null or not ability.passive):
			slot.modulate = Color(0.48, 0.48, 0.48)
		elif _manual_started and not available.has(index):
			slot.modulate = Color(0.48, 0.48, 0.48)
		if not slot.slot_selected.is_connected(_on_slot_pressed.bind(slot)):
			slot.slot_selected.connect(_on_slot_pressed.bind(slot))
			slot.info_requested.connect(_touch_info.show_text)
			_touch_info.attach_long_press(slot, func() -> String: return slot.tooltip_text)
	_resize_chain_slots()
	if _round_mode:
		_highlight_round_action()
		_refresh_target_outlines()
	elif _manual_started:
		_highlight_manual_selection()
	else:
		_highlight_next_actions()


func _highlight_round_action() -> void:
	if _sequence_slots == null:
		return
	for index in range(_sequence_slots.slot_count()):
		var selected: bool = index < _hero_chain.size() and _hero_chain[index] == _selected_round_ability_id
		(_sequence_slots.slot_at(index) as BattleAbilitySlot).set_current(selected)


func _resize_chain_slots() -> void:
	_screen_layout.resize_chain_slots()


func _refresh_enemy_slots() -> void:
	for child in _enemy_sequence_slots.get_children():
		_enemy_sequence_slots.remove_child(child)
		child.queue_free()
	var enemy: BattleParticipant = _combat.battle_state.get_enemy()
	var capacity: int = _enemy_chain.size()
	for index in range(capacity):
		var slot: BattleAbilitySlot = ABILITY_SLOT_SCENE.instantiate() as BattleAbilitySlot
		_enemy_sequence_slots.add_child(slot)
		if index < _enemy_chain.size():
			if _enemy_revealed.has(index):
				slot.configure(index, AbilityCatalog.get_ability(_enemy_chain[index]), false, enemy)
			else:
				slot.configure_hidden(index)
		if _enemy_played.has(index):
			slot.modulate = BattleAbilitySlot.SPENT_MODULATE
		slot.info_requested.connect(_touch_info.show_text)
	if not _is_playing_back and not _round_mode:
		_highlight_next_actions()
	_resize_chain_slots()


func _conceal_enemy_actions() -> void:
	# Скрывать можно только ещё не сыгранные позиции.
	for index in range(_enemy_chain.size()):
		if not _enemy_revealed.has(index):
			(_enemy_sequence_slots.get_child(index) as BattleAbilitySlot).configure_hidden(index)


func _highlight_slots(hero_index: int, enemy_index: int) -> void:
	for index in range(_sequence_slots.slot_count()):
		var active: bool = index == hero_index
		(_sequence_slots.slot_at(index) as BattleAbilitySlot).set_current(active)
	for index in range(_enemy_sequence_slots.get_child_count()):
		var active: bool = index == enemy_index
		(_enemy_sequence_slots.get_child(index) as BattleAbilitySlot).set_current(active)


func _highlight_next_actions() -> void:
	if _combat == null:
		return
	var hero: BattleParticipant = _combat.battle_state.get_hero()
	var enemy: BattleParticipant = _combat.battle_state.get_enemy()
	if hero == null or enemy == null:
		return
	if _manual_started:
		_highlight_manual_selection()
		return
	var hero_index: int = hero.action_cursor
	var enemy_index: int = enemy.action_cursor if enemy.is_alive() else -1
	_highlight_slots(hero_index, enemy_index)


func current_battle_state() -> BattleState:
	return _combat.battle_state if _combat != null else null


func _run_session_action(action: GameAction) -> GameActionResult:
	var result: GameActionResult = _action_session.execute(action)
	if result.battle_finished:
		_completion_result = result
	return result


func completion_result() -> GameActionResult:
	return _completion_result


func bind_combat_items(session: GameSession) -> void:
	_items_session = session
	_refresh_combat_items_button()


func _build_combat_item_picker() -> void:
	_item_picker = $BattleItemPicker
	_item_picker.closed.connect(_hide_combat_item_picker)
	_item_picker.item_selected.connect(_on_combat_item_chosen)
	_item_picker.prepared_item_selected.connect(_on_prepared_item_chosen)


func _refresh_combat_items_button() -> void:
	if _combat == null:
		_combat_items_button.disabled = true
		_prepared_potions.hide()
		return
	var prepared: Dictionary = {}
	var count: int = 0
	if _items_session != null:
		prepared = _items_session.prepared_combat_items(_combat.battle_state)
		count = prepared.size()
		for item_id in _items_session.combat_item_ids():
			count += int(_items_session.carried_items.get(item_id, 0))
	_combat_items_button.text = "Зелья ×%d" % count
	var actor_id := _combat.battle_state.combat_item_actor_id()
	var unavailable := _is_playing_back or (_round_mode and not _combat.battle_state.round_combat_active) or actor_id.is_empty()
	_combat_items_button.disabled = unavailable or count == 0
	_refresh_prepared_potions(prepared if not unavailable else {}, actor_id)
	if _item_picker != null and _item_picker.visible and _combat_items_button.disabled:
		_hide_combat_item_picker()


func _refresh_prepared_potions(prepared: Dictionary, actor_id: String) -> void:
	for child in _prepared_potions.get_children():
		if child is Button and child != _prepared_potion_template:
			_prepared_potions.remove_child(child)
			child.queue_free()
	_prepared_potions.hide()
	var participant := _combat.battle_state.get_participant(actor_id)
	for index: int in prepared:
		var item_id: String = prepared[index]
		var item := ItemCatalog.get_item(item_id)
		if item == null:
			continue
		var button := PREPARED_POTION_SLOT.instantiate() as Button
		button.icon = item.icon
		var reason := GameSession.combat_item_unavailable_reason(item, participant)
		button.disabled = not reason.is_empty()
		button.tooltip_text = item.display_name + "\n" + item.get_description()
		if not reason.is_empty():
			button.tooltip_text += "\n" + reason
		button.pressed.connect(_on_prepared_item_chosen.bind(actor_id, index, item_id))
		_prepared_potions.add_child(button)
		button.show()
		_prepared_potions.show()


func _on_combat_items_pressed() -> void:
	if _combat_items_button.disabled or _items_session == null:
		return
	if _item_picker.visible:
		_hide_combat_item_picker()
		return
	_item_picker.refresh_items(_items_session, _combat.battle_state, size.y - 16.0)
	_item_picker.show()
	_touch_target_preview.clear()
	_refresh_target_outlines()
	_position_combat_item_picker()
	call_deferred("_position_combat_item_picker")


func _position_combat_item_picker() -> void:
	if _item_picker == null or not _item_picker.visible:
		return
	var rect: Rect2 = _combat_items_button.get_global_rect()
	var size_needed: Vector2 = _item_picker.get_combined_minimum_size()
	var local: Vector2 = rect.position - global_position
	var x: float = clampf(local.x + rect.size.x - size_needed.x, 8.0,
		maxf(8.0, size.x - size_needed.x - 8.0))
	var y: float = local.y - size_needed.y - 8.0
	if y < 8.0:
		y = local.y + rect.size.y + 8.0
	_item_picker.position = Vector2(x, clampf(y, 8.0, maxf(8.0, size.y - size_needed.y - 8.0)))


func _hide_combat_item_picker() -> void:
	if _item_picker != null:
		_item_picker.hide()


func _on_combat_item_chosen(item_id: String) -> void:
	if _combat != null and not _is_playing_back and not _combat.battle_state.combat_item_actor_id().is_empty():
		item_use_requested.emit(item_id)


func _on_prepared_item_chosen(actor_id: String, slot_index: int, item_id: String) -> void:
	if _combat != null and not _is_playing_back and actor_id == _combat.battle_state.combat_item_actor_id():
		prepared_item_use_requested.emit(actor_id, slot_index, item_id)


## Отображает подтверждённый GameSession результат, не рассчитывая эффекты.
func show_combat_item_result(result: Dictionary, session: GameSession, action_result: GameActionResult = null) -> void:
	if _combat == null or session == null:
		return
	if bool(result.get("used", false)):
		if bool(result.get("prepared", false)):
			_prepared_item_playback = true
			_is_playing_back = true
			_hide_combat_item_picker()
			_refresh_round_controls()
			_play_phase_events(_combat.battle_state.events.slice(_round_event_cursor))
			return
		var turn: Dictionary = result.get("turn_result", {})
		if bool(turn.get("success", false)):
			if action_result != null and action_result.battle_finished:
				_completion_result = action_result
			_selected_round_ability_id = ""
			_is_playing_back = true
			_hide_combat_item_picker()
			_round_skip_button.hide()
			_refresh_combat_items_button()
			_refresh_target_outlines()
			var phase_events: Array = turn.get("events", [])
			var already_presented := maxi(0, _round_event_cursor - (_combat.battle_state.events.size() - phase_events.size()))
			_play_phase_events(phase_events.slice(already_presented))
			return
		var actor_id: String = str(result.get("actor_id", "hero"))
		var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
		if actor != null:
			if actor_id == "hero":
				_visible_hero_hp = actor.health
				_visible_hero_max = actor.max_health
				_hero_health_meter.set_health(actor.health, actor.max_health, true)
			else:
				_set_extra_hero_health(actor_id, actor.health, actor.max_health)
		_refresh_accuracy_and_dodge()
		_status_presenter.sync(_combat.battle_state.participants)
		if _round_mode:
			_refresh_chain_slots()
			_refresh_energy_labels()
		_result_text.text = str(result.get("message", ""))
	elif not str(result.get("message", "")).is_empty():
		_result_text.text = str(result["message"])
	_refresh_combat_items_button()
	if _item_picker != null and _item_picker.visible:
		if _combat_items_button.disabled:
			_hide_combat_item_picker()
		else:
			_item_picker.refresh_items(session, _combat.battle_state, size.y - 16.0)
			_position_combat_item_picker()


func _on_slot_pressed(index: int, slot: BattleAbilitySlot) -> void:
	if _touch_info.consume_long_press(slot):
		return
	_on_slot_selected(index)


func _on_slot_selected(_index: int) -> void:
	if _round_mode:
		if _is_playing_back or _round_next_actor() != _selected_hero_id:
			return
		if _index < 0 or _index >= _hero_chain.size():
			return
		var ability_id: String = _hero_chain[_index]
		var actor: BattleParticipant = _combat.battle_state.get_participant(_selected_hero_id)
		if not AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty():
			return
		_selected_round_ability_id = ability_id
		_touch_target_preview.clear()
		_highlight_round_action()
		_refresh_round_controls()
		return
	if _manual_started:
		if _is_playing_back or _combat.battle_state.flow.stage == BattleFlow.Stage.FINISHED:
			return
		if not _combat.battle_state.manual_available_slots().has(_index):
			return
		var requested_slot: int = _index
		_selected_manual_slot = -2 if _selected_manual_slot == requested_slot else requested_slot
		_touch_target_preview.clear()
		_result_text.text = ""
		_refresh_phase_controls()
		return


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _combat == null:
		return
	if event is InputEventScreenTouch:
		if not _touch_targeting:
			_touch_targeting = true
			_queue_target_preview_refresh()
		_track_target_touch(event)
	elif event is InputEventScreenDrag:
		if event.index == _target_touch_index and event.position.distance_to(_touch_press_position) > LONG_PRESS_MOVE_TOLERANCE:
			_cancel_target_touch()
	elif (event is InputEventMouseMotion or event is InputEventMouseButton) and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _touch_targeting:
			_touch_targeting = false
			_reset_touch_targeting()
			_queue_target_preview_refresh()
	if event.is_action_pressed("ui_cancel"):
		_cancel_target_touch()
	if _item_picker == null or not _item_picker.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_hide_combat_item_picker()
		get_viewport().set_input_as_handled()
		return
	var point: Vector2
	if event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		point = event.position
	elif event is InputEventScreenTouch and event.pressed:
		point = event.position
	else:
		return
	if not _item_picker.get_global_rect().has_point(point) and not _combat_items_button.get_global_rect().has_point(point):
		_hide_combat_item_picker()
		if event is InputEventScreenTouch:
			_cancel_target_touch()
			get_viewport().set_input_as_handled()


func _track_target_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		_active_touch_indices[touch.index] = true
		_touch_press_serial += 1
		if _active_touch_indices.size() != 1:
			_cancel_target_touch()
			return
		_touch_press_position = touch.position
		_cancel_unclaimed_touch.call_deferred(_touch_press_serial)
	else:
		_active_touch_indices.erase(touch.index)
		if touch.canceled:
			_cancel_target_touch()
		elif touch.index == _target_touch_index:
			if touch.position.distance_to(_touch_press_position) > LONG_PRESS_MOVE_TOLERANCE:
				_cancel_target_touch()
			else:
				_cancel_unreleased_touch.call_deferred(touch.index, _touch_press_serial)


func _cancel_unclaimed_touch(serial: int) -> void:
	if serial == _touch_press_serial and serial != _claimed_touch_press_serial:
		_cancel_target_touch()


func _cancel_unreleased_touch(index: int, serial: int) -> void:
	if serial == _touch_press_serial and index == _target_touch_index:
		_cancel_target_touch()


func _cancel_target_touch() -> void:
	_clear_target_touch()
	_touch_target_preview.clear()
	_refresh_target_outlines()


func _reset_touch_targeting() -> void:
	_active_touch_indices.clear()
	_touch_press_serial += 1
	_clear_target_touch()
	_touch_target_preview.clear()


func _on_battle_visibility_changed() -> void:
	if not is_visible_in_tree():
		_reset_touch_targeting()
	_refresh_target_outlines()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_instance_valid(_inspection_timer):
		_reset_touch_targeting()
		_refresh_target_outlines()


func _start_prepared_combat() -> void:
	if _combat == null or _manual_started:
		return
	var prepared: Dictionary = _run_session_action(GameAction.battle_manual_prepare(_hero_chain)).battle_result if _action_session != null else _combat.prepare_manual_combat(_hero_chain)
	if not bool(prepared.get("success", false)):
		_result_text.text = str(prepared.get("reason", "Не удалось подготовить бой"))
		return
	_manual_started = true
	_hide_combat_item_picker()
	_result_text.text = ""
	_refresh_phase_controls()


func _play_selected_manual_action(target_id: String) -> void:
	if not _manual_started or _is_playing_back or _selected_manual_slot == -2:
		return
	if _combat.battle_state.flow.stage == BattleFlow.Stage.FINISHED:
		return
	if _selected_manual_slot >= 0:
		var ability: AbilityDefinition = AbilityCatalog.get_ability(_hero_chain[_selected_manual_slot])
		if not _combat.battle_state.create_context().target_ids("hero", ability).has(target_id):
			return
	_hide_combat_item_picker()
	var result: Dictionary = _run_session_action(GameAction.battle_manual_tick(_selected_manual_slot, target_id)).battle_result if _action_session != null else _combat.play_manual_tick(_selected_manual_slot, target_id)
	if not bool(result.get("success", false)):
		_result_text.text = str(result.get("reason", "Такт недоступен"))
		_refresh_phase_controls()
		return
	_is_playing_back = true
	_selected_manual_slot = -2
	_combat_items_button.disabled = true
	_prepared_potions.hide()
	_refresh_target_outlines()
	_play_phase_events(result.get("events", []))


func _portrait_for_id(actor_id: String) -> TextureRect:
	actor_id = _display_actor_id(actor_id)
	if actor_id == "hero":
		return _hero_portrait
	if actor_id == "enemy":
		return _enemy_portrait if _main_enemy_card.visible else null
	var view: BattleActorCard = _extra_hero_views.get(actor_id, _extra_enemy_views.get(actor_id)) as BattleActorCard
	return view.portrait_node() if view != null and view.visible else null


func _create_impact_layer() -> void:
	_show_turn_frame("")
	_impact_layer = Control.new()
	_impact_layer.name = "CombatImpacts"
	_impact_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_layer.z_index = BattleEnvironment.DrawOrder.FIGURES
	add_child(_impact_layer)
	_impact_layer.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_impact_layer.size = size
	_impact_field_rect = Rect2(_battlefield.global_position - global_position, _battlefield.size)
	_impact_portraits.clear()
	_impact_animators.clear()
	_impact_shields.clear()
	_attack_numbers.clear()
	_shield_flash_tweens.clear()
	_status_presenter.clear_impact()
	_impact_originals.clear()
	var state: BattleState = _combat.battle_state
	for actor_id in state.hero_ids() + state.enemy_ids():
		var original: TextureRect = _portrait_for_id(actor_id)
		if original == null or original.texture == null:
			continue
		var visual_id: String = _display_actor_id(actor_id)
		if _impact_portraits.has(visual_id):
			var existing: TextureRect = _impact_portraits[visual_id]
			_impact_portraits[actor_id] = existing
			_impact_animators[actor_id] = _impact_animators[visual_id]
			_impact_shields[actor_id] = _impact_shields[visual_id]
			_status_presenter.attach_impact(actor_id, existing)
			continue
		var portrait := TextureRect.new()
		portrait.name = "Impact_" + actor_id
		portrait.texture = original.texture
		portrait.material = original.material
		portrait.flip_h = original.flip_h
		var visual_profile := BattleFigureLayout.combat_profile(original)
		if original.has_meta(&"combat_figure") and visual_profile != null:
			portrait.set_meta(&"combat_figure", true)
			portrait.set_meta(&"combat_profile", visual_profile)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.size = original.size
		portrait.pivot_offset = portrait.size * 0.5
		portrait.position = original.global_position - global_position
		portrait.modulate = original.modulate
		_impact_originals[original] = original.modulate
		_impact_layer.add_child(portrait)
		_impact_portraits[actor_id] = portrait
		_impact_animators[actor_id] = BattleFigureAnimator.new(portrait, _figure_profiles.get(original) as CombatVisualProfile, original.get_node_or_null("CombatIdleViewport") as SubViewport)
		var shield_icon := TextureRect.new()
		shield_icon.texture = BattleAbilitySlot.DEFENSE_ICON
		shield_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shield_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shield_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shield_icon.set_anchors_preset(Control.PRESET_TOP_LEFT)
		shield_icon.size = portrait.size
		shield_icon.position = Vector2.ZERO
		shield_icon.pivot_offset = shield_icon.size * 0.5
		shield_icon.modulate = SHIELD_FLASH_COLOR
		shield_icon.modulate.a = 0.0
		shield_icon.hide()
		portrait.add_child(shield_icon)
		_impact_shields[actor_id] = shield_icon
		_status_presenter.attach_impact(actor_id, portrait)
		# Не hide(): скрытый узел изменил бы расчёт VBoxContainer и сдвинул HUD.
		original.modulate.a = 0.0
	var previous_grips: Dictionary = {}
	for actor_id in _grip_visuals:
		var held: BattleFigureAnimator = _grip_visuals[actor_id]
		previous_grips[actor_id] = {"ability_id": held.held_ability_id, "statuses": held.active_status_poses.duplicate()}
	_clear_grip_visuals()
	for original in _impact_originals:
		original.modulate.a = 0.0
	for actor_id in previous_grips:
		var animator: BattleFigureAnimator = _impact_animators.get(actor_id)
		if animator != null:
			animator.set_status_poses(previous_grips[actor_id].statuses)
			if not str(previous_grips[actor_id].ability_id).is_empty():
				animator.hold_grip(previous_grips[actor_id].ability_id)

	for actor_id in _impact_animators:
		var animator: BattleFigureAnimator = _impact_animators[actor_id]
		if animator.state != BattleFigureAnimator.DEAD and _figure_visual_defeated(actor_id):
			_mark_displayed_defeat(actor_id)


func _fit_impact_layer() -> void:
	if not is_instance_valid(_impact_layer) or _impact_field_rect.size.x <= 0.0 or _impact_field_rect.size.y <= 0.0:
		return
	var field: Rect2 = Rect2(_battlefield.global_position - global_position, _battlefield.size)
	var factor: float = minf(field.size.x / _impact_field_rect.size.x, field.size.y / _impact_field_rect.size.y)
	_impact_layer.scale = Vector2.ONE * factor
	_impact_layer.position = field.position + Vector2((field.size.x - _impact_field_rect.size.x * factor) * 0.5, 0.0) - _impact_field_rect.position * factor


func _clear_impact_layer() -> void:
	_finish_close_up()
	_finish_area_reactions()
	if is_instance_valid(_environment):
		_environment.reset_reactions()
	_clear_action_emblem()
	for animator in _impact_animators.values():
		(animator as BattleFigureAnimator).active_status_poses.clear()
		(animator as BattleFigureAnimator).reset()
	_impact_animators.clear()
	for flash in _shield_flash_tweens.values():
		var tween: Tween = flash as Tween
		if tween != null and tween.is_valid():
			tween.kill()
	_shield_flash_tweens.clear()
	_status_presenter.clear_impact()
	if _impact_layer != null and is_instance_valid(_impact_layer):
		_impact_layer.hide()
		_impact_layer.queue_free()
	_impact_layer = null
	_impact_portraits.clear()
	_impact_shields.clear()
	_attack_numbers.clear()
	_restore_impact_originals()
	if _round_mode:
		_highlight_round_action()
	else:
		_highlight_next_actions()


func _restore_impact_originals() -> void:
	for original in _impact_originals:
		if is_instance_valid(original):
			(original as TextureRect).modulate = _impact_originals[original]
	_impact_originals.clear()


func _cancel_playback() -> void:
	if is_instance_valid(_environment):
		_environment.reset_reactions()
	if _playback != null and _playback.is_valid():
		_playback.kill()
	_playback = null
	if is_instance_valid(_impact_layer):
		_clear_impact_layer()
	_is_playing_back = false


func _play_phase_events(phase_events: Array) -> void:
	_clear_target_touch()
	_touch_target_preview.clear()
	_refresh_target_outlines()
	if _round_mode:
		var actor_id: String = ""
		for event in phase_events:
			if event.get("type", "") == "turn" or (event.get("type", "") == "item_used" and event.get("prepared", false)):
				actor_id = str(event.get("actor_id", ""))
				break
		_show_turn_frame(actor_id)
	_create_impact_layer()
	_playback = create_tween()
	_playback.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var groups := BattleClashTimeline.group_events(phase_events, true)
	if phase_events.any(func(event: Dictionary) -> bool: return event.get("type") == "bond_form_changed"):
		_queue_playback_group(groups, 0)
	else:
		for group in groups:
			_queue_clash_animation(group["events"])
		_playback.tween_callback(_clear_impact_layer)
		_playback.tween_callback(_after_phase_playback)


func _queue_playback_group(groups: Array[Dictionary], index: int) -> void:
	if index >= groups.size():
		_playback.tween_callback(_clear_impact_layer)
		_playback.tween_callback(_after_phase_playback)
		return
	var events: Array[Dictionary] = groups[index]["events"]
	_queue_clash_animation(events)
	_playback.tween_callback(_continue_playback_groups.bind(groups, index + 1))


func _continue_playback_groups(groups: Array[Dictionary], index: int) -> void:
	_playback = create_tween()
	_playback.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_queue_playback_group(groups, index)


func _change_bond_visual(mounted: bool) -> void:
	_clear_impact_layer()
	_sync_enemy_formation(int(mounted))


func _show_bond_form(event: Dictionary, ability_id: String) -> void:
	if not is_instance_valid(_impact_layer):
		_create_impact_layer()
	var actor_id := str(event.get("actor_id", ""))
	var guardian_id := _combat.battle_state.bond_guardian_id
	var transition: Dictionary = {"type": "bond_form_changed", "actor_id": actor_id, "target_id": guardian_id,
		"ability_id": ability_id}
	_open_close_up([transition])


func _queue_clash_animation(group_events: Array[Dictionary]) -> void:
	var has_action := false
	var announced: Dictionary = {}
	var transition_ability := ""
	var transition_actor := ""
	var bond := _combat.battle_state.battle_bond
	var index := 0
	while index < group_events.size():
		var event := group_events[index]
		var kind := str(event.get("type", ""))
		var actor_id := str(event.get("actor_id", ""))
		var ability_id := str(event.get("ability_id", ""))
		if kind == "bond_form_changed":
			_playback.tween_callback(_show_bond_form.bind(event, ""))
			_playback.tween_interval(clash_impact_seconds)
			_playback.tween_callback(_display_phase_event.bind(event))
			_playback.tween_callback(_change_bond_visual.bind(bool(event.get("mounted", false))))
			_playback.tween_interval(0.05)
			_playback.tween_callback(_show_bond_form.bind(event, transition_ability if actor_id == transition_actor else ""))
			_playback.tween_interval(bond_form_hold_seconds)
			_playback.tween_callback(_finish_close_up)
			has_action = true
		elif _is_close_up_result(event):
			if not announced.has(actor_id) or announced[actor_id] != ability_id:
				_queue_action_emblem(event)
				announced[actor_id] = ability_id
			var shot: Array[Dictionary] = [event]
			if _is_area_result(event):
				var end := _area_shot_end(group_events, index)
				while index < end:
					index += 1
					shot.append(group_events[index])
			else:
				while index + 1 < group_events.size():
					var next := group_events[index + 1]
					if not _belongs_to_shot(event, next) or next.get("type") in ["attack", "counter"]:
						break
					shot.append(next)
					index += 1
			_queue_close_up_action(shot)
			has_action = true
		else:
			_playback.tween_callback(_display_phase_event.bind(event))
			if kind in ["turn", "tick"]:
				if kind == "tick" or _is_enemy_action(event):
					_playback.tween_interval(clash_tick_seconds)
			elif kind == "action_start":
				var failed: bool = group_events.any(func(result: Dictionary) -> bool:
					return result.get("type") == "failed" and result.get("actor_id") == actor_id and result.get("ability_id") == ability_id)
				if failed:
					if _is_enemy_action(event):
						_playback.tween_interval(clash_action_start_seconds)
				else:
					_queue_action_emblem(event)
					announced[actor_id] = ability_id
					if bond != null and ability_id in [bond.split_ability_id, bond.rejoin_ability_id]:
						transition_actor = actor_id
						transition_ability = ability_id
		index += 1
	if not has_action and group_events.any(func(result: Dictionary) -> bool:
		return result.get("type", "") not in ["round_started", "round_finished", "turn", "tick", "cycle_completed", "enemy_chain_changed"]):
		_playback.tween_interval(clash_idle_seconds)


func _release_grip(actor_id: String) -> void:
	var animator: BattleFigureAnimator = _impact_animators.get(actor_id)
	if animator != null:
		animator.clear_grip()


func _is_close_up_result(event: Dictionary) -> bool:
	var kind := str(event.get("type", ""))
	if kind == "status_removed" and bool(event.get("immobilizes", false)):
		return false
	if kind in ["attack", "counter", "grip", "status_attempt"]:
		return true
	return not str(event.get("ability_id", "")).is_empty() and kind in [
		"heal", "block", "status_applied", "status_removed", "miss", "energy_restored",
		"energy_drained", "energy_barrier", "delayed_attack_prepared", "meditation_started", "resonance_applied"]


func _belongs_to_shot(first: Dictionary, next: Dictionary) -> bool:
	if next.get("actor_id") != first.get("actor_id"):
		return false
	if next.get("ability_id", "") == first.get("ability_id", "") and _is_close_up_result(next):
		return true
	return next.get("type") in ["hp_limit_changed", "block_consumed"] and str(next.get("ability_id", "")) in ["", str(first.get("ability_id", ""))]


func _is_area_result(event: Dictionary) -> bool:
	if event.get("type") not in ["attack", "status_attempt", "status_applied", "miss"]:
		return false
	if event.has("sweep_source_side") or bool(event.get("simultaneous_area", false)):
		return true
	var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
	return ability != null and ability.is_area_attack()


func _area_shot_end(events: Array[Dictionary], start: int) -> int:
	var first := events[start]
	var end := start
	for index in range(start + 1, events.size()):
		var event := events[index]
		if event.get("type") in ["action_start", "turn", "tick", "counter", "bond_form_changed", "turn_skipped", "round_started", "round_finished", "cycle_completed"]:
			break
		if _belongs_to_shot(first, event):
			end = index
		elif _is_close_up_result(event):
			break
		elif event.get("actor_id") == first.get("actor_id") and event.get("type") in ["status_removed", "energy_restored", "energy_drained"]:
			end = index
	return end


func _area_target_count(events: Array[Dictionary]) -> int:
	var targets: Dictionary = {}
	for event in events:
		if not _is_area_result(event):
			continue
		var target := str(event.get("target_id", ""))
		if not target.is_empty() and target != event.get("actor_id"):
			targets[_display_actor_id(target)] = true
	return targets.size()


func _is_enemy_action(event: Dictionary) -> bool:
	if _combat == null:
		return false
	var actor_id: String = str(event.get("actor_id", ""))
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	return actor != null and actor.team_id == "enemies" and actor_id not in _combat.battle_state.hero_ids()


func _queue_action_emblem(event: Dictionary) -> void:
	if not _is_enemy_action(event):
		return
	_playback.tween_callback(_show_clash_ability.bind(event))
	_playback.tween_method(_advance_action_emblem, 0.0, 1.0, action_emblem_seconds).set_trans(Tween.TRANS_LINEAR)
	_playback.tween_callback(_clear_action_emblem)


func _impact_config(event: Dictionary) -> BattleImpactProfile:
	var actor: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
	return _close_up.effects.catalog.impact_for(actor.profile if actor != null else null, event)


func _queue_close_up_action(events: Array[Dictionary]) -> void:
	if _is_area_result(events[0]) and _area_target_count(events) > 1:
		_queue_area_action(events)
		return
	var pause := 0.0
	for event in events:
		if event.get("type") in ["attack", "counter"]:
			var config := _impact_config(event)
			if config != null:
				pause = maxf(pause, config.contact_pause(event))
	pause = minf(pause, close_up_seconds)
	var active_seconds := close_up_seconds - pause
	_playback.tween_callback(_present_close_up.bind(events))
	if pause > 0.0:
		_playback.tween_method(_advance_close_up_effect, 0.0, pause, pause).set_trans(Tween.TRANS_LINEAR)
	if active_seconds > 0.0:
		_playback.tween_method(_advance_close_up_action.bind(events[0], pause, active_seconds), 0.0, 1.0, active_seconds).set_trans(Tween.TRANS_LINEAR)
	_playback.tween_callback(_finish_close_up)
	_playback.tween_callback(_resolve_close_up_outcomes.bind(events))


func _queue_area_action(events: Array[Dictionary]) -> void:
	var reaction_duration := area_reaction_seconds
	for event in events:
		if event.get("type") == "attack":
			var config := _impact_config(event)
			if config != null:
				reaction_duration = maxf(reaction_duration, config.effect_seconds)
		elif _close_up.effects.catalog.support_color(event).a > 0.0:
			reaction_duration = maxf(reaction_duration, _close_up.effects.catalog.support_seconds)
	_playback.tween_callback(_open_area_close_up.bind(events))
	_playback.tween_method(_advance_area_close_up, 0.0, 1.0, close_up_seconds).set_trans(Tween.TRANS_LINEAR)
	_playback.tween_callback(_present_area_reactions.bind(events))
	_playback.tween_method(_advance_area_reactions.bind(reaction_duration), 0.0, 1.0, reaction_duration).set_trans(Tween.TRANS_LINEAR)
	_playback.tween_callback(_finish_area_reactions)
	_playback.tween_callback(_resolve_close_up_outcomes.bind(events))


func _open_area_close_up(events: Array[Dictionary]) -> void:
	var action := events[0]
	for event in events:
		if event.get("type") == "attack":
			action = event
			break
	var actor: BattleFigureAnimator = _impact_animators.get(str(action.get("actor_id", "")))
	_area_close_up.begin_action(actor, action, not _is_enemy_action(action))


func _advance_area_close_up(progress: float) -> void:
	if _area_close_up.visible:
		_area_close_up.advance_attack(progress, _close_up.effects.catalog)


func _present_area_reactions(events: Array[Dictionary]) -> void:
	_area_close_up.dismiss()
	if not is_instance_valid(_impact_layer):
		return
	_area_effects = BattleCloseUpEffects.new()
	_area_effects.catalog = _close_up.effects.catalog
	_area_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_layer.add_child(_area_effects)
	var poses: Dictionary = {}
	var dodge_events: Dictionary = {}
	for event in events:
		var reaction := BattleFigureAnimator.reaction_state(event)
		if event.get("type") == "status_applied" and _is_area_result(event) and event.get("target_id") != event.get("actor_id"):
			reaction = BattleFigureAnimator.HURT
		var target: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", "")))
		if target != null and not reaction.is_empty() and poses.get(target) != BattleFigureAnimator.HURT:
			poses[target] = reaction
			if reaction == BattleFigureAnimator.DODGE:
				dodge_events[target] = event
	for target in poses:
		target.set_pose(poses[target])
	_contact_close_up(events)
	for target in poses:
		target.freeze_pose()
		var reaction := {"tint": target.figure.modulate, "position": target.figure.position}
		if poses[target] == BattleFigureAnimator.DODGE:
			var event: Dictionary = dodge_events[target]
			var source: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
			reaction["dodge_profile"] = _impact_config(event)
			reaction["moves_right"] = source == null or target.figure.position.x >= source.figure.position.x
		_area_reactions[target] = reaction
	for target_id in _area_damage_numbers:
		_show_attack_numbers(target_id, _area_damage_numbers[target_id])
	_area_damage_numbers.clear()


func _advance_area_reactions(progress: float, duration: float) -> void:
	if is_instance_valid(_area_effects):
		_area_effects.advance_contact(progress * duration)
	for target: BattleFigureAnimator in _area_reactions:
		var reaction: Dictionary = _area_reactions[target]
		target.figure.modulate = (reaction.tint as Color).lerp(target._idle_modulate, progress)
		var offset := Vector2.ZERO
		var dodge_profile := reaction.get("dodge_profile") as BattleImpactProfile
		if dodge_profile != null:
			offset = dodge_profile.dodge_offset(sin(progress * PI), target.visual_height(), bool(reaction.moves_right))
		elif is_instance_valid(_area_effects):
			offset = _area_effects.shake_for(target)
		target.figure.position = (reaction.position as Vector2) + offset


func _finish_area_reactions() -> void:
	for target: BattleFigureAnimator in _area_reactions:
		target.figure.position = _area_reactions[target].position
		target.reset()
	_area_reactions.clear()
	_area_damage_numbers.clear()
	if is_instance_valid(_area_effects):
		_area_effects.clear_effects()
		_area_effects.hide()
		_area_effects.queue_free()
	_area_effects = null


func _present_close_up(events: Array[Dictionary]) -> void:
	_open_close_up(events)
	_contact_close_up(events)


func _open_close_up(events: Array[Dictionary]) -> void:
	var actor_id := str(events[0].get("actor_id", ""))
	_close_up.begin_action(actor_id, _impact_animators, events, _is_enemy_action(events[0]))


func _contact_close_up(events: Array[Dictionary]) -> void:
	var sound_played := false
	for event in events:
		var kind := str(event.get("type", ""))
		if kind in ["attack", "counter"]:
			var config := _impact_config(event)
			_impact(event, config)
			if _close_up.visible and config != null:
				var target := _close_up.animator_for(str(event.get("target_id", "")))
				if _close_up.attacker_animator != null and target != null:
					sound_played = _close_up.effects.add_impact(_close_up.attacker_animator, target, event, config, not sound_played) or sound_played
			elif is_instance_valid(_area_effects) and config != null:
				var actor: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
				var target: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", "")))
				if actor != null and target != null:
					sound_played = _area_effects.add_impact(actor, target, event, config, not sound_played, true) or sound_played
		else:
			_display_phase_event(event)
			if _close_up.visible:
				_close_up.add_support(event)
			elif is_instance_valid(_area_effects):
				var target: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", event.get("actor_id", ""))))
				if target != null:
					_area_effects.add_support(target, event)
			if kind in ["energy_restored", "energy_drained", "energy_barrier", "delayed_attack_prepared", "meditation_started", "resonance_applied"] and _close_up.visible:
				var recipient_id := str(event.get("target_id", event.get("actor_id", "")))
				var recipient := _close_up.animator_for(recipient_id)
				var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
				if recipient != null and ability != null and ability.icon != null:
					_close_up.flash_status(recipient, ability.icon)
				var amount := int(event.get("amount", 0))
				if amount > 0 and kind == "energy_restored":
					_spawn_number(recipient_id, "+%d Эн." % amount, FloatingDamageNumbers.ARMOR_COLOR)
				elif amount > 0 and kind == "energy_drained":
					_spawn_number(recipient_id, "−%d Эн." % amount, FloatingDamageNumbers.ARMOR_COLOR)
					var restored := int(event.get("restored", 0))
					if restored > 0:
						_spawn_number(str(event.get("actor_id", "")), "+%d Эн." % restored, FloatingDamageNumbers.ARMOR_COLOR)
			if kind in ["grip", "status_attempt", "miss"]:
				if kind == "miss" or BattleImpactProfile.is_miss(event):
					_spawn_number(str(event.get("target_id", "")), "ПРОМАХ" if kind != "grip" else "УКЛОНЕНИЕ", Color("#83e7bb"))
			if kind == "grip" and not BattleImpactProfile.is_miss(event) and events.any(func(result: Dictionary) -> bool:
				return result.get("type") == "status_applied" and result.get("status_id") == event.get("status_id") and result.get("target_id") == event.get("target_id")):
				var holder: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
				if holder != null:
					holder.hold_grip(str(event.get("ability_id", "")))


func _advance_close_up_action(progress: float, event: Dictionary, pause: float, duration: float) -> void:
	if _close_up.visible:
		_close_up.advance_attack(progress, event)
	_advance_close_up_effect(pause + progress * duration)


func _advance_close_up_effect(seconds: float) -> void:
	if _close_up.visible:
		_close_up.advance_effects(seconds)


func _resolve_close_up_outcomes(events: Array[Dictionary]) -> void:
	for event in events:
		if event.get("type") not in ["attack", "counter"]:
			continue
		var target_id := str(event.get("target_id", ""))
		var defeated := BattleImpactProfile.is_lethal(event) and _figure_visual_defeated(target_id)
		if defeated:
			_mark_displayed_defeat(target_id)


func _finish_close_up() -> void:
	if is_instance_valid(_close_up) and _close_up.visible:
		_close_up.dismiss()
	if is_instance_valid(_area_close_up) and _area_close_up.visible:
		_area_close_up.dismiss()


func _show_clash_ability(event: Dictionary) -> void:
	if not _is_enemy_action(event):
		return
	_clear_action_emblem()
	if not is_instance_valid(_impact_layer):
		return
	var actor_id: String = str(event.get("actor_id", ""))
	var portrait: TextureRect = _impact_portraits.get(actor_id) as TextureRect
	if portrait == null:
		return
	var kind: String = str(event.get("type", ""))
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	var ability_id: String = str(event.get("ability_id", ""))
	var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id) if not ability_id.is_empty() else null
	if ability == null and kind not in ["attack", "counter"]:
		return
	_action_emblem = BattleActionEmblem.new()
	_impact_layer.add_child(_action_emblem)
	_action_emblem.configure(ability, actor, portrait, _impact_layer.size,
		"Контратака" if kind == "counter" else "Атака",
		BattleAbilitySlot.ATTACK_ICON,
		BattleActionEmblem.Effect.ATTACK)


func _advance_action_emblem(progress: float) -> void:
	if is_instance_valid(_action_emblem):
		_action_emblem.advance(progress)


func _clear_action_emblem() -> void:
	if is_instance_valid(_action_emblem):
		_action_emblem.hide()
		_action_emblem.queue_free()
	_action_emblem = null


func _update_impact_block_stance(actor_id: String, active: bool) -> void:
	var animator: BattleFigureAnimator = _impact_animators.get(actor_id)
	if animator != null:
		animator.update_status_pose("block", active)
	if _close_up.visible:
		var close_up_actor := _close_up.animator_for(actor_id)
		if close_up_actor != null and not _close_up.attack_poses_locked():
			close_up_actor.update_status_pose("block", active)


func _update_impact_status_pose(event: Dictionary, active: bool) -> void:
	var target_id := str(event.get("target_id", event.get("actor_id", "")))
	var animator: BattleFigureAnimator = _impact_animators.get(target_id)
	if animator != null:
		animator.update_status_pose(str(event.get("status_id", "")), active)
	if _close_up.visible:
		_close_up.apply_status(event, active)


func _display_phase_event(event: Dictionary) -> void:
	var actor_id: String = str(event.get("actor_id", ""))
	var kind: String = str(event.get("type", ""))
	# Удар записывается при контакте портретов, остальные события здесь.
	if kind not in ["attack", "counter"]:
		_emit_combat_event_log(event)
	match kind:
		"enemy_chain_changed":
			if actor_id == "enemy":
				_enemy_chain = _combat.battle_state.get_enemy().action_chain.duplicate()
				_enemy_revealed.clear()
				_enemy_played.clear()
				_refresh_enemy_slots()
			elif _extra_enemy_views.has(actor_id):
				(_extra_enemy_views[actor_id] as BattleActorCard).set_chain(_combat.battle_state.get_participant(actor_id))
		"tick":
			_conceal_enemy_actions()
			if _manual_started:
				var hero_slot: int = int(event.get("hero_slot", -1))
				_highlight_slots(hero_slot, int(event.get("enemy_slot", -1)))
			else:
				_highlight_slots(int(event.get("hero_slot", -1)), int(event.get("enemy_slot", -1)))
			if _support_enemy_view != null:
				var support_slot: int = int(event.get("support_slot", -1))
				var support: BattleParticipant = _combat.battle_state.get_participant(BattleState.SUPPORT_ENEMY_ID)
				if support != null:
					_support_enemy_view.highlight_cursor(support_slot)
		"turn":
			if _round_mode:
				var slot_index: int = int(event.get("slot_index", -1))
				if actor_id in _combat.battle_state.hero_ids():
					_select_hero_view(actor_id)
					for i in range(_sequence_slots.slot_count()):
						(_sequence_slots.slot_at(i) as BattleAbilitySlot).set_current(i == slot_index)
				elif actor_id == "enemy":
					for i in range(_enemy_sequence_slots.get_child_count()):
						(_enemy_sequence_slots.get_child(i) as BattleAbilitySlot).set_current(i == slot_index)
				elif _extra_enemy_views.has(actor_id):
					(_extra_enemy_views[actor_id] as BattleActorCard).highlight_cursor(slot_index)
				_round_turn_label.text = "Раунд %d" % int(event.get("round", 0))
		"action_start":
			# Враг показывает только исполняемый сейчас приём, не будущие.
			if actor_id == "enemy":
				var index: int = int(event.get("slot_index", -1))
				if index >= 0 and index < _enemy_chain.size():
					_enemy_revealed[index] = true
					_enemy_played[index] = true
					var slot: BattleAbilitySlot = _enemy_sequence_slots.get_child(index) as BattleAbilitySlot
					slot.reveal_enemy_action(AbilityCatalog.get_ability(str(event.get("ability_id", ""))),
						_combat.battle_state.get_enemy())
					slot.modulate = BattleAbilitySlot.SPENT_MODULATE
			elif _extra_enemy_views.has(actor_id):
				(_extra_enemy_views[actor_id] as BattleActorCard).reveal(int(event.get("slot_index", -1)), str(event.get("ability_id", "")))
		"block":
			var target_id: String = str(event.get("target_id", ""))
			var armor: int = int(event.get("armor", 0))
			_set_block_display(target_id, armor)
			_update_impact_block_stance(target_id, armor > 0)
			_flash_shield(target_id)
			if _close_up.visible:
				var close_up_actor := _close_up.animator_for(target_id)
				if close_up_actor != null:
					if not _close_up.attack_poses_locked() and close_up_actor.profile != null and close_up_actor.profile.status_poses.has("block"):
						close_up_actor.set_pose(BattleFigureAnimator.IDLE)
					_close_up.flash_status(close_up_actor, BattleAbilitySlot.DEFENSE_ICON)
					_spawn_number(target_id, "+%d" % armor, FloatingDamageNumbers.ARMOR_COLOR)
		"block_consumed", "block_expired":
			var target_id: String = str(event.get("target_id", ""))
			var armor: int = int(event.get("armor", 0))
			_set_block_display(target_id, armor)
			_update_impact_block_stance(target_id, armor > 0)
		"item_used":
			var hp: int = int(event.get("hp_after", 0))
			var maximum: int = int(event.get("hp_max", 0))
			if actor_id == "hero":
				_visible_hero_hp = hp
				_visible_hero_max = maximum
				_hero_health_meter.set_health(hp, maximum, true)
			elif _extra_hero_views.has(actor_id):
				_set_extra_hero_health(actor_id, hp, maximum)
			_set_display_energy(actor_id, int(event.get("energy_after", 0)))
			_result_text.text = str(event.get("message", ""))
		"heal":
			var healed := int(event.get("healed", 0))
			var healed_id := str(event.get("target_id", actor_id))
			if healed_id == "hero":
				_visible_hero_hp = int(event.get("hp_after", _visible_hero_hp + healed))
				_visible_hero_max = int(event.get("hp_max", _visible_hero_max))
				_hero_health_meter.set_health(_visible_hero_hp, _visible_hero_max, true)
			elif _extra_hero_views.has(healed_id):
				_set_extra_hero_health(healed_id, int(event.get("hp_after", int(_extra_hero_hp.get(healed_id, 0)) + healed)),
					int(event.get("hp_max", _extra_hero_max.get(healed_id, 0))))
			elif healed_id == "enemy":
				_visible_enemy_hp = int(event.get("hp_after", _visible_enemy_hp + healed))
				_visible_enemy_max = int(event.get("hp_max", _visible_enemy_max))
				_enemy_health_meter.set_health(_visible_enemy_hp, _visible_enemy_max, true)
			elif _extra_enemy_views.has(healed_id):
				_set_extra_enemy_health(healed_id, int(event.get("hp_after", int(_extra_enemy_hp.get(healed_id, 0)) + healed)), int(event.get("hp_max", _extra_enemy_max.get(healed_id, 0))))
			if healed > 0:
				_spawn_number(healed_id, "+%d" % healed, Color("#70d994"))
		"hp_limit_changed":
			var target_id: String = str(event.get("target_id", ""))
			var actual_hp: int = int(event.get("hp_after", 0))
			var actual_max: int = int(event.get("hp_max", 0))
			if target_id == "hero":
				_visible_hero_hp = actual_hp
				_visible_hero_max = actual_max
				_hero_health_meter.set_health(actual_hp, actual_max, true)
			elif _extra_hero_views.has(target_id):
				_set_extra_hero_health(target_id, actual_hp, actual_max)
			elif target_id == "enemy":
				_visible_enemy_hp = actual_hp
				_visible_enemy_max = actual_max
				_enemy_health_meter.set_health(actual_hp, actual_max, true)
				_clear_enemy_inspection_on_death(target_id, actual_hp)
			elif _extra_enemy_views.has(target_id):
				_set_extra_enemy_health(target_id, actual_hp, actual_max)
			_mark_displayed_defeat(target_id)
		"status_applied":
			_update_impact_status_pose(event, true)
			_apply_combat_stats_from_event(event)
			_status_presenter.flash(str(event.get("target_id", "")), str(event.get("status_id", "")))
		"status_removed":
			_update_impact_status_pose(event, false)
			_apply_combat_stats_from_event(event)
			_status_presenter.set_visible(str(event.get("target_id", "")), str(event.get("status_id", "")), false)
			if bool(event.get("immobilizes", false)):
				_release_grip(actor_id)
		"status_tick", "health_spent":
			var target_id: String = str(event.get("target_id", actor_id))
			var amount: int = int(event.get("damage", 0))
			if target_id == "hero":
				_visible_hero_hp -= amount
				_hero_health_meter.set_health(_visible_hero_hp, _visible_hero_max, true)
			elif _extra_hero_views.has(target_id):
				_set_extra_hero_health(target_id, int(_extra_hero_hp.get(target_id, 0)) - amount,
					int(_extra_hero_max.get(target_id, 0)))
			elif target_id == "enemy":
				_visible_enemy_hp -= amount
				_enemy_health_meter.set_health(_visible_enemy_hp, _visible_enemy_max, true)
				_clear_enemy_inspection_on_death(target_id, _visible_enemy_hp)
			elif _extra_enemy_views.has(target_id):
				_set_extra_enemy_health(target_id, int(_extra_enemy_hp.get(target_id, 0)) - amount, int(_extra_enemy_max.get(target_id, 0)))
			if amount > 0:
				_spawn_number(target_id, "−%d" % amount, Color("#ed4444"), 18.0)
			_mark_displayed_defeat(target_id)
		"cycle_completed":
			if actor_id == "enemy":
				_enemy_played.clear()
				for slot in _enemy_sequence_slots.get_children():
					(slot as BattleAbilitySlot).modulate = Color.WHITE
			elif _extra_enemy_views.has(actor_id):
				(_extra_enemy_views[actor_id] as BattleActorCard).reset_played()
		"failed":
			# Текущий слот коротко вспыхивает красным, без текстовых предупреждений.
			var slot_index: int = int(event.get("slot_index", -1))
			if not _extra_enemy_views.has(actor_id) and not _extra_hero_views.has(actor_id):
				var row: Container = _sequence_slots if actor_id == "hero" else _enemy_sequence_slots
				if slot_index >= 0 and slot_index < row.get_child_count():
					(row.get_child(slot_index) as BattleAbilitySlot).flash_empty()
		"resource_spent":
			if str(event.get("resource_id", "")) == "energy":
				_set_display_energy(actor_id, int(event.get("remaining", 0)))
		"energy_restored":
			_set_display_energy(str(event.get("target_id", actor_id)), int(event.get("remaining", 0)))
		"energy_drained":
			var target_id: String = str(event.get("target_id", ""))
			_set_display_energy(target_id, int(_visible_energy.get(target_id, 0)) - int(event.get("amount", 0)))
			_set_display_energy(actor_id, int(_visible_energy.get(actor_id, 0)) + int(event.get("restored", 0)))


func _emit_combat_event_log(event: Dictionary) -> void:
	var names: Dictionary = {}
	for id in _combat.battle_state.hero_ids():
		names[id] = _hero_name_for_id(id)
	for id in _combat.battle_state.enemy_ids():
		names[id] = _enemy_name_for_id(id)
	var message: String = BattleCombatLog.format_event(event, _hero_name_for_id("hero"), _enemy_name_for_id(_combat.battle_state.enemy_id), "", names)
	if _round_mode and str(event.get("type", "")) == "turn":
		message = "  Раунд %d · ход %s" % [int(event.get("round", 0)), str(names.get(str(event.get("actor_id", "")), ""))]
	if not message.is_empty():
		combat_log_line.emit(message)


func _impact(event: Dictionary, config: BattleImpactProfile = null) -> void:
	_emit_combat_event_log(event)
	var target_id: String = str(event.get("target_id", ""))
	var target: TextureRect = _impact_portraits.get(target_id) as TextureRect
	var close_up_actor := _close_up.animator_for(target_id) if _close_up.visible else null
	var in_close_up := close_up_actor != null
	if in_close_up:
		target = close_up_actor.figure
	var status_animator: BattleFigureAnimator = _impact_animators.get(target_id)
	if status_animator != null:
		status_animator.react_to_status_hit(event)
	var hp_damage: int = BattleImpactProfile.hp_damage(event)
	var equipment_only := bool(event.get("equipment_damage_only", false))
	var defense_damage: int = 0 if equipment_only else BattleImpactProfile.defense_damage(event)
	var numbers: Array[Dictionary] = []
	if event.has("energy_loss"):
		_set_display_energy(target_id, int(event.get("energy_after", 0)))
		if not BattleImpactProfile.is_miss(event):
			var energy_loss: int = int(event.energy_loss)
			var blocked: bool = bool(event.get("energy_strike_blocked", false))
			numbers.append({"text": "БЛОК" if blocked else "−%d Эн." % energy_loss, "ink": FloatingDamageNumbers.ARMOR_COLOR})
	if defense_damage > 0:
		numbers.append({"text": "−%d" % defense_damage, "ink": FloatingDamageNumbers.ARMOR_COLOR})
	if equipment_only and not BattleImpactProfile.is_miss(event) and int(event.get("armor_wear", {}).get("amount", 0)) > 0:
		numbers.append({"text": "−%d" % int(event.armor_wear.amount), "ink": Color("#d9b17a")})
	if hp_damage > 0:
		var critical: bool = BattleImpactProfile.is_critical(event)
		var text: String = ("КРИТ −%d" if critical else "−%d") % hp_damage
		var ink: Color = config.critical_color if critical and config != null else FloatingDamageNumbers.HEALTH_COLOR
		numbers.append({"text": text, "ink": ink})
	if numbers.is_empty():
		if bool(event.get("dodged", false)):
			numbers.append({"text": "УКЛОНЕНИЕ", "ink": Color("#83e7bb")})
		elif bool(event.get("missed", false)):
			numbers.append({"text": "ПРОМАХ", "ink": Color("#c1cad2")})
		elif BattleImpactProfile.is_block(event):
			numbers.append({"text": "БЛОК", "ink": FloatingDamageNumbers.ARMOR_COLOR})
		else:
			numbers.append({"text": "0", "ink": Color("#c1cad2")})
	if is_instance_valid(_area_effects):
		var visual_id := _display_actor_id(target_id)
		var combined: Array[Dictionary] = []
		if _area_damage_numbers.has(visual_id):
			combined = _area_damage_numbers[visual_id]
		combined.append_array(numbers)
		_area_damage_numbers[visual_id] = combined
	else:
		_show_attack_numbers(target_id, numbers)
	if target_id == "hero":
		_visible_hero_hp = int(event.get("hp_after", _visible_hero_hp - hp_damage))
		_visible_hero_max = int(event.get("hp_max", _visible_hero_max))
		_hero_health_meter.set_health(_visible_hero_hp, _visible_hero_max, true)
	elif _extra_hero_views.has(target_id):
		_set_extra_hero_health(target_id, int(event.get("hp_after", int(_extra_hero_hp.get(target_id, 0)) - hp_damage)),
			int(event.get("hp_max", _extra_hero_max.get(target_id, 0))))
	elif target_id == "enemy":
		_visible_enemy_hp = int(event.get("hp_after", _visible_enemy_hp - hp_damage))
		_visible_enemy_max = int(event.get("hp_max", _visible_enemy_max))
		_enemy_health_meter.set_health(_visible_enemy_hp, _visible_enemy_max, true)
		_clear_enemy_inspection_on_death(target_id, _visible_enemy_hp)
	elif _extra_enemy_views.has(target_id):
		_set_extra_enemy_health(target_id, int(event.get("hp_after", int(_extra_enemy_hp.get(target_id, 0)) - hp_damage)), int(event.get("hp_max", _extra_enemy_max.get(target_id, 0))))
	if target == null:
		return
	var actor: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
	var attack_pose := actor.action_pose(event) if actor != null else null
	if not in_close_up and is_instance_valid(_environment) and (attack_pose == null or not attack_pose.suppress_impact_visual):
		var visual_profile := config if config != null else _close_up.effects.catalog.impact
		var target_animator: BattleFigureAnimator = _impact_animators.get(target_id)
		var contact := target.get_global_transform() * (target.size * Vector2(0.5, 0.5))
		var ground := target.get_global_transform() * (target.size * Vector2(0.5, 0.75))
		if target_animator != null and is_instance_valid(_impact_layer):
			var pose := target_animator.current_pose
			contact = _impact_layer.get_global_transform() * target_animator.visible_point(pose.hit_anchor if pose != null else Vector2(0.5, 0.5))
			ground = _impact_layer.get_global_transform() * target_animator.visible_ground()
		var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
		var magical := int(event.get("damage_delivery", ability.damage_delivery if ability != null else AbilityDefinition.DamageDelivery.MELEE)) == AbilityDefinition.DamageDelivery.MAGIC
		_environment.contact_reaction(event, visual_profile, contact, ground, magical)
	if not in_close_up and not BattleImpactProfile.is_miss(event):
		if hp_damage > 0:
			target.modulate = Color("#ff6464")
		elif defense_damage > 0 or BattleImpactProfile.is_block(event):
			target.modulate = Color("#81c9ff")
		else:
			target.modulate = Color("#d0d5de")
	_apply_combat_stats_from_event(event)
	if event.has("active_block_after"):
		var remaining_block := int(event["active_block_after"])
		_set_block_display(target_id, remaining_block)
		if status_animator != null:
			status_animator.update_status_pose("block", remaining_block > 0)


func _show_attack_numbers(target_id: String, numbers: Array[Dictionary]) -> void:
	var previous: Variant = _attack_numbers.get(target_id)
	if is_instance_valid(previous):
		previous.hide()
		previous.queue_free()
	_attack_numbers[target_id] = _spawn_numbers(target_id, numbers)


func _flash_shield(actor_id: String) -> void:
	var icon: TextureRect = _impact_shields.get(actor_id) as TextureRect
	if icon == null or not is_instance_valid(icon):
		return
	var previous: Tween = _shield_flash_tweens.get(actor_id) as Tween
	if previous != null and previous.is_valid():
		previous.kill()
	icon.modulate = SHIELD_FLASH_COLOR
	icon.modulate.a = 0.0
	icon.scale = Vector2.ONE * SHIELD_FLASH_START_SCALE
	icon.show()
	var flash: Tween = create_tween()
	_shield_flash_tweens[actor_id] = flash
	flash.tween_property(icon, "modulate:a", 1.0, SHIELD_FLASH_IN_SECONDS)
	flash.parallel().tween_property(icon, "scale", Vector2.ONE * SHIELD_FLASH_PEAK_SCALE, SHIELD_FLASH_IN_SECONDS)
	flash.tween_property(icon, "modulate:a", 0.0, SHIELD_FLASH_OUT_SECONDS).set_trans(Tween.TRANS_CUBIC)
	flash.parallel().tween_property(icon, "scale", Vector2.ONE, SHIELD_FLASH_OUT_SECONDS)
	flash.tween_callback(icon.hide)


func _set_block_display(actor_id: String, amount: int) -> void:
	if _extra_hero_views.has(actor_id):
		(_extra_hero_views[actor_id] as BattleActorCard).set_block(amount)
		return
	if _extra_enemy_views.has(actor_id):
		(_extra_enemy_views[actor_id] as BattleActorCard).set_block(amount)
		return
	var value: Label = _hero_defense_value if actor_id == "hero" else _enemy_defense_value
	var icon: TextureRect = _hero_defense_icon if actor_id == "hero" else _enemy_defense_icon
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id) if _combat != null else null
	var armor: int = actor.effective_defense() if actor != null else 0
	value.text = "%d / %d" % [armor, amount] if amount > 0 else str(armor)
	value.tooltip_text = "Броня: %d\nАктивный блок: %d" % [armor, amount]
	icon.modulate = Color.WHITE if armor > 0 or amount > 0 else _defense_idle_color


func _spawn_number(actor_id: String, number: String, ink: Color, x_offset: float = 0) -> void:
	_spawn_numbers(actor_id, [{"text": number, "ink": ink}], x_offset)


func _spawn_numbers(actor_id: String, numbers: Array[Dictionary], x_offset: float = 0) -> Control:
	var close_up_actor := _close_up.animator_for(actor_id) if _close_up.visible else null
	if close_up_actor != null:
		var point := _close_up.effect_point(close_up_actor, Vector2(0.5, 0.0))
		return FloatingDamageNumbers.spawn(_close_up.effects, numbers, point.x + x_offset, point.y, Rect2(Vector2.ZERO, _close_up.effects.size))
	var portrait: TextureRect = _impact_portraits.get(actor_id) as TextureRect
	if portrait == null or _impact_layer == null:
		return null
	return FloatingDamageNumbers.spawn(_impact_layer, numbers, portrait.position.x + portrait.size.x * 0.5 + x_offset, portrait.position.y, _impact_field_rect)


func _exit_tree() -> void:
	_disconnect_hero_refresh()
	var audio := GameAudioManager.instance(get_tree())
	if is_instance_valid(audio):
		audio.end_battle_audio(self)
	if _playback != null and _playback.is_valid():
		_playback.kill()
	_impact_animators.clear()
	_restore_impact_originals()
	if _status_presenter != null:
		_status_presenter.clear_impact()
	if _impact_layer != null and is_instance_valid(_impact_layer):
		_impact_layer.free()
	_impact_layer = null
	_impact_portraits.clear()
	_impact_shields.clear()
	_attack_numbers.clear()
	_is_playing_back = false


func _after_phase_playback() -> void:
	_is_playing_back = false
	if _round_mode:
		_after_round_playback()
		return
	_refresh_formation_visuals()
	_refresh_accuracy_and_dodge()
	_refresh_energy_labels()
	_status_presenter.sync(_combat.battle_state.participants)
	_set_block_display("hero", _combat.battle_state.get_hero().block_armor)
	_set_block_display("enemy", _combat.battle_state.get_enemy().block_armor)
	_conceal_enemy_actions()
	_highlight_next_actions()
	if _support_enemy_view != null:
		var passive: BattleParticipant = _combat.battle_state.get_participant(BattleState.SUPPORT_ENEMY_ID)
		if passive != null:
			_support_enemy_view.highlight_cursor(passive.action_cursor)
			_support_enemy_view.refresh_health(passive)
	_visible_hero_max = _combat.hero.effective_max_health()
	_visible_enemy_max = _combat.enemy_max_health
	_hero_health_meter.set_health(_combat.hero.health, _visible_hero_max, true)
	_enemy_health_meter.set_health(_combat.enemy_health, _visible_enemy_max, true)
	if _combat.battle_state.get_enemy() != null and not _combat.battle_state.get_enemy().is_alive():
		_enemy_portrait.modulate = BattleFigureAnimator.DEFEATED_MODULATE
		BattleFigureLayout.set_idle_rig_playing(_enemy_portrait, false)
	if _combat.is_victory:
		combat_log_line.emit("Бой окончен: победа %s" % _hero_name_for_id("hero"))
		_refresh_active_turn_frame()
		_show_victory()
	elif _combat.is_defeat:
		combat_log_line.emit("Бой окончен: поражение %s" % _hero_name_for_id("hero"))
		_refresh_active_turn_frame()
		_show_defeat()
	else:
		_result_text.text = ""
		_refresh_phase_controls()


func _after_round_playback() -> void:
	var state: BattleState = _combat.battle_state
	_status_presenter.sync(state.participants)
	_refresh_accuracy_and_dodge()
	for actor_id in state.hero_ids() + state.enemy_ids():
		var actor: BattleParticipant = state.get_participant(actor_id)
		if actor == null:
			continue
		_set_block_display(actor_id, actor.block_armor)
		if _extra_hero_views.has(actor_id):
			_set_extra_hero_health(actor_id, actor.health, actor.max_health)
			var view: BattleActorCard = _extra_hero_views[actor_id] as BattleActorCard
			view.refresh_health(actor)
			view.refresh_stats(actor)
		elif _extra_enemy_views.has(actor_id):
			_set_extra_enemy_health(actor_id, actor.health, actor.max_health)
			var view: BattleActorCard = _extra_enemy_views[actor_id]
			view.refresh_health(actor)
			view.refresh_stats(actor)
			view.highlight_cursor(actor.action_cursor)
		elif actor_id == "hero":
			_visible_hero_hp = actor.health
			_visible_hero_max = actor.max_health
			_hero_health_meter.set_health(actor.health, actor.max_health, true)
			_hero_portrait.modulate = Color.WHITE if actor.is_alive() else BattleFigureAnimator.DEFEATED_MODULATE
		elif actor_id == "enemy":
			_visible_enemy_hp = actor.health
			_visible_enemy_max = actor.max_health
			_enemy_health_meter.set_health(actor.health, actor.max_health, true)
			_enemy_portrait.modulate = Color.WHITE if actor.is_alive() else BattleFigureAnimator.DEFEATED_MODULATE
	_sync_enemy_formation()
	_refresh_formation_visuals()
	_refresh_energy_labels()
	_round_event_cursor = state.events.size()
	var prepared_item := _prepared_item_playback
	_prepared_item_playback = false
	if _combat.is_victory:
		_refresh_active_turn_frame()
		_show_victory()
	elif _combat.is_defeat:
		_refresh_active_turn_frame()
		_show_defeat()
	else:
		_refresh_enemy_slots()
		_refresh_chain_slots()
		_refresh_round_controls()
		if not prepared_item:
			call_deferred("_continue_round_after_layout")


## При проигрывании показываем снимок результата события, а не конечное
## состояние уже рассчитанной фазы.
func _set_extra_hero_health(actor_id: String, health: int, maximum: int) -> void:
	_extra_hero_hp[actor_id] = health
	_extra_hero_max[actor_id] = maximum
	var view: BattleActorCard = _extra_hero_views.get(actor_id) as BattleActorCard
	if view != null:
		view.set_health(health, maximum)


func _set_extra_enemy_health(actor_id: String, health: int, maximum: int) -> void:
	_extra_enemy_hp[actor_id] = health
	_extra_enemy_max[actor_id] = maximum
	_clear_enemy_inspection_on_death(actor_id, health)
	if actor_id == BattleState.SUPPORT_ENEMY_ID:
		_visible_support_hp = health
		_visible_support_max = maximum
	var view: BattleActorCard = _extra_enemy_views.get(actor_id) as BattleActorCard
	if view != null:
		view.set_health(health, maximum)
	_refresh_mounted_details()


func _apply_combat_stats_from_event(event: Dictionary) -> void:
	if not event.has("dodge_after"):
		return
	var target_id: String = str(event.get("target_id", ""))
	if _extra_hero_views.has(target_id):
		(_extra_hero_views[target_id] as BattleActorCard).apply_event_stats(event)
	elif _extra_enemy_views.has(target_id):
		(_extra_enemy_views[target_id] as BattleActorCard).apply_event_stats(event)
	elif target_id == "hero":
		BattleAttributeTooltip.apply_event_stats(event, _hero_agility_value, _hero_dodge_value, _hero_accuracy_value, _hero_attack_value)
	elif target_id == "enemy":
		BattleAttributeTooltip.apply_event_stats(event, _enemy_agility_value, _enemy_dodge_value, _enemy_accuracy_value, _enemy_attack_value)


func _refresh_accuracy_and_dodge() -> void:
	if _combat == null:
		return
	var hero: BattleParticipant = _combat.battle_state.get_hero()
	var enemy: BattleParticipant = _combat.battle_state.get_enemy()
	if hero == null or enemy == null:
		return
	_refresh_attack_value(_hero_attack_value, hero)
	_refresh_attack_value(_enemy_attack_value, enemy)
	_refresh_equipment_status(_hero_durability_label, hero)
	if _hero_profile != null:
		_hero_profile.refresh_live_profile()
	_hero_strength_value.text = "%d" % hero.effective_strength()
	_enemy_strength_value.text = "%d" % enemy.effective_strength()
	_hero_agility_value.text = "%d" % hero.effective_agility()
	_enemy_agility_value.text = "%d" % enemy.effective_agility()
	_hero_dodge_value.text = "%d%%" % hero.dodge_percent()
	_hero_accuracy_value.text = "%d%%" % (BattleParticipant.PERCENT_SCALE + hero.accuracy_percent())
	_enemy_dodge_value.text = "%d%%" % enemy.dodge_percent()
	_enemy_accuracy_value.text = "%d%%" % (BattleParticipant.PERCENT_SCALE + enemy.accuracy_percent())
	_set_block_display("hero", hero.block_armor)
	_set_block_display("enemy", enemy.block_armor)
	for hero_id in _extra_hero_views:
		var view: BattleActorCard = _extra_hero_views[hero_id] as BattleActorCard
		if view.visible:
			view.refresh_stats(_combat.battle_state.get_participant(hero_id))
	for actor_id in _extra_enemy_views:
		(_extra_enemy_views[actor_id] as BattleActorCard).refresh_stats(_combat.battle_state.get_participant(actor_id))
	_touch_info.refresh_live_text()
	_hero_dodge_value.tooltip_text = "Собственное уклонение, без учёта меткости противника"
	_enemy_dodge_value.tooltip_text = "Собственное уклонение, без учёта меткости противника"
	_refresh_active_hero_card()


func _refresh_phase_controls() -> void:
	if _combat == null:
		return
	_refresh_accuracy_and_dodge()
	var stage: int = _combat.battle_state.flow.stage
	_refresh_chain_slots()
	_refresh_combat_items_button()
	_refresh_target_outlines()


func _highlight_manual_selection() -> void:
	if _sequence_slots == null:
		return
	for index in range(_sequence_slots.slot_count()):
		var selected: bool = index == _selected_manual_slot
		(_sequence_slots.slot_at(index) as BattleAbilitySlot).set_current(selected)


func _bind_target_portrait(portrait: TextureRect, actor_id: String) -> void:
	var slot := portrait.get_parent() as BattleActorView
	_figure_slots[portrait] = slot
	_target_portraits[actor_id] = portrait
	var outline: Panel = slot.target_outline
	outline.hide()
	if actor_id.begins_with("hero"):
		_target_outlines[actor_id] = outline


func _open_hero_profile(actor_id: String) -> void:
	if _combat == null or not _combat.battle_state.hero_ids().has(actor_id):
		return
	var source: HeroState = _combat.hero_sources.get(actor_id) as HeroState
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	if source == null or actor == null:
		return
	_touch_target_preview.clear()
	_refresh_target_outlines()
	_hero_profile.open_for(source, actor, true)
	_hero_profile.move_to_front()


func _on_inspection_long_press() -> void:
	if _target_touch_index < 0 or _target_touch_actor_id.is_empty():
		return
	_inspection_triggered = true
	_open_hero_profile(_target_touch_actor_id)


func _clear_target_touch() -> void:
	if is_instance_valid(_inspection_timer):
		_inspection_timer.stop()
	_target_touch_index = -1
	_target_touch_actor_id = ""
	_target_touch_selection.clear()
	_inspection_triggered = false


func _on_actor_slot_input(event: InputEvent, actor_id: String, slot: BattleFigureSlot) -> void:
	if _combat == null or _hero_profile.visible or _item_picker.visible or _touch_info.is_open():
		return
	var pressed: bool = false
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_RIGHT and actor_id in _combat.battle_state.hero_ids():
			_open_hero_profile(actor_id)
			get_viewport().set_input_as_handled()
			return
		pressed = mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_claimed_touch_press_serial = _touch_press_serial
			get_viewport().set_input_as_handled()
			if _active_touch_indices.size() != 1 or not _active_touch_indices.has(touch.index):
				return
			_clear_target_touch()
			_target_touch_index = touch.index
			_target_touch_actor_id = actor_id
			_target_touch_selection = _targeting_selection()
			if actor_id in _combat.battle_state.hero_ids():
				_inspection_timer.start()
			return
		if touch.index != _target_touch_index or actor_id != _target_touch_actor_id:
			return
		get_viewport().set_input_as_handled()
		var accepted := not touch.canceled and not _inspection_triggered and slot.has_hit_point(touch.position) and _target_touch_selection == _targeting_selection()
		_clear_target_touch()
		if not accepted:
			_cancel_target_touch()
			return
		pressed = true
	else:
		return
	if pressed and actor_id in _combat.battle_state.enemy_ids():
		_pin_enemy_inspection(actor_id)
	if _round_mode:
		if not pressed or _is_playing_back:
			return
		var current_id: String = _round_next_actor()
		if current_id not in _combat.battle_state.hero_ids():
			return
		var ability: AbilityDefinition = _selected_round_ability()
		if ability != null and (current_id != _selected_hero_id or not AbilityCatalog.round_hero_unavailable_reason(_combat.battle_state.get_participant(current_id), ability.ability_id).is_empty()):
			_selected_round_ability_id = ""
			_refresh_chain_slots()
			return
		if ability != null and _combat.battle_state.create_context().target_ids(current_id, ability).has(actor_id):
			get_viewport().set_input_as_handled()
			if _confirm_target_selection(current_id, ability, actor_id, event is InputEventScreenTouch):
				_execute_round_turn(actor_id, _selected_round_ability_id)
			return
		_touch_target_preview.clear()
		_refresh_target_outlines()
		if _selected_round_ability_id.is_empty() and actor_id in _combat.battle_state.hero_ids():
			_select_hero_view(actor_id)
		return
	if not pressed or not _manual_started or _selected_manual_slot < 0 or _is_playing_back:
		return
	var ability: AbilityDefinition = AbilityCatalog.get_ability(_hero_chain[_selected_manual_slot])
	if not _combat.battle_state.create_context().target_ids("hero", ability).has(actor_id):
		_touch_target_preview.clear()
		_refresh_target_outlines()
		return
	get_viewport().set_input_as_handled()
	if _confirm_target_selection("hero", ability, actor_id, event is InputEventScreenTouch):
		_play_selected_manual_action(actor_id)


func _confirm_target_selection(source_id: String, ability: AbilityDefinition, target_id: String, touch: bool) -> bool:
	if not touch or not ability.is_area_attack():
		_touch_target_preview.clear()
		return true
	var affected := _combat.battle_state.create_context().preview_affected_targets(source_id, target_id, ability)
	var visual_targets: Dictionary = {}
	for id in affected:
		visual_targets[_display_actor_id(id)] = true
	if visual_targets.size() <= 1:
		_touch_target_preview.clear()
		return true
	var selection := {"source": source_id, "ability": ability.ability_id, "target": target_id, "affected": affected}
	if _touch_target_preview == selection:
		_touch_target_preview.clear()
		_refresh_target_outlines()
		return true
	_touch_target_preview = selection
	_refresh_target_outlines()
	return false


func _queue_target_preview_refresh() -> void:
	_refresh_target_outlines.call_deferred()


func _targeting_selection() -> Dictionary:
	if _combat == null or not is_visible_in_tree() or _is_playing_back or _combat.is_victory or _combat.is_defeat or (is_instance_valid(_item_picker) and _item_picker.visible) or (is_instance_valid(_hero_profile) and _hero_profile.visible) or (is_instance_valid(_touch_info) and _touch_info.is_open()):
		return {}
	if _round_mode:
		var actor_id := _round_next_actor()
		var ability := _selected_round_ability()
		if ability != null and actor_id == _selected_hero_id and actor_id in _combat.battle_state.hero_ids() and AbilityCatalog.round_hero_unavailable_reason(_combat.battle_state.get_participant(actor_id), ability.ability_id).is_empty():
			return {"source": actor_id, "ability": ability}
	elif _manual_started and _selected_manual_slot >= 0 and _selected_manual_slot < _hero_chain.size() and _combat.battle_state.flow.stage != BattleFlow.Stage.FINISHED:
		var ability := AbilityCatalog.get_ability(_hero_chain[_selected_manual_slot])
		if ability != null:
			return {"source": "hero", "ability": ability}
	return {}


func _hovered_target(valid_targets: Array[String]) -> String:
	var hovered := get_viewport().gui_get_hovered_control()
	if not is_instance_valid(hovered):
		return ""
	for id in valid_targets:
		var portrait := _target_portraits.get(id) as TextureRect
		if portrait == null or not portrait.is_visible_in_tree():
			continue
		var slot := _figure_slots.get(portrait) as Control
		if is_instance_valid(slot) and (hovered == slot or slot.is_ancestor_of(hovered)):
			return id
	return ""


func _refresh_target_outlines() -> void:
	if not is_inside_tree():
		return
	var valid_targets: Array[String] = []
	_target_preview_marks.clear()
	var selection := _targeting_selection()
	if selection.is_empty():
		_touch_target_preview.clear()
	else:
		var context := _combat.battle_state.create_context()
		var source_id: String = selection.source
		var ability: AbilityDefinition = selection.ability
		valid_targets = context.target_ids(source_id, ability)
		if _touch_target_preview.get("source") != source_id or _touch_target_preview.get("ability") != ability.ability_id or not valid_targets.has(str(_touch_target_preview.get("target", ""))):
			_touch_target_preview.clear()
		var target_id := str(_touch_target_preview.get("target", "")) if _touch_targeting else _hovered_target(valid_targets)
		if not target_id.is_empty():
			var affected := context.preview_affected_targets(source_id, target_id, ability)
			if _touch_targeting and _touch_target_preview.get("affected") != affected:
				_touch_target_preview.clear()
				affected.clear()
			for id in affected:
				var visual_id := _display_actor_id(id)
				var tint := attack_target_tint if ability.target == AbilityDefinition.Target.ENEMY else Color.WHITE
				if not bool(affected[id]):
					tint.a *= possible_target_alpha
				if not _target_preview_marks.has(visual_id) or tint.a > (_target_preview_marks[visual_id] as Color).a:
					_target_preview_marks[visual_id] = tint
	for actor_id in _target_portraits:
		var valid := valid_targets.has(str(actor_id))
		var outline := _target_outlines.get(actor_id) as Panel
		if outline != null:
			outline.visible = valid
		var portrait: TextureRect = _target_portraits[actor_id]
		var cursor := Control.CURSOR_POINTING_HAND if valid else Control.CURSOR_ARROW
		portrait.mouse_default_cursor_shape = cursor
		(_figure_slots[portrait] as BattleFigureSlot).mouse_default_cursor_shape = cursor
	_refresh_turn_markers()


func _show_victory() -> void:
	_result_text.text = "ПОБЕДА!"
	_finish_battle(true)


func _show_defeat() -> void:
	_result_text.text = "ПОРАЖЕНИЕ"
	_finish_battle(false)


func _finish_battle(won: bool) -> void:
	_show_turn_frame("")
	var ending: Tween = create_tween()
	ending.tween_interval(0.6)
	ending.tween_property(self, "modulate:a", 0.0, 0.25)
	if won:
		ending.tween_callback(_emit_victory)
	else:
		ending.tween_callback(_emit_defeat)


func _emit_victory() -> void:
	battle_won.emit()


func _emit_defeat() -> void:
	battle_lost.emit()
