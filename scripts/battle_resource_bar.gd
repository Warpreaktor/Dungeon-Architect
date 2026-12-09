class_name BattleResourceBar
extends Control

enum Kind { HERO_HEALTH, MONSTER_HEALTH, BOSS_HEALTH, HERO_ENERGY, MONSTER_ENERGY }

const DISPLAY_FONT: Font = preload("res://themes/battle_display_font.tres")
const BAR_SHADER: Shader = preload("res://shaders/battle_resource_bar.gdshader")
const ART: Array[Texture2D] = [
	preload("res://assets/hud/battle/hero_health.png"),
	preload("res://assets/hud/battle/monster_health.png"),
	preload("res://assets/hud/battle/boss_health.png"),
	preload("res://assets/hud/battle/hero_energy.png"),
	preload("res://assets/hud/battle/monster_energy.png")]
const FILL_BOUNDS: Array[Vector4] = [
	Vector4(0.184, 0.409, 0.925, 0.616),
	Vector4(0.197, 0.390, 0.917, 0.585),
	Vector4(0.190, 0.407, 0.921, 0.611),
	Vector4(0.088, 0.426, 0.912, 0.652),
	Vector4(0.101, 0.421, 0.904, 0.567)]

var kind: Kind = Kind.HERO_HEALTH
var fraction: float = 1.0
var _art: TextureRect
var _caption: Label
var _material: ShaderMaterial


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
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_SCALE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_material = ShaderMaterial.new()
	_material.shader = BAR_SHADER
	_art.material = _material
	_caption = Label.new()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.clip_text = true
	_caption.add_theme_color_override("font_color", Color("#fff1d5"))
	_caption.add_theme_color_override("font_outline_color", Color("#170d09"))
	_caption.add_theme_constant_override("outline_size", 3)
	add_child(_caption)
	configure(kind)
	fit(150.0, 13)


func configure(value: Kind) -> void:
	kind = value
	if _art == null:
		return
	_art.texture = ART[kind]
	var bounds := FILL_BOUNDS[kind]
	_material.set_shader_parameter("fill_bounds", bounds)
	_material.set_shader_parameter("blue", kind >= Kind.HERO_ENERGY)
	_material.set_shader_parameter("fraction", fraction)
	_caption.anchor_left = bounds.x
	_caption.anchor_right = bounds.z
	_caption.offset_left = 0.0
	_caption.offset_right = 0.0
	_caption.anchor_top = (bounds.y + bounds.w) * 0.5
	_caption.anchor_bottom = _caption.anchor_top


func fit(width: float, font_size: int, height_limit: float = 52.0) -> void:
	var height := minf(clampf(width * 0.29, 26.0, 52.0), height_limit)
	custom_minimum_size = Vector2(0, height)
	if _caption == null:
		return
	var text_size := clampi(mini(font_size, roundi(height * 0.32)), 9, 15)
	_caption.add_theme_font_size_override("font_size", text_size)
	_caption.offset_top = -float(text_size + 5) * 0.5
	_caption.offset_bottom = float(text_size + 5) * 0.5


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
	visible = actor != null and actor.max_energy > 0
	if not visible:
		return
	configure(Kind.HERO_ENERGY if actor.team_id == "heroes" else Kind.MONSTER_ENERGY)
	set_amount(amount, actor.max_energy, "Эн. ")


static func extra_energy_caption(actor: BattleParticipant, caption: String) -> String:
	if actor == null or actor.max_energy <= 0 or not actor.energy_enabled:
		return caption
	var lines := caption.split("\n")
	return "\n".join(lines.slice(1))
