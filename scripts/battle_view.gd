class_name BattleView
extends Control

const ACTOR_CARD_SCENE = preload("res://scenes/ui/battle/components/battle_actor_card.tscn")

## Боевая сцена использует ту же шкалу здоровья, что и экран исследования.
## Сведения о здоровье, атаке и блоке берутся из CombatSession/HeroState.
signal battle_won
signal battle_lost
signal combat_log_line(message: String)
signal item_use_requested(item_id: String)

@onready var _hero_health_meter: HealthMeter = $OuterMargin/Main/Battlefield/HeroSide/HeroParty/HeroCard/HeroMargin/HeroColumn/HeroHealthMeter
@onready var _enemy_health_meter: HealthMeter = $OuterMargin/Main/Battlefield/EnemySide/EnemyParty/EnemyCard/EnemyMargin/EnemyStack/EnemyColumn/EnemyHealthMeter
@onready var _hero_portrait: TextureRect = $OuterMargin/Main/Battlefield.get_node("%HeroPortrait")
@onready var _hero_attack_value: Label = $OuterMargin/Main/Battlefield.get_node("%HeroAttackValue")
@onready var _hero_strength_value: Label = $OuterMargin/Main/Battlefield.get_node("%HeroStrengthValue")
@onready var _hero_agility_value: Label = $OuterMargin/Main/Battlefield.get_node("%HeroAgilityValue")
@onready var _hero_dodge_value: Label = $OuterMargin/Main/Battlefield.get_node("%HeroDodgeValue")
@onready var _hero_accuracy_value: Label = $OuterMargin/Main/Battlefield.get_node("%HeroAccuracyValue")
@onready var _hero_defense_icon: TextureRect = $OuterMargin/Main/Battlefield.get_node("%HeroDefenseIcon")
@onready var _hero_defense_value: Label = $OuterMargin/Main/Battlefield.get_node("%HeroDefenseValue")
@onready var _enemy_attack_value: Label = $OuterMargin/Main/Battlefield.get_node("%EnemyAttackValue")
@onready var _enemy_strength_value: Label = $OuterMargin/Main/Battlefield.get_node("%EnemyStrengthValue")
@onready var _enemy_agility_value: Label = $OuterMargin/Main/Battlefield.get_node("%EnemyAgilityValue")
@onready var _enemy_dodge_value: Label = $OuterMargin/Main/Battlefield.get_node("%EnemyDodgeValue")
@onready var _enemy_accuracy_value: Label = $OuterMargin/Main/Battlefield.get_node("%EnemyAccuracyValue")
@onready var _enemy_defense_value: Label = $OuterMargin/Main/Battlefield.get_node("%EnemyDefenseValue")
@onready var _enemy_defense_icon: TextureRect = $OuterMargin/Main/Battlefield.get_node("%EnemyDefenseIcon")
@onready var _enemy_portrait: TextureRect = $OuterMargin/Main/Battlefield.get_node("%EnemyPortrait")
@onready var _combat_items_button: Button = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/Actions/CombatItemsButton
@onready var _result_text: Label = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/Actions/ResultText
@onready var _active_hero_card: BattleActiveHeroCard = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActiveHeroCard
@onready var _bottom_layout: BoxContainer = $OuterMargin/Main/BottomPanel.get_node("%BottomLayout")
@onready var _compact_hud_row: HBoxContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/CompactHudRow
@onready var _enemy_hud: VBoxContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/EnemyHud
@onready var _actions_column: VBoxContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn
@onready var _sequence_slots: BattleAbilityBar = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/SequenceSides/SequenceScroll/SequenceSlots
@onready var _sequence_scroll: ScrollContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/SequenceSides/SequenceScroll
@onready var _enemy_sequence_slots: HBoxContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/EnemyHud/EnemySequenceScroll/EnemySequenceSlots
@onready var _enemy_sequence_scroll: ScrollContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/EnemyHud/EnemySequenceScroll
@onready var _active_enemy_card: BattleActiveHeroCard = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/EnemyHud/ActiveEnemyCard
@onready var _enemy_abilities: HBoxContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/EnemyHud/EnemyAbilitiesScroll/EnemyAbilities
@onready var _environment: BattleEnvironment = $BattleEnvironment
@onready var _battlefield: HBoxContainer = $OuterMargin/Main/Battlefield
@onready var _hero_party: HBoxContainer = $OuterMargin/Main/Battlefield/HeroSide/HeroParty
@onready var _enemy_party: HBoxContainer = $OuterMargin/Main/Battlefield/EnemySide/EnemyParty
@onready var _main_enemy_card: PanelContainer = $OuterMargin/Main/Battlefield/EnemySide/EnemyParty/EnemyCard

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
var _ground_spacers: Array[Control] = []
var _formation_placeholders: Dictionary[Control, Control] = {}
var _formation_edge_spacers: Dictionary[Control, Control] = {}
var _environment_id: String = BattleEnvironmentCatalog.DEFAULT_ID
var _active_impact_effect: BattleImpactEffect
var _impact_shake: Vector2 = Vector2.ZERO
var _impact_reference_height: float = 0.0
var _action_emblem: BattleActionEmblem
var _impact_portraits: Dictionary = {}
var _impact_animators: Dictionary = {}
var _grip_visuals: Dictionary = {}
var _impact_idle: Dictionary = {}
var _impact_origin: Dictionary = {}
var _impact_shields: Dictionary = {}
var _attack_numbers: Dictionary = {}
var _shield_flash_tweens: Dictionary = {}
var _status_presenter: BattleStatusPresenter
var _support_enemy_view: BattleSupportEnemyView
var _extra_enemy_views: Dictionary = {}
var _extra_enemy_hp: Dictionary = {}
var _extra_enemy_max: Dictionary = {}
var _bond_landing_preview: BattleFigureAnimator
var _mounted_display: bool = false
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
var _support_hero_view: BattleSupportEnemyView
var _extra_hero_views: Dictionary = {}
var _turn_frame_overlays: Dictionary = {}
var _extra_hero_hp: Dictionary = {}
var _extra_hero_max: Dictionary = {}
var _hero_energy_label: Label
var _hero_durability_label: Label
var _hero_profile: BattleArsenalView
var _inspection_timer: Timer
var _inspection_touch_index: int = -1
var _inspection_actor_id: String = ""
var _inspection_touch_position: Vector2 = Vector2.ZERO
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

@export var impact_profile: BattleImpactProfile = preload("res://combat_visuals/impact.tres")
@export var melee_choreography: BattleMeleeChoreography = preload("res://combat_visuals/melee_choreography.tres")
@export_range(0.0, 2.0, 0.01) var clash_tick_seconds: float = 0.20
@export_range(0.0, 2.0, 0.01) var clash_action_start_seconds: float = 0.08
@export_range(0.1, 2.0, 0.01) var action_emblem_seconds: float = 0.65
@export_range(0.0, 2.0, 0.01) var clash_windup_seconds: float = 0.20
@export_range(0.0, 2.0, 0.01) var clash_impact_seconds: float = 0.13
@export_range(0.0, 2.0, 0.01) var clash_hold_seconds: float = 0.46
@export_range(0.0, 2.0, 0.01) var clash_recover_seconds: float = 0.27
@export_range(0.0, 2.0, 0.01) var clash_idle_seconds: float = 0.40
@export_range(0.0, 1.0, 0.01) var clash_recoil_fraction: float = 0.18
@export_range(0.0, 1.0, 0.01) var clash_contact_overlap_fraction: float = 0.14
@export_range(0.0, 0.5, 0.01) var clash_hurt_recoil_fraction: float = 0.06
@export_range(1.0, 1.2, 0.01) var clash_strike_scale: float = 1.03



