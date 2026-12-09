class_name BattleAbilitySlot
extends Button

## Одна ячейка алгоритма. Никакого собственного состояния боя:
## показывает AbilityDefinition и посылает номер выбранной ячейки.
signal slot_selected(index: int)
signal info_requested(content: String)

const ATTACK_ICON: Texture2D = preload("res://assets/icons/stats/24x24/attack.png")
const DEFENSE_ICON: Texture2D = preload("res://assets/icons/stats/24x24/defense.png")
const SUPPORT_ICON: Texture2D = preload("res://assets/icons/stats/24x24/health.png")
const SPECIAL_ICON: Texture2D = preload("res://assets/icons/stats/24x24/attack.png")
const INFO_BUTTON_SIDE: float = 30.0
const SPENT_MODULATE: Color = Color(0.48, 0.48, 0.48)


@onready var _slot_number: Label = $SlotMargin/Row/Labels/SlotNumber
@onready var _slot_name: Label = $SlotMargin/Row/Labels/SlotName
@onready var _slot_icon: AbilityIcon = $SlotMargin/Row/SlotIcon
@onready var _empty_icon: Label = $SlotMargin/Row/EmptyIcon

var slot_index: int = 0
var _invalid_tween: Tween
var _info_button: Button
var _illustrated_cell: bool = false


static func visual_icon(ability: AbilityDefinition) -> Texture2D:
	return AbilityIconCatalog.art_for(ability)


static func side_for_width(available_width: float, slot_count: int, gap: float, minimum: float, maximum: float) -> float:
	if slot_count <= 0:
		return minimum
	return clampf((available_width - gap * float(slot_count - 1)) / float(slot_count), minimum, maximum)


func _ready() -> void:
	pressed.connect(_notify_selection)
	_info_button = Button.new()
	_info_button.text = "ⓘ"
	_info_button.custom_minimum_size = Vector2.ONE * INFO_BUTTON_SIDE
	_info_button.size = _info_button.custom_minimum_size
	_info_button.focus_mode = Control.FOCUS_NONE
	_info_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_info_button.pressed.connect(_show_info)
	add_child(_info_button)
	resized.connect(_position_info_button)
	_position_info_button()
	_info_button.hide()


func _position_info_button() -> void:
	if _info_button != null:
		if _illustrated_cell:
			var side := clampf(size.x * 0.30, 12.0, INFO_BUTTON_SIDE)
			_info_button.add_theme_font_size_override("font_size", maxi(10, roundi(side * 0.75)))
			_info_button.custom_minimum_size = Vector2.ONE * side
			_info_button.size = _info_button.get_combined_minimum_size()
		_info_button.position = Vector2(maxf(0.0, size.x - _info_button.size.x), 0.0)


func _show_info() -> void:
	if not tooltip_text.is_empty():
		info_requested.emit(tooltip_text)


func configure(index: int, ability: AbilityDefinition, editable: bool, actor: BattleParticipant = null) -> void:
	slot_index = index
	_slot_number.text = "П" if ability != null and ability.passive else "%02d" % (index + 1)
	_slot_name.text = ability.display_name if ability != null else "Добавить"
	_slot_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_slot_icon.configure_ability(ability, actor)
	set_locked(false)
	_empty_icon.visible = not _slot_icon.visible
	_empty_icon.text = "+"
	tooltip_text = BattleAbilityTooltip.describe(ability, actor, index)
	disabled = not editable
	_info_button.visible = not tooltip_text.is_empty()


func use_illustrated_cell() -> void:
	_illustrated_cell = true
	custom_minimum_size = Vector2.ZERO
	for style in ["normal", "disabled", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(style, _cell_style(style in ["hover", "pressed", "focus"]))
	for margin in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		$SlotMargin.add_theme_constant_override(margin, 1)
	_info_button.flat = true
	_info_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_info_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	_info_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	_position_info_button()


func _cell_style(highlighted: bool) -> StyleBox:
	if not highlighted:
		return StyleBoxEmpty.new()
	var outline := StyleBoxFlat.new()
	outline.bg_color = Color.TRANSPARENT
	outline.border_color = Color("#f7c96b")
	outline.set_border_width_all(2)
	outline.set_corner_radius_all(4)
	return outline


func set_slot_number_visible(value: bool) -> void:
	_slot_number.visible = value


func _notify_selection() -> void:
	slot_selected.emit(slot_index)


func set_locked(value: bool) -> void:
	_slot_icon.set_locked(value)
	_slot_name.modulate = Color(0.65, 0.65, 0.65) if value else Color.WHITE
	_slot_number.modulate = _slot_name.modulate
	if value:
		_info_button.visible = not tooltip_text.is_empty()


func set_current(active: bool) -> void:
	if _illustrated_cell:
		add_theme_stylebox_override("normal", _cell_style(active))
		add_theme_stylebox_override("disabled", _cell_style(active))
		return
	if active:
		var focus := StyleBoxFlat.new()
		focus.bg_color = Color("#3e3220")
		focus.border_color = Color("#f7c96b")
		focus.set_border_width_all(3)
		focus.set_corner_radius_all(7)
		add_theme_stylebox_override("normal", focus)
		add_theme_stylebox_override("disabled", focus)
	else:
		remove_theme_stylebox_override("normal")
		remove_theme_stylebox_override("disabled")


func flash_empty() -> void:
	if _invalid_tween != null and _invalid_tween.is_valid():
		_invalid_tween.kill()
	_invalid_tween = create_tween()
	for i in range(3):
		_invalid_tween.tween_property(self, "modulate", Color(1.0, 0.22, 0.22), 0.12)
		_invalid_tween.tween_property(self, "modulate", Color.WHITE, 0.14)


## Вражеские приёмы скрыты до момента исполнения, но сам слот виден.
func configure_hidden(index: int) -> void:
	configure(index, null, false)
	_slot_name.text = "???"
	_empty_icon.text = "?"
	tooltip_text = ""
	_info_button.hide()


func reveal_enemy_action(ability: AbilityDefinition, participant: BattleParticipant) -> void:
	configure(slot_index, ability, false, participant)
