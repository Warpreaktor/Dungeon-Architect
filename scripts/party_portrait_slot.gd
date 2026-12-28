class_name PartyPortraitSlot
extends VBoxContainer

signal status_info_requested(title: String, description: String)
signal character_requested(member: HeroState)

# Размеры элементов одной карточки на карте: ширина всех зон совпадает.
const STATUS_MAX_ICONS: int = 4
const CRITICAL_TEXTURES: Dictionary = {
	"head": preload("res://assets/hud/durability/head.png"),
	"body": preload("res://assets/hud/durability/body.png"),
	"gloves": preload("res://assets/hud/durability/gloves.png"),
	"boots": preload("res://assets/hud/durability/boots.png"),
	"belt": preload("res://assets/hud/durability/belt.png")
}
const HIT_IN_SECONDS: float = 0.13
const HIT_OUT_SECONDS: float = 0.24
const HIT_COLOR: Color = Color(1.0, 0.25, 0.25, 1.0)
const STATUS_TEXTURES: Dictionary = {
	"bleeding": preload("res://assets/abilities/statuses/bleeding.png"),
	"fallen_hero_infection": preload("res://assets/abilities/fallen_hero/rotten_bite.png"),
	"strength": preload("res://assets/icons/potions/potion_strength_small.png"),
	"vitality": preload("res://assets/icons/potions/potion_vitality_small.png"),
	"vision": preload("res://assets/icons/potions/potion_vision_small.png")
}
const DEFAULT_STATUS_ICON: Texture2D = preload("res://assets/icons/map_objects/trigger.png")
const HEALTH_TEXT_COLOR: Color = Color("#ffffff")
const HEALTH_TEXT_DISABLED_COLOR: Color = Color("#c5cbd1")
const BADGE_BACKGROUND_COLOR: Color = Color("#1b2632")
const BADGE_BORDER_COLOR: Color = Color("#637789")
const BADGE_CORNER_RADIUS: int = 4
const BADGE_BORDER_WIDTH: int = 1

var _portrait: TextureRect
var _badges: HBoxContainer
var _critical_grid: GridContainer
var _critical_icons: Dictionary = {}
var _health: Label
var _energy: Label
var _health_bar: ProgressBar
var _hit_tween: Tween
var _member: HeroState
var _normal_tint: Color = Color.WHITE


func _ready() -> void:
	_portrait = $PortraitBox/Portrait
	_portrait.gui_input.connect(_on_portrait_input)
	_health_bar = $HealthBox/HealthBar
	_health = $HealthBox/Health
	_energy = $Energy
	_critical_grid = $CriticalEquipment
	_badges = $Badges
	for slot_id in CRITICAL_TEXTURES:
		var icon := TextureRect.new()
		icon.name = slot_id
		icon.texture = CRITICAL_TEXTURES[slot_id]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2.ONE * (($PortraitBox.custom_minimum_size.x - (_critical_grid.columns - 1) * _critical_grid.get_theme_constant("h_separation")) / _critical_grid.columns)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.hide()
		_critical_grid.add_child(icon)
		_critical_icons[slot_id] = icon
	_critical_grid.hide()



func _badge_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = BADGE_BACKGROUND_COLOR
	style.border_color = BADGE_BORDER_COLOR
	style.set_border_width_all(BADGE_BORDER_WIDTH)
	style.set_corner_radius_all(BADGE_CORNER_RADIUS)
	return style


func display_member(member: HeroState) -> void:
	_member = member
	if member == null:
		_update_critical_equipment(null)
		visible = false
		return
	visible = true
	_portrait.texture = member.definition.portrait if member.definition != null else null
	var name_text: String = member.definition.display_name if member.definition != null else "Герой"
	var max_health: int = member.effective_max_health()
	var energy := DescriptionTemplate.resource_amount(member.energy, member.effective_max_energy())
	_energy.text = "Эн. " + energy
	_portrait.tooltip_text = "%s: %d/%d HP · %s Энергия" % [name_text, member.health, max_health, energy]
	_health_bar.max_value = float(max_health)
	_health_bar.value = float(clampi(member.health, 0, max_health))
	_health.text = "%d / %d" % [member.health, max_health]
	_health.add_theme_color_override("font_color", HEALTH_TEXT_DISABLED_COLOR if member.health <= 0 else HEALTH_TEXT_COLOR)
	_normal_tint = Color(0.55, 0.55, 0.55) if member.health <= 0 else Color.WHITE
	if _hit_tween == null or not _hit_tween.is_running():
		_portrait.modulate = _normal_tint
	_update_critical_equipment(member)
	_update_badges(member)