func _ready() -> void:
	$OuterMargin.z_index = BattleEnvironment.DrawOrder.HUD
	_environment.set_profile(BattleEnvironmentCatalog.get_profile(_environment_id))
	($OuterMargin/Main/BottomPanel as Control).item_rect_changed.connect(_layout_environment)
	resized.connect(_layout_environment)
	_layout_environment()
	_hero_health_meter.set_heart_visible(false)
	_enemy_health_meter.set_heart_visible(false)
	_hero_health_meter.set_battle_style(BattleResourceBar.Kind.HERO_HEALTH)
	_enemy_health_meter.set_battle_style(BattleResourceBar.Kind.MONSTER_HEALTH)
	for meter in [_hero_health_meter, _enemy_health_meter]:
		(meter.get_parent() as VBoxContainer).add_theme_constant_override("separation", 2)
	(_enemy_portrait.get_parent() as VBoxContainer).add_theme_constant_override("separation", 3)
	_sequence_scroll.resized.connect(_resize_chain_slots)
	($OuterMargin/Main/BottomPanel as Control).resized.connect(_refresh_bottom_layout)
	_combat_items_button.pressed.connect(_on_combat_items_pressed)
	_combat_items_button.icon = StatIconCatalog.icon("potion")
	_combat_items_button.tooltip_text = "Боевые зелья"
	_combat_items_button.disabled = true
	_build_combat_item_picker()
	_touch_info = TouchInfoOverlay.new()
	add_child(_touch_info)
	_item_picker.info_requested.connect(_touch_info.show_text)
	_active_hero_card.stat_info_requested.connect(_touch_info.show_text)
	_active_enemy_card.stat_info_requested.connect(_touch_info.show_text)
	_active_enemy_card.mirror_portrait()
	_active_enemy_card.reserve_stat_space()
	_sequence_slots.align_left = true
	for label in [_hero_strength_value, _enemy_strength_value]:
		label.tooltip_text = BattleAttributeTooltip.strength_description()
	for label in [_hero_agility_value, _enemy_agility_value]:
		label.tooltip_text = BattleAttributeTooltip.agility_description()
	for label in [_hero_accuracy_value, _enemy_accuracy_value]:
		label.tooltip_text = BattleAttributeTooltip.accuracy_description()
	_touch_info.attach_tap(_hero_strength_value, func() -> String: return _hero_strength_value.tooltip_text)
	_touch_info.attach_tap(_enemy_strength_value, func() -> String: return _enemy_strength_value.tooltip_text)
	_touch_info.attach_tap(_hero_agility_value, func() -> String: return _hero_agility_value.tooltip_text)
	_touch_info.attach_tap(_enemy_agility_value, func() -> String: return _enemy_agility_value.tooltip_text)
	_touch_info.attach_tap(_hero_dodge_value, func() -> String: return _hero_dodge_value.tooltip_text)
	_touch_info.attach_tap(_enemy_dodge_value, func() -> String: return _enemy_dodge_value.tooltip_text)
	_touch_info.attach_tap(_hero_accuracy_value, func() -> String: return "Меткость\n" + _hero_accuracy_value.text + " — итоговая меткость героя\n" + _hero_accuracy_value.tooltip_text)
	_touch_info.attach_tap(_enemy_accuracy_value, func() -> String: return "Меткость\n" + _enemy_accuracy_value.text + " — итоговая меткость противника\n" + _enemy_accuracy_value.tooltip_text)
	_status_presenter = BattleStatusPresenter.new(self)
	_status_presenter.info_requested.connect(_on_status_info_requested)
	_status_presenter.setup({"hero": _hero_portrait, "enemy": _enemy_portrait})
	_support_enemy_view = ACTOR_CARD_SCENE.instantiate() as BattleSupportEnemyView
	_support_enemy_view.info_requested.connect(_touch_info.show_text)
	_support_enemy_view.name = "SupportEnemy"
	_support_enemy_view.theme = _main_enemy_card.theme
	_enemy_party.add_child(_support_enemy_view)
	_support_enemy_view.hide()
	_extra_enemy_views[BattleState.SUPPORT_ENEMY_ID] = _support_enemy_view
	for index in range(3, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS + 1):
		var view := ACTOR_CARD_SCENE.instantiate() as BattleSupportEnemyView
		view.name = "Enemy%d" % index
		view.theme = _main_enemy_card.theme
		view.info_requested.connect(_touch_info.show_text)
		_enemy_party.add_child(view)
		view.hide()
		_extra_enemy_views["enemy_%d" % index] = view
	_build_hero_party()
	for card in _extra_hero_views.values():
		(card as BattleSupportEnemyView).attach_durability_info(_touch_info)
	_create_formation_placeholders()
	_create_ground_spacers()
	_build_round_controls()
	_hero_profile = preload("res://scenes/ui/battle/components/battle_arsenal_view.tscn").instantiate() as BattleArsenalView
	_hero_profile.name = "HeroProfile"
	_hero_profile.z_index = 30
	add_child(_hero_profile)
	_inspection_timer = Timer.new()
	_inspection_timer.one_shot = true
	_inspection_timer.wait_time = LONG_PRESS_SECONDS
	_inspection_timer.timeout.connect(_on_inspection_long_press)
	add_child(_inspection_timer)
	_bind_target_portrait(_hero_portrait, "hero")
	_bind_target_portrait(_enemy_portrait, "enemy")
	_register_turn_frame("hero", _hero_portrait)
	_register_turn_frame("enemy", _enemy_portrait)
	for actor_id in _extra_enemy_views:
		var view: BattleSupportEnemyView = _extra_enemy_views[actor_id]
		_bind_target_portrait(view.portrait_node(), actor_id)
		_register_turn_frame(actor_id, view.portrait_node())
		_status_presenter.setup({actor_id: view.portrait_node()})
	for actor_id in _extra_hero_views.keys():
		var extra_view: BattleSupportEnemyView = _extra_hero_views[actor_id] as BattleSupportEnemyView
		_register_turn_frame(actor_id, extra_view.portrait_node())
		_bind_target_portrait(extra_view.portrait_node(), actor_id)
		_status_presenter.setup({actor_id: extra_view.portrait_node()})
	_enemy_health_meter.get_node("HealthColumn/HealthBar").custom_minimum_size.x = 0.0
	_hero_health_meter.get_node("HealthColumn/HealthBar").custom_minimum_size.x = 0.0
	_battlefield.resized.connect(_layout_party_cards)
	($OuterMargin/Main/BottomPanel as Control).resized.connect(_layout_party_cards)
	resized.connect(_resize_battle_margins)
	resized.connect(_refresh_bottom_layout)
	resized.connect(_resize_chain_slots)
	resized.connect(_layout_party_cards)
	visibility_changed.connect(_layout_party_cards)
	_resize_battle_margins()
	_refresh_bottom_layout()
	_layout_party_cards()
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
		var view: BattleSupportEnemyView = _extra_hero_views.get(actor_id, _extra_enemy_views.get(actor_id)) as BattleSupportEnemyView
		if view != null:
			view.set_energy_text(caption, amount)
	if _mounted_display and actor_id == _combat.battle_state.bond_commander_id:
		_mounted_commander_energy = caption
		_refresh_mounted_details()


func _build_hero_party() -> void:
	var hero_card: PanelContainer = $OuterMargin/Main/Battlefield/HeroSide/HeroParty/HeroCard
	hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_card.mouse_filter = Control.MOUSE_FILTER_PASS
	hero_card.gui_input.connect(_on_target_portrait_input.bind("hero"))
	_support_hero_view = ACTOR_CARD_SCENE.instantiate() as BattleSupportEnemyView
	_support_hero_view.show_equipment_durability = true
	_support_hero_view.name = "SecondHero"
	_support_hero_view.theme = hero_card.theme
	_support_hero_view.info_requested.connect(_touch_info.show_text)
	_hero_party.add_child(_support_hero_view)
	_support_hero_view.mouse_filter = Control.MOUSE_FILTER_PASS
	_support_hero_view.gui_input.connect(_on_target_portrait_input.bind("hero_2"))
	_support_hero_view.hide()
	_extra_hero_views["hero_2"] = _support_hero_view
	for index in [3, 4]:
		var extra_view := ACTOR_CARD_SCENE.instantiate() as BattleSupportEnemyView
		extra_view.show_equipment_durability = true
		extra_view.name = "Hero%d" % index
		extra_view.theme = hero_card.theme
		extra_view.info_requested.connect(_touch_info.show_text)
		_hero_party.add_child(extra_view)
		extra_view.mouse_filter = Control.MOUSE_FILTER_PASS
		extra_view.gui_input.connect(_on_target_portrait_input.bind("hero_%d" % index))
		extra_view.hide()
		_extra_hero_views["hero_%d" % index] = extra_view
	_hero_energy_label = _hero_health_meter.get_parent().get_node("HeroEnergy")
	_hero_durability_label = _hero_health_meter.get_parent().get_node("HeroDurability")
	_touch_info.attach_tap(_hero_durability_label, func() -> String: return "Прочность\n" + _hero_durability_label.tooltip_text if _hero_durability_label.visible else "", true)
	_enemy_energy_label = _enemy_health_meter.get_parent().get_node("EnemyEnergy")
	_mounted_details = _enemy_health_meter.get_parent().get_node("MountedDetails")


func _equalize_hero_cards() -> void:
	_fit_party_cards(_hero_party, _hero_portrait, _hero_health_meter, _hero_energy_label)


func set_environment_id(id: String) -> void:
	var profile := BattleEnvironmentCatalog.get_profile(id)
	_environment_id = profile.environment_id
	if is_instance_valid(_environment):
		_environment.set_profile(profile)
		_layout_environment()


func _layout_environment() -> void:
	var bottom: Control = $OuterMargin/Main/BottomPanel
	var bottom_y := (get_global_transform().affine_inverse() * bottom.global_position).y if bottom.visible else size.y
	_environment.set_stage_rect(Rect2(Vector2.ZERO, Vector2(size.x, clampf(bottom_y, 0.0, size.y))))
	_sync_figure_shadows()
	_place_parties_on_ground()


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


func _resize_battle_margins() -> void:
	var margins: MarginContainer = $OuterMargin
	var vertical := clampi(roundi(size.y * 0.025), 10, 20)
	for edge in ["margin_top", "margin_bottom"]:
		margins.add_theme_constant_override(edge, vertical)
	($OuterMargin/Main as VBoxContainer).add_theme_constant_override("separation", clampi(roundi(size.y * 0.02), 8, 18))


func _layout_party_cards() -> void:
	_clear_grip_visuals()
	_battlefield.add_theme_constant_override("separation", clampi(roundi(size.x * 0.045), 24, 88))
	for party in [_hero_party, _enemy_party]:
		(party.get_parent() as VBoxContainer).alignment = BoxContainer.ALIGNMENT_BEGIN
	_equalize_hero_cards()
	_equalize_enemy_cards()
	_place_parties_on_ground()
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
		var target_animator := BattleFigureAnimator.new(target, _figure_profiles.get(target), target.get_node_or_null("CombatIdleViewport") as SubViewport)
		target_animator.home = source.position + target.global_position - source.global_position
		var pose_set: CombatVisualPoseSet = animator.profile.ability_poses.get(grip.ability_id)
		if pose_set == null or pose_set.melee_choreography == null:
			animator.dispose()
			target_animator.dispose()
			continue
		var return_home := animator.home
		source.position = animator.melee_contact(target_animator, {"ability_id": grip.ability_id}, pose_set.melee_choreography)
		animator.hold_grip(grip.ability_id, return_home)
		_grip_visuals[actor_id] = animator
		target_animator.dispose()
	for actor_id in context.participants:
		var actor: BattleParticipant = context.get_participant(actor_id)
		if actor == null or not actor.is_alive():
			continue
		var source := _portrait_for_id(actor_id)
		if source == null or not _figure_profiles.has(source):
			continue
		var profile: CombatVisualProfile = _figure_profiles.get(source)
		if profile == null:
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
				animator.hold_grip(held_ability_id, animator.home)
		animator.set_status_poses(visual_statuses)


func _create_formation_placeholders() -> void:
	for party in [_hero_party, _enemy_party]:
		for card in party.get_children():
			var placeholder := Control.new()
			placeholder.name = "EmptySlot%d" % (_formation_placeholders.size() + 1)
			placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			placeholder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			placeholder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			party.add_child(placeholder)
			party.move_child(placeholder, card.get_index() + 1)
			placeholder.visible = not card.visible
			_formation_placeholders[card] = placeholder
		var edge := Control.new()
		edge.name = "FormationInset"
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.hide()
		party.add_child(edge)
		if party == _hero_party:
			party.move_child(edge, 0)
		_formation_edge_spacers[party] = edge


func _create_ground_spacers() -> void:
	for party in [_hero_party, _enemy_party]:
		var side: VBoxContainer = party.get_parent()
		var spacer := Control.new()
		spacer.name = "GroundOffset"
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.hide()
		side.add_child(spacer)
		side.move_child(spacer, party.get_index())
		_ground_spacers.append(spacer)


func _place_parties_on_ground() -> void:
	if _ground_spacers.is_empty() or _environment.profile == null:
		return
	var field_origin: Vector2 = get_global_transform().affine_inverse() * _battlefield.global_position
	var ground_y: float = _environment.layout_image_rect().position.y + _environment.layout_image_rect().size.y * _environment.profile.ground_line
	var slot_height: float = _figure_slots[_hero_portrait].custom_minimum_size.y
	var margin: MarginContainer = $OuterMargin/Main/Battlefield/HeroSide/HeroParty/HeroCard/HeroMargin
	var top_inset: float = margin.get_theme_constant("margin_top")
	var base_y: float = field_origin.y + top_inset + slot_height * BattleFigureLayout.GROUND_POINT.y
	var field_budget := _available_figure_height()
	var row_height := slot_height + _party_bar_height_limit(field_budget) + top_inset + margin.get_theme_constant("margin_bottom")
	var free_height := maxf(0.0, field_budget - row_height)
	var shift: float = clampf(ground_y - base_y, 0.0, free_height)
	for spacer in _ground_spacers:
		var separation: float = (spacer.get_parent() as VBoxContainer).get_theme_constant("separation")
		spacer.custom_minimum_size.y = maxf(0.0, floorf(shift - separation))
		spacer.visible = shift > separation


