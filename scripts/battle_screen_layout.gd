@tool
class_name BattleScreenLayout
extends Node

@export_group("Formation layout")
@export_range(0.0, 0.1) var party_gap_fraction: float = 0.012
@export var minimum_party_gap: int = 4
@export var maximum_party_gap: int = 10
@export_range(0.0, 0.2) var resource_height_fraction: float = 0.11
@export var minimum_resource_height: float = 26.0
@export var maximum_resource_height: float = 52.0

var _screen: Control
var _environment: BattleEnvironment
var _battlefield: HBoxContainer
var _hero_party: HBoxContainer
var _enemy_party: HBoxContainer
var _hero_slot: BattleActorView
var _ground_spacers: Array[Control] = []
var _formation_placeholders: Dictionary[Control, Control] = {}
var _formation_edge_spacers: Dictionary[Control, Control] = {}
var _card_slots: Dictionary[Control, BattleActorView] = {}
var _preview_elapsed: float = 0.0
var _configured := false
var _active_hero_card: BattleActiveHeroCard
var _active_enemy_card: BattleActiveHeroCard
var _bottom_layout: BoxContainer
var _compact_hud_row: HBoxContainer
var _enemy_hud: VBoxContainer
var _actions_column: VBoxContainer

func _ready() -> void:
	set_process(Engine.is_editor_hint())
	if Engine.is_editor_hint():
		call_deferred("setup")


func setup() -> void:
	if _configured:
		return
	_screen = get_parent() as Control
	_environment = _screen.get_node("BattleEnvironment")
	_battlefield = _screen.get_node("OuterMargin/Main/Battlefield")
	_hero_party = _battlefield.get_node("HeroSide/HeroParty")
	_enemy_party = _battlefield.get_node("EnemySide/EnemyParty")
	_hero_slot = _battlefield.get_node("%HeroSlot")
	var bottom := _screen.get_node("OuterMargin/Main/BottomPanel")
	_active_hero_card = bottom.get_node("%ActiveHeroCard")
	_active_enemy_card = bottom.get_node("%ActiveEnemyCard")
	_bottom_layout = bottom.get_node("%BottomLayout")
	_compact_hud_row = bottom.get_node("%CompactHudRow")
	_enemy_hud = bottom.get_node("%EnemyHud")
	_actions_column = bottom.get_node("%ActionsColumn")
	for party in [_hero_party, _enemy_party]:
		_ground_spacers.append(party.get_parent().get_node("GroundOffset"))
		_formation_edge_spacers[party] = party.get_node("FormationInset")
		for card in party.get_children():
			if not card is PanelContainer:
				continue
			_formation_placeholders[card] = party.get_node(str(card.name) + "Space")
			var slot: BattleActorView = card.find_child("HeroSlot", true, false) if card.name == "HeroCard" else (card.find_child("EnemySlot", true, false) if card.name == "EnemyCard" else card.find_child("ActorSlot", true, false))
			_card_slots[card] = slot
			slot.setup_visual_nodes()
			if Engine.is_editor_hint() and card.visible:
				slot.preview_figure()
	_configured = true


func _process(delta: float) -> void:
	if not Engine.is_editor_hint() or not _configured:
		return
	_preview_elapsed += delta
	if _preview_elapsed < 0.10:
		return
	_preview_elapsed = 0.0
	for card in _card_slots:
		if card.visible:
			_card_slots[card].preview_figure()
	refresh_bottom_layout()
	resize_chain_slots()
	layout_environment()
	fit_party_cards(_hero_party)
	fit_party_cards(_enemy_party)
	place_parties_on_ground()


func layout_environment() -> void:
	if not _configured:
		return
	var bottom: Control = _screen.get_node("OuterMargin/Main/BottomPanel")
	var bottom_y := (_screen.get_global_transform().affine_inverse() * bottom.global_position).y if bottom.visible else _screen.size.y
	_environment.set_stage_rect(Rect2(Vector2.ZERO, Vector2(_screen.size.x, clampf(bottom_y, 0.0, _screen.size.y))))
	place_parties_on_ground()


func order_party_formation(party: HBoxContainer, order: Array[Control]) -> void:
	for card in order:
		party.move_child(card, party.get_child_count() - 1)
		party.move_child(_formation_placeholders[card], party.get_child_count() - 1)
	party.move_child(_formation_edge_spacers[party], 0 if party == _hero_party else party.get_child_count() - 1)


func _fit_labels(card: Control, font_size: int) -> void:
	for label in card.find_children("*", "Label", true, false):
		if label.name in ["HeroEnergy", "HeroDurability", "EnemyEnergy", "MountedDetails", "Energy", "Durability", "HealthValue"]:
			label.clip_text = true
			label.add_theme_font_size_override("font_size", font_size)


