class_name BattleResourceBar
extends Control

enum Kind { HERO_HEALTH, MONSTER_HEALTH, BOSS_HEALTH, HERO_ENERGY, MONSTER_ENERGY }

const DISPLAY_FONT: Font = preload("res://themes/battle_display_font.tres")
const DISPLAY_SCALE := 1.3
const MAX_HEIGHT := 52.0 * DISPLAY_SCALE

@export var kind: Kind = Kind.HERO_HEALTH
@export_range(0.1, 2.0) var width_fraction: float = 0.988
@export var maximum_width: float = 236.6
@export_range(0.05, 0.5) var font_height_fraction: float = 0.20
var fraction: float = 1.0
var _art: TextureRect
var _caption: Label
var _energy_caption: Label
var energy_fraction: float = 0.0
var _material: ShaderMaterial
var _fit_width: float = 150.0
var _fit_font: int = 13
var _fit_limit: float = MAX_HEIGHT


static func health_kind(actor: BattleParticipant, definition: MonsterDefinition = null) -> Kind:
	if actor == null or actor.team_id == "heroes":
		return Kind.HERO_HEALTH
	if definition == null:
		definition = MonsterCatalog.definition(actor.definition_id)
	return Kind.BOSS_HEALTH if definition != null and definition.rank == MonsterDefinition.Rank.BOSS else Kind.MONSTER_HEALTH


static func style_name(label: Label) -> void:
	label.add_theme_font_override("font", DISPLAY_FONT)
	label.add_theme_color_override("font_color", Color("#ead3a5"))
	label.add_theme_color_override("font_outline_color", Color("#170f0b"))
	label.add_theme_constant_override("outline_size", 4)


func _ready() -> void:
	_art = %Art
	_caption = %HealthCaption
	_energy_caption = %EnergyCaption
	_material = ShaderMaterial.new()
	_material.shader = BAR_SHADER
	_art.material = _material
	_energy_caption.hide()
	configure(kind)


func configure(value: Kind) -> void:
	var previous_text := _caption.text if _caption != null else ""
	kind = value
	if _energy_caption == null:
		return
	%HeroArt.visible = kind == Kind.HERO_HEALTH
	%MonsterArt.visible = kind != Kind.HERO_HEALTH
	_art = %HeroArt if kind == Kind.HERO_HEALTH else %MonsterArt
	_caption = _art.get_node("HealthCaption")
	_material = _art.material as ShaderMaterial
	if not previous_text.is_empty():
		_caption.text = previous_text
	_material.set_shader_parameter("fraction", fraction)
	_material.set_shader_parameter("energy_fraction", energy_fraction)
	fit(_fit_width, _fit_font, _fit_limit)


func fit(width: float, font_size: int, height_limit: float = MAX_HEIGHT) -> void:
	_fit_width = width
	_fit_font = font_size
	_fit_limit = height_limit
	if _art == null:
		return
	var texture := _art.texture
	var bar_width := minf(width * width_fraction, maximum_width)
	var height := minf(bar_width * texture.get_height() / texture.get_width(), height_limit)
	custom_minimum_size = Vector2(0, height)
	var actual_width := minf(bar_width, height * texture.get_width() / texture.get_height())
	_art.offset_left = -actual_width * 0.5
	_art.offset_right = actual_width * 0.5
	_art.offset_top = -height * 0.5
	_art.offset_bottom = height * 0.5
	for label in [_caption, _energy_caption]:
		var bounds := (HEALTH_BOUNDS if kind == Kind.HERO_HEALTH else MONSTER_BOUNDS) if label == _caption else ENERGY_BOUNDS
		label.set_anchors_preset(Control.PRESET_CENTER)
		label.offset_left = (bounds.x - 0.5) * actual_width
		label.offset_right = (bounds.z - 0.5) * actual_width
		var text_size := clampi(mini(roundi(font_size * DISPLAY_SCALE), roundi(height * 0.20)), 8, roundi(13 * DISPLAY_SCALE))
		label.add_theme_font_size_override("font_size", text_size)


func set_amount(current: int, maximum: int, prefix: String = "") -> void:
	var amount := clampi(current, 0, maxi(maximum, 0))
	set_caption("%s%d / %d" % [prefix, amount, maxi(maximum, 0)])
	set_fraction(float(amount) / float(maxi(maximum, 1)))


func set_caption(value: String) -> void:
	if _caption != null:
		_caption.text = value


func set_fraction(value: float) -> void:
	fraction = clampf(value, 0.0, 1.0)
	if _material != null:
		_material.set_shader_parameter("fraction", fraction)


func update_energy(actor: BattleParticipant, amount: int) -> void:
	var enabled := kind == Kind.HERO_HEALTH and actor != null and actor.max_energy > 0 and actor.energy_enabled
	energy_fraction = float(clampi(amount, 0, actor.max_energy)) / float(actor.max_energy) if enabled else 0.0
	if _material != null:
		_material.set_shader_parameter("energy_fraction", energy_fraction)
	if _energy_caption != null:
		_energy_caption.visible = enabled
		_energy_caption.text = "%d / %d" % [clampi(amount, 0, actor.max_energy), actor.max_energy] if enabled else ""


static func extra_energy_caption(actor: BattleParticipant, caption: String) -> String:
	if actor == null or actor.max_energy <= 0 or not actor.energy_enabled:
		return caption
	var lines := caption.split("\n")
	return "\n".join(lines.slice(1))