func _fit_party_cards(party: HBoxContainer, portrait: TextureRect, health: HealthMeter, energy: Label) -> void:
	var count: int = HeroPartyRules.MAX_PARTY_SIZE if party == _hero_party else MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS
	var margins: MarginContainer = $OuterMargin
	var available: float = maxf(size.x - margins.get_theme_constant("margin_left") - margins.get_theme_constant("margin_right") - _battlefield.get_theme_constant("separation"), 0.0) * 0.5
	var gap: int = _party_gap(available)
	party.add_theme_constant_override("separation", gap)
	var field_budget: float = _available_figure_height()
	var side: float = _shared_figure_side(available, field_budget)
	var edge_margin := float(mini(margins.get_theme_constant("margin_left"), margins.get_theme_constant("margin_right")))
	var outer_clearance := maxf(0.0, side * BattleFigureLayout.FORMATION_EDGE_CLEARANCE - edge_margin)
	var inner_clearance := maxf(0.0, side * BattleFigureLayout.FORMATION_INNER_CLEARANCE - _battlefield.get_theme_constant("separation") * 0.5)
	var edge_spacer: Control = _formation_edge_spacers[party]
	var edge_shift := maxf(0.0, outer_clearance - inner_clearance)
	edge_spacer.visible = edge_shift > gap
	edge_spacer.custom_minimum_size.x = maxf(0.0, edge_shift - gap)
	if not edge_spacer.visible:
		edge_shift = 0.0
	var width := _party_card_width(available, count, outer_clearance, edge_shift)
	var bar_height_limit := _party_bar_height_limit(field_budget)
	var depth_span := minf(side * BattleFigureLayout.DEPTH_FRACTION, maxf(0.0, field_budget - side - bar_height_limit - 8.0 - side * BattleFigureLayout.FORMATION_HEADROOM_FRACTION))
	var visible_count: int = 0
	for child in party.get_children():
		if child is PanelContainer and child.visible:
			visible_count += 1
	var index: int = 0
	var font_size: int = clampi(floori(width / 8.0), 10, 17)
	var hud_width := maxf(1.0, width - 8.0)
	for child in party.get_children():
		var card := child as PanelContainer
		if card == null:
			continue
		var placeholder: Control = _formation_placeholders[card]
		placeholder.custom_minimum_size = Vector2(width, side)
		placeholder.visible = not card.visible
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		card.custom_minimum_size = Vector2(width, 0)
		var margin: MarginContainer = card.get_child(0) as MarginContainer
		if margin != null:
			for edge in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
				margin.add_theme_constant_override(edge, 4)
		var card_portrait: TextureRect = portrait
		if card is BattleSupportEnemyView:
			(card as BattleSupportEnemyView).fit_card(font_size, hud_width, bar_height_limit)
			card_portrait = (card as BattleSupportEnemyView).portrait_node()
		var slot: BattleActorView = _figure_slots[card_portrait]
		var depth := BattleFigureLayout.lane_offset(index, count, depth_span) - depth_span
		var member_side := side if card_portrait.has_meta(&"combat_figure") else minf(side, 160.0)
		slot.fit(member_side, side - member_side, depth + (side - member_side) * BattleFigureLayout.GROUND_POINT.y, visible_count > 1)
		slot.fit_resources(hud_width, font_size, bar_height_limit)
		index += 1
	_fit_meter(health, font_size)
	energy.clip_text = true
	energy.add_theme_font_size_override("font_size", font_size)
	if party == _hero_party:
		_hero_durability_label.add_theme_font_size_override("font_size", font_size)
	if party == _enemy_party and _mounted_details != null:
		_mounted_details.clip_text = true
		_mounted_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mounted_details.add_theme_font_size_override("font_size", font_size)


func _party_bar_height_limit(field_budget: float) -> float:
	return clampf(field_budget * 0.11 * BattleResourceBar.DISPLAY_SCALE, 26.0 * BattleResourceBar.DISPLAY_SCALE, BattleResourceBar.MAX_HEIGHT)


func _party_gap(available: float) -> int:
	return clampi(roundi(available * 0.012), 4, 10)


func _party_card_width(available: float, count: int, outer_clearance: float, edge_shift: float) -> float:
	var gap := _party_gap(available)
	var row_width := minf(available * BattleFigureLayout.FORMATION_WIDTH_FRACTION, available - edge_shift)
	var width := (row_width - gap * (count - 1)) / count
	var edge_width := (available + edge_shift - 2.0 * outer_clearance) / maxf(float(count - 1), 1.0) - gap
	return maxf(1.0, floorf(minf(width, edge_width)))


func _shared_figure_side(available: float, field_budget: float) -> float:
	return minf(BattleFigureLayout.slot_side(available, field_budget), maxf(1.0, field_budget - BattleFigureLayout.hud_reserve(field_budget)))


func _available_figure_height() -> float:
	var margins: MarginContainer = $OuterMargin
	var main: VBoxContainer = $OuterMargin/Main
	var height: float = size.y - margins.get_theme_constant("margin_top") - margins.get_theme_constant("margin_bottom")
	for child in main.get_children():
		if child != _battlefield and child.visible:
			height -= child.get_combined_minimum_size().y + main.get_theme_constant("separation")
	return maxf(height, 1.0)


func _has_combat_figures() -> bool:
	for portrait in _figure_profiles:
		if is_instance_valid(portrait) and (portrait as TextureRect).is_visible_in_tree():
			return true
	return false


func _set_combat_figure(portrait: TextureRect, profile: CombatVisualProfile, faces_right: bool) -> void:
	_figure_profiles.erase(portrait)
	portrait.remove_meta(&"combat_figure")
	portrait.remove_meta(&"combat_profile")
	var texture: AtlasTexture = BattleFigureLayout.idle_texture(profile)
	BattleFigureLayout.set_idle_rig(portrait, profile, texture)
	if texture != null:
		portrait.texture = texture
		portrait.flip_h = profile.should_flip(faces_right)
		portrait.set_meta(&"combat_figure", true)
		portrait.set_meta(&"combat_profile", profile)
		_figure_profiles[portrait] = profile
	for collection in [_turn_frame_overlays, _target_outlines]:
		for marker in collection.values():
			var panel: Panel = marker as Panel
			if panel != null and panel.get_parent() == portrait:
				BattleFigureLayout.configure_marker(panel, texture != null, collection == _turn_frame_overlays, profile)


func _fit_meter(health: HealthMeter, font_size: int) -> void:
	health.get_node("HeartIcon").hide()
	health.get_node("HealthColumn/HealthCaption/HealthTitle").hide()
	var value: Label = health.get_node("HealthColumn/HealthCaption/HealthValue")
	value.add_theme_font_size_override("font_size", font_size)
	value.clip_text = true
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _register_turn_frame(actor_id: String, portrait: TextureRect) -> void:
	if portrait == null or actor_id.is_empty():
		return
	var frame := Panel.new()
	frame.name = "TurnFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.visible = false
	frame.z_index = 1
	frame.anchor_right = 1.0
	frame.anchor_bottom = 1.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 1.0, 1.0, 0.0)
	style.border_color = Color(0.98, 0.82, 0.47, 0.98)
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.shadow_color = Color(0.72, 0.52, 0.16, 0.45)
	style.shadow_size = 8
	frame.add_theme_stylebox_override("panel", style)
	portrait.add_child(frame)
	_turn_frame_overlays[actor_id] = frame
	var actor_view := _figure_slots.get(portrait) as BattleActorView
	if actor_view != null:
		actor_view.set_turn_marker(frame)


func _refresh_active_turn_frame() -> void:
	if not _is_playing_back:
		_show_turn_frame(_round_next_actor())


func _show_turn_frame(actor_id: String) -> void:
	for frame in _turn_frame_overlays.values():
		(frame as Control).visible = false
	var frame: Control = _turn_frame_overlays.get(_display_actor_id(actor_id)) as Control
	if frame != null:
		frame.visible = true
	for impact in _impact_portraits.values():
		var marker := (impact as TextureRect).get_node_or_null("TurnFrame") as Control
		if marker != null:
			marker.visible = false
	var active_impact := _impact_portraits.get(actor_id) as TextureRect
	if active_impact != null:
		var marker := active_impact.get_node_or_null("TurnFrame") as Control
		if marker != null:
			marker.visible = true


func _build_round_controls() -> void:
	var actions: HBoxContainer = $OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/Actions
	_round_turn_label = actions.get_node("RoundTurnLabel")
	_round_skip_button = actions.get_node("RoundSkipButton")
	_round_skip_button.pressed.connect(func() -> void: _execute_round_turn("", "", true))


func _hero_name_for_id(actor_id: String) -> String:
	var member: HeroState = _combat.hero_sources.get(actor_id) as HeroState
	return member.definition.display_name if member != null and member.definition != null else actor_id


func _refresh_bottom_layout() -> void:
	var outer := $OuterMargin as MarginContainer
	var panel := $OuterMargin/Main/BottomPanel as PanelContainer
	var margin := panel.get_node("ActionsMargin") as MarginContainer
	var width := size.x - outer.get_theme_constant("margin_left") - outer.get_theme_constant("margin_right")
	width -= margin.get_theme_constant("margin_left") + margin.get_theme_constant("margin_right") + panel.get_theme_stylebox("panel").get_minimum_size().x
	var fixed_width := _active_hero_card.minimum_width_without_portrait() + _active_enemy_card.minimum_width_without_portrait()
	fixed_width += _actions_column.get_combined_minimum_size().x + _bottom_layout.get_theme_constant("separation") * 2
	var portrait_width := floorf((width - fixed_width) * 0.5)
	_bottom_layout.vertical = portrait_width < BattleActiveHeroCard.MIN_PORTRAIT_WIDTH
	var cards_width := _active_hero_card.minimum_width_without_portrait() + _active_enemy_card.minimum_width_without_portrait()
	var row_portrait_width := floorf((width - cards_width - _compact_hud_row.get_theme_constant("separation")) * 0.5)
	var compact := _bottom_layout.vertical and row_portrait_width >= BattleActiveHeroCard.MIN_PORTRAIT_WIDTH
	_set_compact_hud_row(compact)
	if _bottom_layout.vertical:
		portrait_width = row_portrait_width if compact else INF
	_active_hero_card.fit_portrait_width(portrait_width)
	_active_enemy_card.fit_portrait_width(portrait_width)
	_active_hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_SHRINK_BEGIN
	_actions_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _set_compact_hud_row(compact: bool) -> void:
	if compact == (_active_hero_card.get_parent() == _compact_hud_row):
		return
	if compact:
		_active_hero_card.reparent(_compact_hud_row, false)
		_enemy_hud.reparent(_compact_hud_row, false)
		_bottom_layout.move_child(_compact_hud_row, 0)
	else:
		_active_hero_card.reparent(_bottom_layout, false)
		_enemy_hud.reparent(_bottom_layout, false)
		_bottom_layout.move_child(_active_hero_card, 0)
		_bottom_layout.move_child(_enemy_hud, _bottom_layout.get_child_count() - 1)
	_compact_hud_row.visible = compact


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
		var button := Button.new()
		button.icon = BattleAbilitySlot.visual_icon(ability)
		button.expand_icon = true
		button.custom_minimum_size = Vector2(44, 44)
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
		_layout_party_cards()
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


