class_name BattleScreenLayout
extends Node

var _screen: Control
var _environment: BattleEnvironment
var _configured := false
var _active_hero_card: BattleActiveHeroCard
var _active_enemy_card: BattleActiveHeroCard
var _bottom_layout: BoxContainer
var _compact_hud_row: HBoxContainer
var _enemy_hud: VBoxContainer
var _actions_column: VBoxContainer

func setup() -> void:
	if _configured:
		return
	_screen = get_parent() as Control
	_environment = _screen.get_node("BattleEnvironment")
	var bottom := _screen.get_node("OuterMargin/Main/BottomPanel")
	_active_hero_card = bottom.get_node("%ActiveHeroCard")
	_active_enemy_card = bottom.get_node("%ActiveEnemyCard")
	_bottom_layout = bottom.get_node("%BottomLayout")
	_compact_hud_row = bottom.get_node("%CompactHudRow")
	_enemy_hud = bottom.get_node("%EnemyHud")
	_actions_column = bottom.get_node("%ActionsColumn")
	_configured = true


func layout_environment() -> void:
	if not _configured:
		return
	var bottom: Control = _screen.get_node("OuterMargin/Main/BottomPanel")
	var bottom_y := (_screen.get_global_transform().affine_inverse() * bottom.global_position).y if bottom.visible else _screen.size.y
	_environment.set_stage_rect(Rect2(Vector2.ZERO, Vector2(_screen.size.x, clampf(bottom_y, 0.0, _screen.size.y))))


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
