class_name AbilityIcon
extends TextureRect

enum State { NORMAL, INACTIVE, SPENT }

const LOCK_OVERLAY: Texture2D = preload("res://assets/ui/lock_overlay.png")

@onready var _background: TextureRect = $Background
@onready var _frame: TextureRect = $Frame
@onready var _rank_frame: Panel = $RankFrame
@onready var _lock_shade: ColorRect = $LockShade
@onready var _lock_overlay: TextureRect = $LockOverlay

var _state: State = State.NORMAL
var _locked: bool = false


func _ready() -> void:
	set_locked(_locked)


func configure(art: Texture2D, frame: Texture2D = null, background: Texture2D = null, state: State = State.NORMAL) -> void:
	texture = art
	_frame.texture = frame
	_background.texture = background
	_frame.visible = frame != null
	_rank_frame.hide()
	_background.visible = background != null
	visible = art != null or frame != null or background != null
	set_state(state)
	set_locked(false)


func configure_ability(ability: AbilityDefinition, actor: BattleParticipant = null, state: State = State.NORMAL) -> void:
	if ability == null:
		configure(null, null, null, state)
		return
	var style: AbilityIconStyle = AbilityIconCatalog.style_for_actor(actor)
	var monster: MonsterDefinition = MonsterCatalog.definition(actor.definition_id) if actor != null and actor.team_id == "enemies" else null
	var frame: Texture2D = style.frame_for_rank(monster.rank) if style != null and monster != null else null
	var background: Texture2D = style.background if style != null else null
	configure(AbilityIconCatalog.art_for(ability), frame, background, state)
	if monster != null and frame == null:
		var border := StyleBoxFlat.new()
		border.bg_color = Color.TRANSPARENT
		border.border_color = Color("#d5a957") if monster.rank == MonsterDefinition.Rank.BOSS else Color("#8195aa")
		border.set_border_width_all(3)
		border.set_corner_radius_all(7)
		_rank_frame.add_theme_stylebox_override("panel", border)
		_rank_frame.show()


func set_state(state: State) -> void:
	_state = state
	match state:
		State.INACTIVE:
			modulate = Color(0.52, 0.54, 0.60)
		State.SPENT:
			modulate = Color(0.48, 0.48, 0.48)
		_:
			modulate = Color.WHITE


func set_locked(value: bool) -> void:
	_locked = value
	if _lock_overlay == null:
		return
	_lock_shade.visible = value
	_lock_overlay.texture = LOCK_OVERLAY
	_lock_overlay.visible = value
	_lock_overlay.modulate = Color(1.0, 1.0, 1.0, 0.88)
	var shade: Color = Color(0.40, 0.40, 0.40) if value else Color.WHITE
	self_modulate = shade
	_frame.self_modulate = shade
	_rank_frame.self_modulate = shade
	_background.self_modulate = shade