func _enemy_texture(definition: MonsterDefinition) -> Texture2D:
	return definition.portrait if definition.portrait != null else definition.icon


func _configure_enemy_cards() -> void:
	var state: BattleState = _combat.battle_state
	_extra_enemy_hp.clear()
	_extra_enemy_max.clear()
	for actor_id in _extra_enemy_views:
		var view: BattleSupportEnemyView = _extra_enemy_views[actor_id]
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
	var state: BattleState = _combat.battle_state
	_mounted_display = state.battle_bond != null and (state.bond_mounted if mounted_override < 0 else mounted_override == 1)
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
		var card: BattleSupportEnemyView = _extra_enemy_views[actor_id]
		var actor: BattleParticipant = state.get_participant(actor_id)
		card.visible = actor != null and not (_mounted_display and actor_id == state.bond_commander_id)
		BattleFigureLayout.set_idle_rig_playing(card.portrait_node(), card.visible and actor.is_alive())
	if state.battle_bond != null:
		var commander: BattleParticipant = state.get_participant(state.bond_commander_id)
		var card: BattleSupportEnemyView = _extra_enemy_views[state.bond_commander_id]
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
			_main_enemy_card.visible = guardian.is_alive() or not commander.is_alive()
			(_extra_enemy_views[state.bond_commander_id] as Control).visible = commander.is_alive() or not guardian.is_alive()
	_mounted_details.visible = _mounted_display
	_refresh_mounted_details()
	_order_enemy_formation()
	_layout_party_cards()


func _order_hero_formation() -> void:
	var cards: Dictionary = {"hero": _hero_party.get_node("HeroCard")}
	var positions: Dictionary = {}
	for actor_id in _extra_hero_views:
		cards[actor_id] = _extra_hero_views[actor_id]
	for actor_id in cards:
		var source: HeroState = _combat.hero_sources.get(actor_id) as HeroState
		if source != null:
			positions[actor_id] = source.formation_slot
	_order_party_formation(_hero_party, cards, positions)


func _order_enemy_formation() -> void:
	var cards: Dictionary = {"enemy": _main_enemy_card}
	for actor_id in _extra_enemy_views:
		cards[actor_id] = _extra_enemy_views[actor_id]
	_order_party_formation(_enemy_party, cards, _combat.enemy_formation_positions)


func _order_party_formation(party: HBoxContainer, cards: Dictionary, positions: Dictionary) -> void:
	var order: Array[Control] = []
	order.resize(HeroPartyRules.MAX_PARTY_SIZE)
	var unused: Array[Control] = []
	for actor_id in cards:
		var card: Control = cards[actor_id]
		var slot: int = int(positions.get(actor_id, -1))
		if slot >= 0 and slot < order.size() and order[slot] == null:
			order[slot] = card
		else:
			unused.append(card)
	for index in range(order.size()):
		if order[index] == null:
			order[index] = unused.pop_front()
	for card in order:
		party.move_child(card, party.get_child_count() - 1)
		party.move_child(_formation_placeholders[card], party.get_child_count() - 1)
	party.move_child(_formation_edge_spacers[party], 0 if party == _hero_party else party.get_child_count() - 1)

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


func _basic_strike_damage(actor: BattleParticipant) -> int:
	return actor.melee_attack() if actor != null else 0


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
	_status_presenter.configure_bond(combat.battle_state.battle_bond)
	for actor_id in combat.battle_state.hero_ids():
		var actor := combat.battle_state.get_participant(actor_id)
		actor.hero_state_refreshed.connect(_on_hero_state_refreshed.bind(actor_id))
	_capture_active_hero_baselines()
	for portrait in _figure_profiles.keys():
		if is_instance_valid(portrait):
			BattleFigureLayout.set_idle_rig(portrait, null, null)
	_figure_profiles.clear()
	_manual_started = false
	_selected_manual_slot = -2
	_round_mode = true
	_round_event_cursor = combat.battle_state.events.size() if combat.battle_state.round_combat_active else 0
	_selected_hero_id = "hero"
	_selected_enemy_id = ""
	_hovered_enemy_id = ""
	_combat_items_button.show()
	_configure_enemy_cards()
	_extra_hero_hp.clear()
	_extra_hero_max.clear()
	for card in _extra_hero_views.values():
		var extra: BattleSupportEnemyView = card as BattleSupportEnemyView
		extra.hide()
		_set_combat_figure(extra.portrait_node(), null, true)
	for extra_id in combat.battle_state.hero_ids():
		if extra_id == "hero" or not _extra_hero_views.has(extra_id):
			continue
		var extra_actor: BattleParticipant = combat.battle_state.get_participant(extra_id)
		var extra_member: HeroState = combat.hero_sources.get(extra_id) as HeroState
		var extra_view: BattleSupportEnemyView = _extra_hero_views[extra_id] as BattleSupportEnemyView
		var texture: Texture2D = extra_member.definition.portrait if extra_member != null and extra_member.definition != null else null
		extra_view.configure(extra_actor, texture)
		_set_combat_figure(extra_view.portrait_node(), extra_member.definition.combat_visual_profile if extra_member != null and extra_member.definition != null else null, true)
		extra_view.reveal_all()
		_extra_hero_hp[extra_id] = extra_actor.health
		_extra_hero_max[extra_id] = extra_actor.max_health
	_order_hero_formation()
	call_deferred("_layout_party_cards")
	if hero.definition != null:
		_hero_portrait.texture = hero.definition.portrait
		_hero_portrait.flip_h = false
		_set_combat_figure(_hero_portrait, hero.definition.combat_visual_profile, true)
	_defense_idle_color = Color(0.55, 0.60, 0.67, 0.65)
	_hero_attack_value.text = str(_basic_strike_damage(_combat.battle_state.get_hero()))
	_hero_strength_value.text = "%d" % _combat.battle_state.get_hero().effective_strength()
	_hero_agility_value.text = "%d" % _combat.battle_state.get_hero().effective_agility()
	_refresh_accuracy_and_dodge()
	_set_block_display("hero", _combat.battle_state.get_hero().block_armor)
	_enemy_attack_value.text = str(_basic_strike_damage(_combat.battle_state.get_enemy()))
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
		var extra_view: BattleSupportEnemyView = _extra_hero_views[extra_id] as BattleSupportEnemyView
		if extra_view.visible:
			extra_view.hide_action_slots()
	_refresh_chain_slots()
	_refresh_round_controls()
	call_deferred("_continue_round_after_layout")


func _continue_round_after_layout() -> void:
	await get_tree().process_frame
	if is_inside_tree():
		_continue_round()


func _equalize_enemy_cards() -> void:
	_fit_party_cards(_enemy_party, _enemy_portrait, _enemy_health_meter, _enemy_energy_label)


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
	for child in _sequence_slots.get_children():
		_sequence_slots.remove_child(child)
		child.queue_free()
	var actor: BattleParticipant = _combat.battle_state.get_participant(_selected_hero_id)
	if _round_mode:
		_hero_chain = AbilityCatalog.round_hero_ability_ids(actor)
		if not _selected_round_ability_id.is_empty() and not AbilityCatalog.round_hero_unavailable_reason(actor, _selected_round_ability_id).is_empty():
			_selected_round_ability_id = ""
	var available: Array[int] = []
	if _manual_started:
		available = _combat.battle_state.manual_available_slots()
	for index in range(_hero_chain.size()):
		var ability_id: String = _hero_chain[index]
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		var slot: BattleAbilitySlot = ABILITY_SLOT_SCENE.instantiate() as BattleAbilitySlot
		_sequence_slots.add_child(slot)
		slot.use_illustrated_cell()
		var can_use: bool = _round_mode and actor != null and actor.is_alive() and AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty()
		slot.configure(index, ability, can_use if _round_mode else available.has(index), actor)
		if _round_mode and not AbilityCatalog.uses_hero_action_slot(ability_id):
			slot.set_slot_number_visible(false)
		if _round_mode and not can_use and (ability == null or not ability.passive):
			slot.modulate = Color(0.48, 0.48, 0.48)
		elif _manual_started and not available.has(index):
			slot.modulate = Color(0.48, 0.48, 0.48)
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
	for index in range(_sequence_slots.get_child_count()):
		var selected: bool = _hero_chain[index] == _selected_round_ability_id
		(_sequence_slots.get_child(index) as BattleAbilitySlot).set_current(selected)


func _resize_chain_slots() -> void:
	if _sequence_scroll.size.x <= 0.0:
		return
	var preferred_height := clampf(size.y * 0.21, 100.0, 203.0)
	_sequence_slots.fit_available(_sequence_scroll.size.x, preferred_height)
	var bar_height := _sequence_slots.panel_size().y
	if _sequence_slots.get_minimum_size().x > _sequence_scroll.size.x:
		bar_height += _sequence_scroll.get_h_scroll_bar().get_combined_minimum_size().y
	_sequence_scroll.custom_minimum_size.y = ceilf(bar_height)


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
				slot.reveal_enemy_action(AbilityCatalog.get_ability(_enemy_chain[index]), enemy)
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
	for index in range(_sequence_slots.get_child_count()):
		var active: bool = index == hero_index
		(_sequence_slots.get_child(index) as BattleAbilitySlot).set_current(active)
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
	_item_picker = preload("res://scenes/ui/battle/components/battle_item_picker.tscn").instantiate() as BattleItemPicker
	_item_picker.name = "BattleItemPicker"
	_item_picker.hide()
	add_child(_item_picker)
	_item_picker.closed.connect(_hide_combat_item_picker)
	_item_picker.item_selected.connect(_on_combat_item_chosen)


func _refresh_combat_items_button() -> void:
	if _combat == null:
		_combat_items_button.disabled = true
		return
	var count: int = 0
	if _items_session != null:
		for item_id in _items_session.combat_item_ids():
			count += int(_items_session.carried_items.get(item_id, 0))
	_combat_items_button.text = "Зелья ×%d" % count
	_combat_items_button.disabled = (_is_playing_back or (_round_mode and not _combat.battle_state.round_combat_active) or _combat.battle_state.combat_item_actor_id().is_empty() or count == 0)
	if _item_picker != null and _item_picker.visible and _combat_items_button.disabled:
		_hide_combat_item_picker()


