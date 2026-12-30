@tool
class_name BattleAreaCloseUp
extends Control

@export_range(0.1, 2.0, 0.05, "or_greater") var figure_scale: float = 1.0:
	set(value):
		figure_scale = maxf(value, 0.1)
		if is_node_ready():
			_layout_figure()

@export var preview_enabled: bool = true
@export var preview_attacker: CombatVisualProfile:
	set(value):
		preview_attacker = value
		_queue_preview()
@export var preview_ability_id: String = "":
	set(value):
		preview_ability_id = value
		_queue_preview()

@onready var attacker_figure: BattleCloseUpFigure = %AttackerFigure
@onready var _attacker_slot: Control = %AttackerSlot
@onready var _ground_line: ReferenceRect = %GroundLine

var attacker_animator: BattleFigureAnimator
var _faces_right: bool = true
var _preview_queued := false
var _preview_resources: Array[Resource] = []


func _ready() -> void:
	_attacker_slot.item_rect_changed.connect(_layout_figure)
	_ground_line.item_rect_changed.connect(_layout_figure)
	if Engine.is_editor_hint():
		_queue_preview()
	else:
		dismiss()


func begin_action(source: BattleFigureAnimator, event: Dictionary, faces_right: bool) -> void:
	dismiss()
	if source == null:
		return
	_faces_right = faces_right
	attacker_figure.configure(source.profile, faces_right, source.figure.texture, source.figure.flip_h)
	if source.profile != null:
		attacker_figure.reserve_pose(source.profile, source.action_pose(event))
	_layout_figure()
	attacker_animator = BattleFigureAnimator.new(attacker_figure, BattleFigureLayout.combat_profile(attacker_figure),
		attacker_figure.get_node_or_null("CombatIdleViewport") as SubViewport)
	attacker_animator.set_status_poses(source.active_status_poses)
	attacker_animator.stationary_strike(event)
	attacker_animator.freeze_pose()
	show()


func advance_attack(progress: float, catalog: BattleEffectCatalog) -> void:
	if attacker_animator != null:
		attacker_figure.set_motion_offset(catalog.attack_offset(progress, attacker_animator.visual_height(), _faces_right))


func dismiss() -> void:
	hide()
	if attacker_animator != null:
		attacker_animator.dispose()
		attacker_animator = null
	attacker_figure.clear_figure()


func _layout_figure() -> void:
	if not is_node_ready():
		return
	var field := Rect2(Vector2.ZERO, _attacker_slot.size)
	if not field.has_area():
		return
	var ground := Vector2(field.get_center().x, _ground_line.get_rect().get_center().y - _attacker_slot.position.y)
	var unit := attacker_figure.fit_unit(field, ground, field.size.y)
	attacker_figure.place(ground, unit * figure_scale)
	if attacker_animator != null:
		attacker_animator.refresh_stationary_layout()


func _queue_preview() -> void:
	if not Engine.is_editor_hint() or not preview_enabled or not is_node_ready() or _preview_queued:
		return
	_preview_queued = true
	_refresh_preview.call_deferred()


func _refresh_preview() -> void:
	_preview_queued = false
	if not is_inside_tree():
		return
	for resource in _preview_resources:
		if resource.changed.is_connected(_queue_preview):
			resource.changed.disconnect(_queue_preview)
	_preview_resources.clear()
	var pose: CombatVisualPose
	if preview_attacker != null:
		preview_attacker.invalidate_geometry()
		pose = preview_attacker.resolve_action_pose({"type": "attack", "ability_id": preview_ability_id}, false)
		_watch_preview(preview_attacker)
		_watch_preview(preview_attacker.idle_rig)
		_watch_preview(preview_attacker.idle)
		if pose != null:
			_watch_preview(pose)
			_watch_preview(pose.rig_scene)
	attacker_figure.configure_preview_pose(preview_attacker, true, pose)
	_layout_figure()
	show()


func _watch_preview(resource: Resource) -> void:
	if resource != null and not _preview_resources.has(resource):
		_preview_resources.append(resource)
		resource.changed.connect(_queue_preview)
