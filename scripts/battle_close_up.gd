@tool
class_name BattleCloseUp
extends Control

@export var preview_enabled: bool = true
@export var preview_attacker: CombatVisualProfile:
	set(value):
		preview_attacker = value
		_queue_preview()
@export var preview_target: CombatVisualProfile:
	set(value):
		preview_target = value
		_queue_preview()

@onready var attacker_figure: BattleCloseUpFigure = %AttackerFigure
@onready var target_figure: BattleCloseUpFigure = %TargetFigure
@onready var effects: Control = %Effects
@onready var _attacker_slot: Control = %AttackerSlot
@onready var _target_slot: Control = %TargetSlot
@onready var _ground_line: ReferenceRect = %GroundLine

var attacker_animator: BattleFigureAnimator
var target_animator: BattleFigureAnimator

var _contact_tint := Color.WHITE
var _layout_queued := false
var _preview_queued := false
var _preview_resources: Array[Resource] = []


func _ready() -> void:
	for node in [_attacker_slot, _target_slot, _ground_line]:
		node.item_rect_changed.connect(_queue_layout)
	if Engine.is_editor_hint():
		_queue_preview()
	else:
		dismiss()


func present(attacker_profile: CombatVisualProfile, target_profile: CombatVisualProfile,
		attacker_fallback: Texture2D = null, target_fallback: Texture2D = null,
		attacker_fallback_flip_h: bool = false, target_fallback_flip_h: bool = false) -> void:
	attacker_figure.configure(attacker_profile, true, attacker_fallback, attacker_fallback_flip_h)
	target_figure.configure(target_profile, false, target_fallback, target_fallback_flip_h)
	_layout_pair()
	show()


func begin_attack(source: BattleFigureAnimator, target: BattleFigureAnimator, event: Dictionary, reverse_fallbacks: bool) -> void:
	dismiss()
	present(source.profile, target.profile, source.figure.texture, target.figure.texture,
		source.figure.flip_h != reverse_fallbacks, target.figure.flip_h != reverse_fallbacks)
	if source.profile != null:
		attacker_figure.reserve_pose(source.profile, source._attack_pose(event))
	if target.profile != null:
		if not BattleImpactProfile.is_miss(event) and BattleFigureAnimator.receives_hurt(event):
			target_figure.reserve_pose(target.profile, target._resolve_pose(BattleFigureAnimator.HURT))
		if BattleImpactProfile.is_block(event):
			target_figure.reserve_pose(target.profile, target.profile.resolve_status_pose({"block": true}))
		if BattleImpactProfile.is_lethal(event) and target.has_death_pose():
			target_figure.reserve_pose(target.profile, target._resolve_pose(BattleFigureAnimator.DEAD))
	_layout_pair()
	attacker_animator = _create_animator(attacker_figure, source)
	target_animator = _create_animator(target_figure, target)


func _create_animator(figure: BattleCloseUpFigure, source: BattleFigureAnimator) -> BattleFigureAnimator:
	var animator := BattleFigureAnimator.new(figure, BattleFigureLayout.combat_profile(figure),
		figure.get_node_or_null("CombatIdleViewport") as SubViewport)
	animator.set_status_poses(source.active_status_poses)
	return animator


func strike(event: Dictionary) -> void:
	if BattleImpactProfile.is_block(event):
		target_animator.update_status_pose("block", true)
	attacker_animator.stationary_strike(target_animator, event)
	target_animator.react_to_status_hit(event)
	_contact_tint = Color.WHITE
	if not BattleImpactProfile.is_miss(event):
		if BattleImpactProfile.hp_damage(event) > 0:
			_contact_tint = Color("#ff6464")
		elif BattleImpactProfile.is_block(event) or BattleImpactProfile.armor_damage(event) > 0:
			_contact_tint = Color("#81c9ff")
		elif BattleFigureAnimator.receives_hurt(event):
			_contact_tint = Color("#d0d5de")
	target_figure.modulate = _contact_tint


func advance_attack(progress: float, event: Dictionary) -> void:
	attacker_animator.advance_stationary_strike(progress, event)
	target_animator.advance_stationary_hurt(progress)
	target_figure.modulate = _contact_tint.lerp(Color.WHITE, progress)


func finish_reaction(event: Dictionary, defeated: bool) -> void:
	target_figure.modulate = Color.WHITE
	if event.has("active_block_after"):
		target_animator.update_status_pose("block", int(event["active_block_after"]) > 0)
	if defeated:
		target_animator.mark_defeated()
	elif target_animator.state == BattleFigureAnimator.HURT:
		target_animator.set_pose(BattleFigureAnimator.IDLE)


func effect_point(animator: BattleFigureAnimator, point: Vector2) -> Vector2:
	return effects.get_global_transform().affine_inverse() * (animator.figure.get_parent().get_global_transform() * animator.visible_point(point))


func dismiss() -> void:
	hide()
	_contact_tint = Color.WHITE
	for animator in [attacker_animator, target_animator]:
		if animator != null:
			animator.dispose()
	attacker_animator = null
	target_animator = null
	for child in effects.get_children():
		effects.remove_child(child)
		child.queue_free()
	attacker_figure.clear_figure()
	target_figure.clear_figure()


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
	for profile: CombatVisualProfile in [preview_attacker, preview_target]:
		if profile == null:
			continue
		profile.invalidate_geometry()
		_watch_preview(profile)
		_watch_preview(profile.idle_rig)
		_watch_preview(profile.idle)
		if profile.idle != null:
			_watch_preview(profile.idle.rig_scene)
	present(preview_attacker, preview_target)


func _watch_preview(resource: Resource) -> void:
	if resource != null and not _preview_resources.has(resource):
		_preview_resources.append(resource)
		resource.changed.connect(_queue_preview)


func _queue_layout() -> void:
	if _layout_queued:
		return
	_layout_queued = true
	_layout_pair.call_deferred()


func _layout_pair() -> void:
	_layout_queued = false
	if not is_node_ready() or not is_inside_tree():
		return
	var attacker_bounds := Rect2(Vector2.ZERO, _attacker_slot.size)
	var target_bounds := Rect2(Vector2.ZERO, _target_slot.size)
	if not attacker_bounds.has_area() or not target_bounds.has_area():
		return
	var ground_y := _ground_line.get_rect().get_center().y
	var attacker_ground := Vector2(attacker_bounds.get_center().x, ground_y - _attacker_slot.position.y)
	var target_ground := Vector2(target_bounds.get_center().x, ground_y - _target_slot.position.y)
	var unit := minf(attacker_bounds.size.y, target_bounds.size.y)
	unit = attacker_figure.fit_unit(attacker_bounds, attacker_ground, unit)
	unit = target_figure.fit_unit(target_bounds, target_ground, unit)
	attacker_figure.place(attacker_ground, unit)
	target_figure.place(target_ground, unit)
	for animator in [attacker_animator, target_animator]:
		if animator != null:
			animator.refresh_stationary_layout()