func _on_combat_items_pressed() -> void:
	if _combat_items_button.disabled or _items_session == null:
		return
	if _item_picker.visible:
		_hide_combat_item_picker()
		return
	_item_picker.refresh_items(_items_session, _combat.battle_state.get_participant(_combat.battle_state.combat_item_actor_id()), size.y - 16.0)
	_item_picker.show()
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


## Отображает подтверждённый GameSession результат, не рассчитывая эффекты.
func show_combat_item_result(result: Dictionary, session: GameSession, action_result: GameActionResult = null) -> void:
	if _combat == null or session == null:
		return
	if bool(result.get("used", false)):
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
			_item_picker.refresh_items(session, _combat.battle_state.get_participant(_combat.battle_state.combat_item_actor_id()), size.y - 16.0)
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
		_result_text.text = ""
		_refresh_phase_controls()
		return


func _input(event: InputEvent) -> void:
	if _item_picker == null or not _item_picker.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_hide_combat_item_picker()
		get_viewport().set_input_as_handled()
		return
	var point: Vector2
	if event is InputEventMouseButton and event.pressed:
		point = event.position
	elif event is InputEventScreenTouch and event.pressed:
		point = event.position
	else:
		return
	if not _item_picker.get_global_rect().has_point(point) and not _combat_items_button.get_global_rect().has_point(point):
		_hide_combat_item_picker()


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
	_refresh_target_outlines()
	_play_phase_events(result.get("events", []))


func _portrait_for_id(actor_id: String) -> TextureRect:
	actor_id = _display_actor_id(actor_id)
	if actor_id == "hero":
		return _hero_portrait
	if actor_id == "enemy":
		return _enemy_portrait if _main_enemy_card.visible else null
	var view: BattleSupportEnemyView = _extra_hero_views.get(actor_id, _extra_enemy_views.get(actor_id)) as BattleSupportEnemyView
	return view.portrait_node() if view != null and view.visible else null


func _create_impact_layer() -> void:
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
	_impact_origin.clear()
	_impact_idle.clear()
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
			_impact_origin[actor_id] = existing.position
			_impact_idle[actor_id] = existing.position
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
		_impact_origin[actor_id] = portrait.position
		_impact_idle[actor_id] = portrait.position
		portrait.modulate = original.modulate
		_impact_originals[original] = original.modulate
		_impact_layer.add_child(portrait)
		_impact_portraits[actor_id] = portrait
		_impact_animators[actor_id] = BattleFigureAnimator.new(portrait, _figure_profiles.get(original) as CombatVisualProfile, original.get_node_or_null("CombatIdleViewport") as SubViewport)
		var turn_frame: Control = _turn_frame_overlays.get(visual_id) as Control
		if turn_frame != null:
			var frame: Control = turn_frame.duplicate() as Control
			portrait.add_child(frame)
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
		previous_grips[actor_id] = {"ability_id": held.held_ability_id, "offset": held.grip_return_home - held.home, "statuses": held.active_status_poses.duplicate()}
	_clear_grip_visuals()
	for original in _impact_originals:
		original.modulate.a = 0.0
	for actor_id in previous_grips:
		var animator: BattleFigureAnimator = _impact_animators.get(actor_id)
		if animator != null:
			animator.set_status_poses(previous_grips[actor_id].statuses)
			if not str(previous_grips[actor_id].ability_id).is_empty():
				animator.hold_grip(previous_grips[actor_id].ability_id, animator.home + previous_grips[actor_id].offset)


func _fit_impact_layer() -> void:
	if not is_instance_valid(_impact_layer) or _impact_field_rect.size.x <= 0.0 or _impact_field_rect.size.y <= 0.0:
		return
	var field: Rect2 = Rect2(_battlefield.global_position - global_position, _battlefield.size)
	var factor: float = minf(field.size.x / _impact_field_rect.size.x, field.size.y / _impact_field_rect.size.y)
	_impact_layer.scale = Vector2.ONE * factor
	_impact_layer.position = field.position + Vector2((field.size.x - _impact_field_rect.size.x * factor) * 0.5, 0.0) - _impact_field_rect.position * factor + _impact_shake * factor
	if is_instance_valid(_environment):
		_environment.set_camera_motion(_impact_shake * factor)


func _clear_impact_layer() -> void:
	_end_attack_impact()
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
	_clear_bond_landing_preview()
	if is_instance_valid(_environment):
		_environment.reset_reactions()
	if _playback != null and _playback.is_valid():
		_playback.kill()
	_playback = null
	if is_instance_valid(_impact_layer):
		_clear_impact_layer()
	_is_playing_back = false


func _play_phase_events(phase_events: Array) -> void:
	if _round_mode:
		var actor_id: String = ""
		for event in phase_events:
			if event.get("type", "") == "turn":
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


func _change_bond_visual(mounted: bool, actor_id: String, ability_id: String) -> void:
	_clear_impact_layer()
	_sync_enemy_formation(int(mounted))
	var portrait := _portrait_for_id(actor_id)
	if portrait != null and not ability_id.is_empty():
		_bond_landing_preview = BattleFigureAnimator.new(portrait, BattleFigureLayout.combat_profile(portrait))
		_bond_landing_preview.set_pose(BattleFigureAnimator.STRIKE, ability_id)


func _clear_bond_landing_preview() -> void:
	if _bond_landing_preview != null:
		_bond_landing_preview.home = _bond_landing_preview.figure.position
		_bond_landing_preview.dispose()
		_bond_landing_preview = null


func _show_bond_landing(actor_id: String, ability_id: String) -> void:
	_clear_bond_landing_preview()
	_create_impact_layer()
	var caster: BattleFigureAnimator = _impact_animators.get(actor_id)
	if caster != null and not ability_id.is_empty():
		caster.set_pose(BattleFigureAnimator.STRIKE, ability_id)


func _reset_bond_landing(actor_id: String) -> void:
	var caster: BattleFigureAnimator = _impact_animators.get(actor_id)
	if caster != null:
		caster.reset()


func _queue_clash_animation(group_events: Array[Dictionary]) -> void:
	var has_attack: bool = false
	var announced: Dictionary = {}
	var casters: Array[BattleFigureAnimator] = []
	var area_actions: Dictionary = {}
	var bond := _combat.battle_state.battle_bond
	var transition_actor := ""
	var transition_ability := ""
	for event in group_events:
		var kind: String = str(event.get("type", ""))
		var actor_id: String = str(event.get("actor_id", ""))
		var ability_id: String = str(event.get("ability_id", ""))
		var announces: bool = _is_enemy_action(event)
		if kind == "bond_form_changed":
			var mounted := bool(event.get("mounted", false))
			var landing_ability := transition_ability if actor_id == transition_actor else ""
			_playback.tween_callback(_display_phase_event.bind(event))
			_playback.tween_callback(_change_bond_visual.bind(mounted, actor_id, landing_ability))
			_playback.tween_interval(0.05)
			_playback.tween_callback(_show_bond_landing.bind(actor_id, landing_ability))
			if not landing_ability.is_empty():
				_playback.tween_interval(clash_hold_seconds)
				_playback.tween_callback(_reset_bond_landing.bind(actor_id))
			has_attack = true
		elif kind == "status_removed" and bool(event.get("immobilizes", false)):
			_playback.tween_callback(_display_phase_event.bind(event))
			var holder: BattleFigureAnimator = _impact_animators.get(actor_id)
			if holder != null and holder.profile != null:
				var pose_set: CombatVisualPoseSet = holder.profile.ability_poses.get(ability_id)
				if pose_set != null and pose_set.melee_choreography != null:
					holder.queue_grip_release(_playback, pose_set.melee_choreography.recover_seconds)
		elif kind == "status_attempt":
			if not announced.has(actor_id) or announced[actor_id] != ability_id:
				_queue_action_preparation(event, group_events)
				announced[actor_id] = ability_id
			var status_ability := AbilityCatalog.get_ability(ability_id)
			if status_ability != null and status_ability.affects_all_enemies:
				_playback.tween_callback(_display_status_attempt.bind(event))
			else:
				_queue_status_attempt(event)
			has_attack = true
		elif kind == "grip":
			if not announced.has(actor_id) or announced[actor_id] != ability_id:
				_queue_action_preparation(event, group_events)
				announced[actor_id] = ability_id
			_queue_grip_animation(event)
			has_attack = true
		elif kind in ["attack", "counter"]:
			var area_hits: Array[Dictionary] = []
			var area_ability := AbilityCatalog.get_ability(ability_id) if kind == "attack" else null
			if area_ability != null and (_is_adjacent_area_attack(area_ability) or bool(event.get("simultaneous_area", false))):
				var area_key := "%s:%s" % [actor_id, ability_id]
				if area_actions.has(area_key):
					continue
				area_actions[area_key] = true
				for other in group_events:
					if other != event and str(other.get("type", "")) == "attack" and str(other.get("actor_id", "")) == actor_id and str(other.get("ability_id", "")) == ability_id:
						area_hits.append(other)
			if not announced.has(actor_id) or announced[actor_id] != ability_id:
				_queue_action_preparation(event, group_events)
				announced[actor_id] = ability_id
			_queue_single_attack(event, area_hits)
			for extra in area_hits:
				var extra_target: BattleFigureAnimator = _impact_animators.get(str(extra.get("target_id", "")))
				if extra_target != null:
					_queue_attack_defeat(extra, extra_target)
			has_attack = true
		else:
			_playback.tween_callback(_display_phase_event.bind(event))
			if kind in ["tick", "turn"]:
				if kind == "tick" or announces:
					_playback.tween_interval(clash_tick_seconds)
			elif kind == "action_start":
				var failed: bool = group_events.any(func(result: Dictionary) -> bool:
					return result.get("type") == "failed" and result.get("actor_id") == actor_id and result.get("ability_id") == ability_id)
				if not failed:
					_queue_action_preparation(event, group_events)
					announced[actor_id] = ability_id
					if bond != null and ability_id in [bond.split_ability_id, bond.rejoin_ability_id] and group_events.any(func(result: Dictionary) -> bool: return result.get("type") == "bond_form_changed" and result.get("actor_id") == actor_id and bool(result.get("mounted", false)) == (ability_id == bond.rejoin_ability_id)):
						transition_actor = actor_id
						transition_ability = ability_id
						var transition_caster: BattleFigureAnimator = _impact_animators.get(actor_id)
						if transition_caster != null:
							_playback.tween_callback(transition_caster.set_pose.bind(BattleFigureAnimator.WIND_UP, ability_id))
							_playback.tween_interval(clash_windup_seconds)
						continue
					var caster: BattleFigureAnimator = _queue_ability_without_attack(event, group_events)
					if caster != null:
						casters.append(caster)
						has_attack = true
				elif announces:
					_playback.tween_interval(clash_action_start_seconds)
	if not casters.is_empty() and not group_events.any(func(result: Dictionary) -> bool: return result.get("type") == "bond_form_changed"):
		_playback.tween_interval(clash_hold_seconds)
		for caster in casters:
			_playback.tween_callback(caster.reset)
	if not has_attack and group_events.any(func(event: Dictionary) -> bool:
		return event.get("type", "") not in ["round_started", "round_finished", "turn", "tick", "cycle_completed", "enemy_chain_changed"]):
		_playback.tween_interval(clash_idle_seconds)