func _update_critical_equipment(member: HeroState) -> void:
	var slots: Dictionary = {}
	if member != null:
		for record in member.critical_equipment():
			slots[str(record["slot_id"])] = true
	var has_critical := false
	for slot_id in _critical_icons:
		var icon: TextureRect = _critical_icons[slot_id]
		icon.visible = slots.has(slot_id)
		has_critical = has_critical or icon.visible
	_critical_grid.visible = has_critical


func show_damage(member: HeroState, hp: int, armor: int) -> bool:
	if _member != member or not visible:
		return false
	display_member(member)
	flash_damage()
	var numbers: Array[Dictionary] = []
	if hp > 0:
		numbers.append({"text": "−%d" % hp, "ink": FloatingDamageNumbers.HEALTH_COLOR})
	if armor > 0:
		numbers.append({"text": "−%d" % armor, "ink": FloatingDamageNumbers.ARMOR_COLOR})
	var box: Control = $PortraitBox
	FloatingDamageNumbers.spawn(box, numbers, box.size.x * 0.5, box.size.y * 0.8, Rect2(Vector2.ZERO, box.size), box.size.y * 0.35, maxi(16, roundi(box.size.x * 0.23)))
	return true


func flash_damage() -> void:
	if _portrait == null:
		return
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	_portrait.modulate = Color.WHITE
	_hit_tween = create_tween()
	_hit_tween.tween_property(_portrait, "modulate", HIT_COLOR, HIT_IN_SECONDS)
	_hit_tween.tween_property(_portrait, "modulate", Color.WHITE, HIT_OUT_SECONDS)
	_hit_tween.tween_property(_portrait, "modulate", HIT_COLOR, HIT_IN_SECONDS)
	_hit_tween.tween_property(_portrait, "modulate", _normal_tint, HIT_OUT_SECONDS)


func _update_badges(member: HeroState) -> void:
	for child in _badges.get_children():
		_badges.remove_child(child)
		child.queue_free()
	var effects: Array[Dictionary] = _effect_entries(member)
	var visible_count: int = mini(effects.size(), STATUS_MAX_ICONS)
	if visible_count == 0:
		return
	var icon_side: float = minf(_badges.custom_minimum_size.y,
		(_badges.custom_minimum_size.x - float(visible_count - 1) * _badges.get_theme_constant("separation")) / float(visible_count))
	for i in range(visible_count):
		var entry: Dictionary = effects[i]
		var icon := Button.new()
		icon.icon = STATUS_TEXTURES.get(str(entry["id"]), DEFAULT_STATUS_ICON)
		icon.expand_icon = true
		icon.custom_minimum_size = Vector2(icon_side, icon_side)
		var style: StyleBoxFlat = _badge_style()
		for state in ["normal", "hover", "pressed", "focus"]:
			icon.add_theme_stylebox_override(state, style)
		icon.tooltip_text = "%s\n%s" % [entry["name"], entry["description"]]
		icon.pressed.connect(_on_status_pressed.bind(str(entry["name"]), str(entry["description"])))
		_badges.add_child(icon)


func _effect_entries(member: HeroState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for status_id in member.overworld_statuses:
		var status: Dictionary = member.overworld_statuses[status_id]
		var label: String = str(status.get("label", status_id))
		result.append({"id": str(status_id), "name": label,
			"description": BattleStatusRules.describe(status)})
	if member.strength_phases > 0:
		result.append({"id": "strength", "name": "Усиление атаки", "description": "Атака +%d, осталось фаз: %d." % [member.strength_bonus, member.strength_phases]})
	if member.vitality_phases > 0:
		result.append({"id": "vitality", "name": "Живучесть", "description": "Получаемый урон −%d%%, осталось фаз: %d." % [member.vitality_percent, member.vitality_phases]})
	if member.vision_phases > 0:
		result.append({"id": "vision", "name": "Всевиденье", "description": "Бонус обзора +%d, осталось фаз: %d." % [member.vision_bonus, member.vision_phases]})
	return result


func _on_status_pressed(title: String, description: String) -> void:
	status_info_requested.emit(title, description)


func _on_portrait_input(event: InputEvent) -> void:
	if _member == null:
		return
	var tapped: bool = false
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		tapped = mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		tapped = (event as InputEventScreenTouch).pressed
	if not tapped:
		return
	character_requested.emit(_member)