func resize_chain_slots() -> void:
	if not _configured:
		return
	var scroll: ScrollContainer = _screen.get_node("OuterMargin/Main/BottomPanel/ActionsMargin/BottomLayout/ActionsColumn/SequenceSides/SequenceScroll")
	var slots: BattleAbilityBar = scroll.get_node("SequenceSlots")
	if scroll.size.x <= 0.0:
		return
	var preferred_height := clampf(_screen.size.y * slots.height_fraction, slots.minimum_panel_height, slots.maximum_panel_height)
	slots.fit_available(scroll.size.x, preferred_height)
	var bar_height := slots.panel_size().y
	if slots.get_minimum_size().x > scroll.size.x:
		bar_height += scroll.get_h_scroll_bar().get_combined_minimum_size().y
	scroll.custom_minimum_size.y = ceilf(bar_height)


func place_parties_on_ground() -> void:
	if _ground_spacers.is_empty() or _environment.profile == null:
		return
	var field_origin: Vector2 = _screen.get_global_transform().affine_inverse() * _battlefield.global_position
	var ground_y: float = _environment.layout_image_rect().position.y + _environment.layout_image_rect().size.y * _environment.profile.ground_line
	var slot_height: float = _hero_slot.custom_minimum_size.y
	var margin: MarginContainer = _hero_party.get_node("HeroCard/HeroMargin")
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


func fit_party_cards(party: HBoxContainer) -> void:
	if not _configured:
		return
	var count: int = HeroPartyRules.MAX_PARTY_SIZE if party == _hero_party else MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS
	var margins: MarginContainer = _screen.get_node("OuterMargin")
	var available: float = maxf(_screen.size.x - margins.get_theme_constant("margin_left") - margins.get_theme_constant("margin_right") - _battlefield.get_theme_constant("separation"), 0.0) * 0.5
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
		var slot: BattleActorView = _card_slots[card]
		var card_portrait: TextureRect = slot.portrait
		var depth := BattleFigureLayout.lane_offset(index, count, depth_span) - depth_span
		var member_side := side if BattleFigureLayout.is_combat_figure(card_portrait) else minf(side, 160.0)
		slot.fit(member_side, side - member_side, depth + (side - member_side) * BattleFigureLayout.GROUND_POINT.y, visible_count > 1)
		var margin := card.get_child(0) as MarginContainer
		var inset := margin.get_theme_constant("margin_left") + margin.get_theme_constant("margin_right")
		slot.fit_resources(maxf(1.0, width - inset), font_size, bar_height_limit)
		index += 1
		_fit_labels(card, font_size)


func _party_bar_height_limit(field_budget: float) -> float:
	return clampf(field_budget * resource_height_fraction * BattleResourceBar.DISPLAY_SCALE, minimum_resource_height * BattleResourceBar.DISPLAY_SCALE, maximum_resource_height * BattleResourceBar.DISPLAY_SCALE)


func _party_gap(available: float) -> int:
	return clampi(roundi(available * party_gap_fraction), minimum_party_gap, maximum_party_gap)


func _party_card_width(available: float, count: int, outer_clearance: float, edge_shift: float) -> float:
	var gap := _party_gap(available)
	var row_width := minf(available * BattleFigureLayout.FORMATION_WIDTH_FRACTION, available - edge_shift)
	var width := (row_width - gap * (count - 1)) / count
	var edge_width := (available + edge_shift - 2.0 * outer_clearance) / maxf(float(count - 1), 1.0) - gap
	return maxf(1.0, floorf(minf(width, edge_width)))


func _shared_figure_side(available: float, field_budget: float) -> float:
	return minf(BattleFigureLayout.slot_side(available, field_budget), maxf(1.0, field_budget - BattleFigureLayout.hud_reserve(field_budget)))


func _available_figure_height() -> float:
	var margins: MarginContainer = _screen.get_node("OuterMargin")
	var main: VBoxContainer = _screen.get_node("OuterMargin/Main")
	var height: float = _screen.size.y - margins.get_theme_constant("margin_top") - margins.get_theme_constant("margin_bottom")
	for child in main.get_children():
		if child != _battlefield and child.visible:
			height -= child.get_combined_minimum_size().y + main.get_theme_constant("separation")
	return maxf(height, 1.0)


func refresh_bottom_layout() -> void:
	if not _configured:
		return
	var outer := _screen.get_node("OuterMargin") as MarginContainer
	var panel := _screen.get_node("OuterMargin/Main/BottomPanel") as PanelContainer
	var margin := panel.get_node("ActionsMargin") as MarginContainer
	var width := _screen.size.x - outer.get_theme_constant("margin_left") - outer.get_theme_constant("margin_right")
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