func _is_adjacent_area_attack(ability: AbilityDefinition) -> bool:
	for effect in ability.effects:
		if effect != null and effect.kind == AbilityEffectDefinition.Kind.DAMAGE and effect.adjacent_targets_each_side > 0:
			return true
	return false


func _queue_ability_without_attack(event: Dictionary, group_events: Array[Dictionary]) -> BattleFigureAnimator:
	var actor_id: String = str(event.get("actor_id", ""))
	var ability_id: String = str(event.get("ability_id", ""))
	if ability_id.is_empty():
		return null
	var caster: BattleFigureAnimator = _impact_animators.get(actor_id)
	if caster == null or caster.profile == null:
		return null
	for result in group_events:
		if str(result.get("actor_id", "")) != actor_id or str(result.get("ability_id", "")) != ability_id:
			continue
		var kind: String = str(result.get("type", ""))
		if kind in ["attack", "counter", "grip"]:
			return null
		if kind == "status_attempt":
			var ability := AbilityCatalog.get_ability(ability_id)
			if ability != null and not ability.affects_all_enemies and ability.damage_delivery != AbilityDefinition.DamageDelivery.MELEE:
				return null
	_playback.tween_callback(caster.set_pose.bind(BattleFigureAnimator.WIND_UP, ability_id))
	_playback.tween_interval(clash_windup_seconds)
	_playback.tween_callback(caster.set_pose.bind(BattleFigureAnimator.STRIKE, ability_id))
	return caster


func _is_enemy_action(event: Dictionary) -> bool:
	if _combat == null:
		return false
	var actor_id: String = str(event.get("actor_id", ""))
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	return actor != null and actor.team_id == "enemies" and actor_id not in _combat.battle_state.hero_ids()


func _queue_action_preparation(event: Dictionary, group_events: Array[Dictionary]) -> void:
	var actor_id: String = str(event.get("actor_id", ""))
	var ability_id: String = str(event.get("ability_id", ""))
	var actor: BattleFigureAnimator = _impact_animators.get(actor_id)
	var prepares_attack: bool = false
	if actor != null:
		for result in group_events:
			if str(result.get("actor_id", "")) != actor_id or str(result.get("ability_id", "")) != ability_id:
				continue
			if _has_attack_playback(result, actor):
				_playback.tween_callback(actor.set_pose.bind(BattleFigureAnimator.WIND_UP, ability_id))
				prepares_attack = true
				break
	if _is_enemy_action(event):
		_queue_action_emblem(event)
	elif prepares_attack:
		_playback.tween_interval(action_emblem_seconds)


func _has_attack_playback(event: Dictionary, actor: BattleFigureAnimator) -> bool:
	var target: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", "")))
	if target == null or target == actor:
		return false
	var kind: String = str(event.get("type", ""))
	if kind in ["attack", "counter"]:
		return true
	var ability_id: String = str(event.get("ability_id", ""))
	if kind == "grip" and actor.profile != null:
		var pose := actor.profile.resolve_pose(BattleFigureAnimator.STRIKE, ability_id)
		return melee_choreography != null and pose != null and pose.has_contact_anchor()
	if kind == "status_attempt":
		var ability := AbilityCatalog.get_ability(ability_id)
		return ability != null and not ability.affects_all_enemies and ability.damage_delivery != AbilityDefinition.DamageDelivery.MELEE
	return false


func _queue_action_emblem(event: Dictionary) -> void:
	if not _is_enemy_action(event):
		return
	_playback.tween_callback(_show_clash_ability.bind(event))
	_playback.tween_method(_advance_action_emblem, 0.0, 1.0, action_emblem_seconds).set_trans(Tween.TRANS_LINEAR)
	_playback.tween_callback(_clear_action_emblem)


func _queue_status_attempt(event: Dictionary) -> void:
	var actor: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
	var target: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", "")))
	var contact := _display_status_attempt.bind(event)
	if actor != null and target != null and actor != target:
		var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
		if actor.queue_soul_absorption(_playback, target, event, contact):
			return
		if ability != null and ability.damage_delivery != AbilityDefinition.DamageDelivery.MELEE:
			actor.queue_ranged(_playback, target, event, melee_choreography, contact)
			return
	_playback.tween_callback(contact)


func _display_status_attempt(event: Dictionary) -> void:
	_emit_combat_event_log(event)
	if bool(event.get("dodged", false)):
		_spawn_number(str(event.get("target_id", "")), "ПРОМАХ", Color("#83e7bb"))


func _queue_grip_animation(event: Dictionary) -> void:
	var actor: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
	var target: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", "")))
	var contact := _display_grip.bind(event)
	if actor != null and target != null and actor != target and actor.queue_melee(_playback, target, event, melee_choreography, contact):
		return
	_playback.tween_callback(contact)


func _display_grip(event: Dictionary) -> void:
	_emit_combat_event_log(event)
	if bool(event.get("dodged", false)):
		_spawn_number(str(event.get("target_id", "")), "УКЛОНЕНИЕ", Color("#83e7bb"))


func _queue_single_attack(event: Dictionary, area_hits: Array[Dictionary] = []) -> void:
	var actor_id: String = str(event.get("actor_id", ""))
	var target_id: String = str(event.get("target_id", ""))
	var attacker: TextureRect = _impact_portraits.get(actor_id) as TextureRect
	var target: TextureRect = _impact_portraits.get(target_id) as TextureRect
	if attacker == null or target == null or attacker == target:
		_playback.tween_callback(_impact_area_without_figure.bind(event, area_hits))
		_playback.tween_interval(clash_hold_seconds)
		return
	var animator: BattleFigureAnimator = _impact_animators[actor_id]
	var target_animator: BattleFigureAnimator = _impact_animators[target_id]
	var ability: AbilityDefinition = AbilityCatalog.get_ability(str(event.get("ability_id", "")))
	var config: BattleImpactProfile = ability.impact_profile if ability != null and ability.impact_profile != null else impact_profile
	var beam: BattleBeamVisual = animator.profile.resolve_beam_visual(str(event.get("ability_id", ""))) if animator.profile != null else null
	var uses_beam: bool = beam != null and beam.applies_to(ability)
	if uses_beam and beam.impact_profile != null:
		config = beam.impact_profile
	_playback.tween_callback(_begin_environment_windup.bind(event, config))
	var is_melee: bool = not uses_beam and (ability == null or ability.damage_delivery == AbilityDefinition.DamageDelivery.MELEE)
	var allow_slash: bool = not uses_beam and (is_melee or (ability != null and ability.impact_profile != null))
	var source_hits: Array[Dictionary] = []
	var target_hits: Array[Dictionary] = []
	var extra_targets: Array[BattleFigureAnimator] = []
	var sweep: bool = event.has("sweep_source_side") or bool(event.get("simultaneous_area", false))
	for extra in area_hits:
		if sweep and bool(extra.get("sweep_source_side", false)):
			source_hits.append(extra)
		else:
			target_hits.append(extra)
		if sweep:
			var extra_animator: BattleFigureAnimator = _impact_animators.get(str(extra.get("target_id", "")))
			if extra_animator != null and extra_animator != animator and extra_animator != target_animator and not extra_targets.has(extra_animator):
				extra_targets.append(extra_animator)
	var windup_impact: Callable = Callable()
	if not source_hits.is_empty():
		windup_impact = _sweep_group_impact.bind(source_hits, config, animator, target_animator)
	var impact: Callable = _begin_attack_impact.bind(event, config, allow_slash) if target_hits.is_empty() else _begin_area_attack_impact.bind(event, config, allow_slash, target_hits)
	var pause: float = config.contact_pause(event) if config != null else 0.0
	var dodge_recoil: float = config.dodge_recoil_fraction if config != null else 0.0
	if not is_melee:
		animator.queue_ranged(_playback, target_animator, event, melee_choreography, impact, pause, _advance_attack_impact, _end_attack_impact, dodge_recoil)
		_queue_attack_defeat(event, target_animator)
		return
	if is_melee:
		var choreography: BattleMeleeChoreography = ability.melee_choreography if ability != null and ability.melee_choreography != null else melee_choreography
		if animator.queue_melee(_playback, target_animator, event, choreography, impact, pause, _advance_attack_impact, _end_attack_impact, dodge_recoil, windup_impact, extra_targets):
			_queue_attack_defeat(event, target_animator)
			return
	var origin: Vector2 = _impact_origin[actor_id]
	var target_origin: Vector2 = _impact_origin[target_id]
	var delta: Vector2 = target_origin + target.size * 0.5 - origin - attacker.size * 0.5
	var windup: Vector2 = origin - delta.normalized() * attacker.size.x * clash_recoil_fraction
	var attacker_rect: Rect2 = BattleFigureLayout.visual_rect(attacker)
	var target_rect: Rect2 = BattleFigureLayout.visual_rect(target)
	var contact: Vector2 = BattleClashGeometry.contact_positions(
		{actor_id: origin + attacker_rect.position, target_id: target_origin + target_rect.position},
		{actor_id: attacker_rect.size, target_id: target_rect.size}, {actor_id: target_id}, clash_contact_overlap_fraction)[actor_id] - attacker_rect.position
	if attacker.has_meta(&"combat_figure") and target.has_meta(&"combat_figure"):
		contact.y = origin.y
	if BattleImpactProfile.is_miss(event) and melee_choreography != null:
		contact -= Vector2(signf(delta.x), 0.0) * attacker_rect.size.x * melee_choreography.dodge_gap_fraction
	var approach: float = clampf(BattleClashGeometry.approach_seconds(clash_impact_seconds,
		{actor_id: windup}, {actor_id: contact}, {actor_id: attacker.size}), clash_impact_seconds, maxf(clash_impact_seconds, 0.48))
	animator.queue_attack(_playback, target_animator, event, contact, windup, clash_windup_seconds,
		approach, clash_hold_seconds, clash_recover_seconds, clash_hurt_recoil_fraction, clash_strike_scale, impact, clash_impact_seconds, pause, _advance_attack_impact, _end_attack_impact, dodge_recoil, 0.0, 0.0, false, windup_impact, extra_targets)
	_queue_attack_defeat(event, target_animator)


func _impact_area_without_figure(event: Dictionary, others: Array[Dictionary]) -> void:
	_impact(event)
	for other in others:
		_impact(other)


func _begin_area_attack_impact(event: Dictionary, config: BattleImpactProfile, allow_slash: bool, others: Array[Dictionary]) -> void:
	_begin_attack_impact(event, config, allow_slash)
	if event.has("sweep_source_side") or bool(event.get("simultaneous_area", false)):
		var source: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
		var primary: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", "")))
		_sweep_group_impact(others, config, source, primary)
	else:
		for other in others:
			_impact(other, config)


func _sweep_group_impact(hits: Array[Dictionary], config: BattleImpactProfile, source: BattleFigureAnimator, primary: BattleFigureAnimator) -> void:
	for hit in hits:
		var target: BattleFigureAnimator = _impact_animators.get(str(hit.get("target_id", "")))
		if target != null and source != null and target != source and target != primary:
			var recoil := melee_choreography.hurt_recoil_fraction if melee_choreography != null else clash_hurt_recoil_fraction
			target.react_to_area_hit(hit, source, recoil, config.dodge_recoil_fraction if config != null else 0.0)
		_impact(hit, config)


func _begin_environment_windup(event: Dictionary, config: BattleImpactProfile) -> void:
	var actor: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
	var pose := actor._resolve_pose(BattleFigureAnimator.STRIKE, str(event.get("ability_id", ""))) if actor != null and actor.profile != null else null
	if is_instance_valid(_environment) and (pose == null or not pose.suppress_impact_visual):
		_environment.begin_reaction(event, config)


func _queue_attack_defeat(event: Dictionary, target: BattleFigureAnimator) -> void:
	if not BattleImpactProfile.is_lethal(event):
		return
	# У связанных участников может быть одна общая фигура.
	if _impact_animators.values().count(target) == 1:
		_playback.tween_callback(target.mark_defeated)


func _begin_attack_impact(event: Dictionary, config: BattleImpactProfile, allow_slash: bool) -> void:
	_end_attack_impact()
	_impact(event, config)
	if config == null or not is_instance_valid(_impact_layer):
		return
	var actor: BattleFigureAnimator = _impact_animators.get(str(event.get("actor_id", "")))
	var target: BattleFigureAnimator = _impact_animators.get(str(event.get("target_id", "")))
	if actor == null or target == null:
		return
	var target_pose: CombatVisualPose = target.current_pose
	var attack_pose: CombatVisualPose = actor.current_pose
	var point: Vector2 = target.visible_point(actor.target_contact_point(target_pose, attack_pose))
	if BattleImpactProfile.is_miss(event):
		point = actor.visible_point(attack_pose.contact_anchor if attack_pose != null and attack_pose.has_contact_anchor() else Vector2(0.5, 0.5))
	_impact_reference_height = target.reference_height if target.reference_height > 0.0 else target.figure.size.y
	_active_impact_effect = BattleImpactEffect.new()
	_impact_layer.add_child(_active_impact_effect)
	_active_impact_effect.configure(config, event, point, signf(target.home.x - actor.home.x), _impact_reference_height,
		allow_slash and (attack_pose == null or not attack_pose.embedded_slash), attack_pose == null or not attack_pose.suppress_impact_visual)


func _advance_attack_impact(seconds: float) -> void:
	if not is_instance_valid(_active_impact_effect):
		return
	_active_impact_effect.advance(seconds)
	_impact_shake = _active_impact_effect.shake_offset(_impact_reference_height)
	_fit_impact_layer()


func _end_attack_impact() -> void:
	if is_instance_valid(_active_impact_effect):
		_active_impact_effect.stop_sound()
		_active_impact_effect.hide()
		_active_impact_effect.queue_free()
	_active_impact_effect = null
	_impact_shake = Vector2.ZERO
	_fit_impact_layer()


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


func _update_impact_status_pose(event: Dictionary, active: bool) -> void:
	var target_id := str(event.get("target_id", event.get("actor_id", "")))
	var animator: BattleFigureAnimator = _impact_animators.get(target_id)
	if animator != null:
		animator.update_status_pose(str(event.get("status_id", "")), active)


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
				(_extra_enemy_views[actor_id] as BattleSupportEnemyView).set_chain(_combat.battle_state.get_participant(actor_id))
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
					for i in range(_sequence_slots.get_child_count()):
						(_sequence_slots.get_child(i) as BattleAbilitySlot).set_current(i == slot_index)
				elif actor_id == "enemy":
					for i in range(_enemy_sequence_slots.get_child_count()):
						(_enemy_sequence_slots.get_child(i) as BattleAbilitySlot).set_current(i == slot_index)
				elif _extra_enemy_views.has(actor_id):
					(_extra_enemy_views[actor_id] as BattleSupportEnemyView).highlight_cursor(slot_index)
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
				(_extra_enemy_views[actor_id] as BattleSupportEnemyView).reveal(int(event.get("slot_index", -1)), str(event.get("ability_id", "")))
		"block":
			var target_id: String = str(event.get("target_id", ""))
			var armor: int = int(event.get("armor", 0))
			_set_block_display(target_id, armor)
			_update_impact_block_stance(target_id, armor > 0)
			_flash_shield(target_id)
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
			var healed: int = int(event.get("healed", 0))
			var healed_id: String = str(event.get("target_id", actor_id))
			if healed_id == "hero":
				_visible_hero_hp += healed
				_hero_health_meter.set_health(_visible_hero_hp, _visible_hero_max, true)
			elif _extra_hero_views.has(healed_id):
				_set_extra_hero_health(healed_id, int(_extra_hero_hp.get(healed_id, 0)) + healed,
					int(_extra_hero_max.get(healed_id, 0)))
			elif healed_id == "enemy":
				_visible_enemy_hp += healed
				_enemy_health_meter.set_health(_visible_enemy_hp, _visible_enemy_max, true)
			elif _extra_enemy_views.has(healed_id):
				_set_extra_enemy_health(healed_id, int(_extra_enemy_hp.get(healed_id, 0)) + healed, int(_extra_enemy_max.get(healed_id, 0)))
			if healed > 0:
				_spawn_number(str(event.get("target_id", "")), "+%d" % healed, Color("#70d994"))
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
		"status_applied":
			_update_impact_status_pose(event, true)
			_set_accuracy_and_dodge_from_event(event)
			_status_presenter.flash(str(event.get("target_id", "")), str(event.get("status_id", "")))
		"status_removed":
			_update_impact_status_pose(event, false)
			_status_presenter.set_visible(str(event.get("target_id", "")), str(event.get("status_id", "")), false)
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
		"cycle_completed":
			if actor_id == "enemy":
				_enemy_played.clear()
				for slot in _enemy_sequence_slots.get_children():
					(slot as BattleAbilitySlot).modulate = Color.WHITE
			elif _extra_enemy_views.has(actor_id):
				(_extra_enemy_views[actor_id] as BattleSupportEnemyView).reset_played()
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
	var status_animator: BattleFigureAnimator = _impact_animators.get(target_id)
	if status_animator != null:
		status_animator.react_to_status_hit(event)
	var hp_damage: int = BattleImpactProfile.hp_damage(event)
	var equipment_only := bool(event.get("equipment_damage_only", false))
	var block_damage: int = 0 if equipment_only else BattleImpactProfile.block_damage(event)
	var numbers: Array[Dictionary] = []
	if event.has("energy_loss"):
		_set_display_energy(target_id, int(event.get("energy_after", 0)))
		if not BattleImpactProfile.is_miss(event):
			var energy_loss: int = int(event.energy_loss)
			var blocked: bool = bool(event.get("energy_strike_blocked", false))
			numbers.append({"text": "БЛОК" if blocked else "−%d Эн." % energy_loss, "ink": Color("#67c8ff")})
	if block_damage > 0:
		numbers.append({"text": "−%d" % block_damage, "ink": Color("#67c8ff")})
	if equipment_only and int(event.get("armor_wear", {}).get("amount", 0)) > 0:
		numbers.append({"text": "−%d" % int(event.armor_wear.amount), "ink": Color("#d9b17a")})
	if hp_damage > 0:
		var critical: bool = BattleImpactProfile.is_critical(event)
		var text: String = ("КРИТ −%d" if critical else "−%d") % hp_damage
		var ink: Color = config.critical_color if critical and config != null else Color("#ff6969")
		numbers.append({"text": text, "ink": ink})
	if numbers.is_empty():
		if bool(event.get("dodged", false)):
			numbers.append({"text": "УКЛОНЕНИЕ", "ink": Color("#83e7bb")})
		elif bool(event.get("missed", false)):
			numbers.append({"text": "ПРОМАХ", "ink": Color("#c1cad2")})
		else:
			numbers.append({"text": "0", "ink": Color("#c1cad2")})
	var previous: Variant = _attack_numbers.get(target_id)
	if is_instance_valid(previous):
		previous.hide()
		previous.queue_free()
	_attack_numbers[target_id] = _spawn_numbers(target_id, numbers)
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
	var attack_pose := actor.current_pose if actor != null else null
	if is_instance_valid(_environment) and (attack_pose == null or not attack_pose.suppress_impact_visual):
		var visual_profile := config if config != null else impact_profile
		var target_animator: BattleFigureAnimator = _impact_animators.get(target_id)
		var contact := target.get_global_transform() * (target.size * Vector2(0.5, 0.5))
		var ground := target.get_global_transform() * (target.size * Vector2(0.5, 0.75))
		if target_animator != null and is_instance_valid(_impact_layer):
			var pose := target_animator.current_pose
			contact = _impact_layer.get_global_transform() * target_animator.visible_point(pose.hit_anchor if pose != null else Vector2(0.5, 0.5))
			ground = _impact_layer.get_global_transform() * target_animator.visible_point(pose.ground_anchor if pose != null else Vector2(0.5, 0.75))
		var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
		var beam_visual: BattleBeamVisual = actor.profile.resolve_beam_visual(str(event.get("ability_id", ""))) if actor != null and actor.profile != null else null
		var magical := (ability != null and ability.damage_delivery == AbilityDefinition.DamageDelivery.MAGIC) or (beam_visual != null and beam_visual.applies_to(ability) and (beam_visual.magic_only or beam_visual.motion == BattleBeamVisual.Motion.EXTEND))
		_environment.contact_reaction(event, visual_profile, contact, ground, magical)
	if not BattleImpactProfile.is_miss(event):
		if hp_damage > 0:
			target.modulate = Color("#ff6464")
		elif block_damage > 0:
			target.modulate = Color("#81c9ff")
		else:
			target.modulate = Color("#d0d5de")
	_set_accuracy_and_dodge_from_event(event)
	_set_block_display(target_id, int(event.get("active_block_after", 0)))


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
		(_extra_hero_views[actor_id] as BattleSupportEnemyView).set_block(amount)
		return
	if _extra_enemy_views.has(actor_id):
		(_extra_enemy_views[actor_id] as BattleSupportEnemyView).set_block(amount)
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
	var portrait: TextureRect = _impact_portraits.get(actor_id) as TextureRect
	if portrait == null or _impact_layer == null:
		return null
	var group := HBoxContainer.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.z_index = 2
	group.add_theme_constant_override("separation", 12)
	_impact_layer.add_child(group)
	for number in numbers:
		var label := Label.new()
		label.text = str(number["text"])
		label.add_theme_font_size_override("font_size", 31)
		label.add_theme_color_override("font_color", number["ink"])
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.add_child(label)
	group.size = group.get_combined_minimum_size()
	var travel: float = 54.0
	var field: Rect2 = _impact_field_rect
	var center_x: float = portrait.position.x + portrait.size.x * 0.5 + x_offset
	group.position = Vector2(
		clampf(center_x - group.size.x * 0.5, field.position.x, maxf(field.position.x, field.end.x - group.size.x)),
		maxf(portrait.position.y - group.size.y, field.position.y + travel))
	var float_tween: Tween = group.create_tween()
	float_tween.tween_property(group, "position:y", group.position.y - travel, 0.98)
	float_tween.parallel().tween_property(group, "modulate:a", 0.0, 0.98).set_delay(0.32)
	float_tween.tween_callback(group.queue_free)
	return group


func _exit_tree() -> void:
	_disconnect_hero_refresh()
	var audio := GameAudioManager.instance(get_tree())
	if is_instance_valid(audio):
		audio.end_battle_audio(self)
	if is_instance_valid(_active_impact_effect):
		_active_impact_effect.stop_sound()
	_active_impact_effect = null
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
	_layout_party_cards()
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
			var view: BattleSupportEnemyView = _extra_hero_views[actor_id] as BattleSupportEnemyView
			view.refresh_health(actor)
			view.refresh_stats(actor)
		elif _extra_enemy_views.has(actor_id):
			_set_extra_enemy_health(actor_id, actor.health, actor.max_health)
			var view: BattleSupportEnemyView = _extra_enemy_views[actor_id]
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
	_layout_party_cards()
	_refresh_energy_labels()
	_round_event_cursor = state.events.size()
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
		call_deferred("_continue_round_after_layout")


## При проигрывании показываем снимок результата события, а не конечное
## состояние уже рассчитанной фазы.
func _set_extra_hero_health(actor_id: String, health: int, maximum: int) -> void:
	_extra_hero_hp[actor_id] = health
	_extra_hero_max[actor_id] = maximum
	var view: BattleSupportEnemyView = _extra_hero_views.get(actor_id) as BattleSupportEnemyView
	if view != null:
		view.set_health(health, maximum)


func _set_extra_enemy_health(actor_id: String, health: int, maximum: int) -> void:
	_extra_enemy_hp[actor_id] = health
	_extra_enemy_max[actor_id] = maximum
	_clear_enemy_inspection_on_death(actor_id, health)
	if actor_id == BattleState.SUPPORT_ENEMY_ID:
		_visible_support_hp = health
		_visible_support_max = maximum
	var view: BattleSupportEnemyView = _extra_enemy_views.get(actor_id) as BattleSupportEnemyView
	if view != null:
		view.set_health(health, maximum)
	_refresh_mounted_details()


func _set_accuracy_and_dodge_from_event(event: Dictionary) -> void:
	if not event.has("dodge_after"):
		return
	var target_id: String = str(event.get("target_id", ""))
	if _extra_hero_views.has(target_id):
		(_extra_hero_views[target_id] as BattleSupportEnemyView).set_precision(int(event.get("dodge_after", 0)), int(event.get("accuracy_after", 0)))
		return
	if _extra_enemy_views.has(target_id):
		(_extra_enemy_views[target_id] as BattleSupportEnemyView).set_precision(int(event.get("dodge_after", 0)), int(event.get("accuracy_after", 0)))
		return
	var dodge_label: Label = _hero_dodge_value if target_id == "hero" else _enemy_dodge_value
	var accuracy_label: Label = _hero_accuracy_value if target_id == "hero" else _enemy_accuracy_value
	dodge_label.text = "%d%%" % int(event.get("dodge_after", 0))
	accuracy_label.text = "%d%%" % (BattleParticipant.PERCENT_SCALE + int(event.get("accuracy_after", 0)))


func _refresh_accuracy_and_dodge() -> void:
	if _combat == null:
		return
	var hero: BattleParticipant = _combat.battle_state.get_hero()
	var enemy: BattleParticipant = _combat.battle_state.get_enemy()
	if hero == null or enemy == null:
		return
	_hero_attack_value.text = str(_basic_strike_damage(hero))
	_enemy_attack_value.text = str(_basic_strike_damage(enemy))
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
		var view: BattleSupportEnemyView = _extra_hero_views[hero_id] as BattleSupportEnemyView
		if view.visible:
			view.refresh_stats(_combat.battle_state.get_participant(hero_id))
	for actor_id in _extra_enemy_views:
		(_extra_enemy_views[actor_id] as BattleSupportEnemyView).refresh_stats(_combat.battle_state.get_participant(actor_id))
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
	for index in range(_sequence_slots.get_child_count()):
		var selected: bool = index == _selected_manual_slot
		(_sequence_slots.get_child(index) as BattleAbilitySlot).set_current(selected)


func _bind_target_portrait(portrait: TextureRect, actor_id: String) -> void:
	portrait.z_index = BattleEnvironment.DrawOrder.FIGURES - BattleEnvironment.DrawOrder.HUD
	var slot := BattleActorView.new()
	slot.attach(portrait)
	_figure_slots[portrait] = slot
	var meter: HealthMeter
	if actor_id == "hero":
		meter = _hero_health_meter
	elif actor_id == "enemy":
		meter = _enemy_health_meter
	elif _extra_hero_views.has(actor_id):
		meter = (_extra_hero_views[actor_id] as BattleSupportEnemyView).resource_meter()
	elif _extra_enemy_views.has(actor_id):
		meter = (_extra_enemy_views[actor_id] as BattleSupportEnemyView).resource_meter()
	if meter != null:
		slot.attach_resources(meter)
	var existing_marker := _turn_frame_overlays.get(actor_id) as Panel
	if existing_marker != null:
		slot.set_turn_marker(existing_marker)
	portrait.gui_input.connect(_on_target_portrait_input.bind(actor_id))
	_target_portraits[actor_id] = portrait
	if actor_id == "enemy" or _extra_enemy_views.has(actor_id):
		for control in [portrait, slot]:
			control.mouse_entered.connect(_on_enemy_hover_entered.bind(actor_id))
			control.mouse_exited.connect(_on_enemy_hover_exited.bind(actor_id))
		return
	var outline := Panel.new()
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(outline)
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var border := StyleBoxFlat.new()
	border.bg_color = Color.TRANSPARENT
	border.border_color = Color("#f5c568")
	border.set_border_width_all(4)
	border.set_corner_radius_all(8)
	outline.add_theme_stylebox_override("panel", border)
	_target_outlines[actor_id] = outline
	outline.hide()


func _open_hero_profile(actor_id: String) -> void:
	if _combat == null or not _combat.battle_state.hero_ids().has(actor_id):
		return
	var source: HeroState = _combat.hero_sources.get(actor_id) as HeroState
	var actor: BattleParticipant = _combat.battle_state.get_participant(actor_id)
	if source == null or actor == null:
		return
	_hero_profile.open_for(source, actor, true)
	_hero_profile.move_to_front()


func _on_inspection_long_press() -> void:
	if _inspection_touch_index < 0 or _inspection_actor_id.is_empty():
		return
	_inspection_triggered = true
	_open_hero_profile(_inspection_actor_id)


func _clear_inspection_touch() -> void:
	_inspection_timer.stop()
	_inspection_touch_index = -1
	_inspection_actor_id = ""
	_inspection_touch_position = Vector2.ZERO
	_inspection_triggered = false


func _on_target_portrait_input(event: InputEvent, actor_id: String) -> void:
	if _combat == null:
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
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _inspection_touch_index and drag.position.distance_to(_inspection_touch_position) > LONG_PRESS_MOVE_TOLERANCE:
			_clear_inspection_touch()
		return
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if actor_id in _combat.battle_state.hero_ids():
			if touch.pressed:
				_clear_inspection_touch()
				_inspection_touch_index = touch.index
				_inspection_actor_id = actor_id
				_inspection_touch_position = touch.position
				_inspection_timer.start()
				return
			if touch.index != _inspection_touch_index or actor_id != _inspection_actor_id:
				return
			var was_long_press: bool = _inspection_triggered
			_clear_inspection_touch()
			if was_long_press:
				get_viewport().set_input_as_handled()
				return
			pressed = true
		else:
			pressed = touch.pressed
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
			_execute_round_turn(actor_id, _selected_round_ability_id)
			return
		if _selected_round_ability_id.is_empty() and actor_id in _combat.battle_state.hero_ids():
			_select_hero_view(actor_id)
		return
	if not pressed or not _manual_started or _selected_manual_slot < 0 or _is_playing_back:
		return
	var ability: AbilityDefinition = AbilityCatalog.get_ability(_hero_chain[_selected_manual_slot])
	if not _combat.battle_state.create_context().target_ids("hero", ability).has(actor_id):
		return
	get_viewport().set_input_as_handled()
	_play_selected_manual_action(actor_id)


func _refresh_target_outlines() -> void:
	var valid_targets: Array[String] = []
	if _round_mode and not _is_playing_back:
		var actor_id: String = _round_next_actor()
		if actor_id in _combat.battle_state.hero_ids():
			var ability: AbilityDefinition = _selected_round_ability()
			if ability != null and actor_id == _selected_hero_id and AbilityCatalog.round_hero_unavailable_reason(_combat.battle_state.get_participant(actor_id), ability.ability_id).is_empty():
				valid_targets = _combat.battle_state.create_context().target_ids(actor_id, ability)
	elif _manual_started and not _is_playing_back and _selected_manual_slot >= 0 and _combat.battle_state.flow.stage != BattleFlow.Stage.FINISHED:
		var ability: AbilityDefinition = AbilityCatalog.get_ability(_hero_chain[_selected_manual_slot])
		valid_targets = _combat.battle_state.create_context().target_ids("hero", ability)
	for actor_id in _target_portraits:
		var valid := valid_targets.has(str(actor_id))
		var outline := _target_outlines.get(actor_id) as Panel
		if outline != null:
			outline.visible = valid
		var portrait: TextureRect = _target_portraits[actor_id]
		var cursor := Control.CURSOR_POINTING_HAND if valid else Control.CURSOR_ARROW
		portrait.mouse_default_cursor_shape = cursor
		(_figure_slots[portrait] as BattleFigureSlot).mouse_default_cursor_shape = cursor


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
