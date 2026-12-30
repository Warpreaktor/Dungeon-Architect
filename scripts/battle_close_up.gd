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
@onready var effects: BattleCloseUpEffects = %Effects
@onready var _stage: Control = $Stage
@onready var _attacker_slot: Control = %AttackerSlot
@onready var _target_slot: Control = %TargetSlot
@onready var _ground_line: ReferenceRect = %GroundLine

var attacker_animator: BattleFigureAnimator
var target_animator: BattleFigureAnimator

const FIGURE_SCENE := preload("res://scenes/ui/battle/components/battle_close_up_figure.tscn")

var _actors: Dictionary = {}
var _figures: Array[BattleCloseUpFigure] = []
var _animators: Array[BattleFigureAnimator] = []
var _contact_tints: Dictionary = {}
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


func begin_action(actor_id: String, sources: Dictionary, events: Array[Dictionary], reverse_fallbacks: bool) -> void:
	dismiss()
	var source: BattleFigureAnimator = sources.get(actor_id)
	if source == null:
		return
	var by_source: Dictionary = {}
	_configure_actor(actor_id, source, attacker_figure, true, source.figure.flip_h != reverse_fallbacks)
	by_source[source] = attacker_figure
	for event in events:
		var target_id := str(event.get("target_id", actor_id))
		var target: BattleFigureAnimator = sources.get(target_id)
		if target == null:
			continue
		if not by_source.has(target):
			var figure := target_figure if _figures.size() == 1 else FIGURE_SCENE.instantiate() as BattleCloseUpFigure
			if figure != target_figure:
				_target_slot.add_child(figure)
			_configure_actor(target_id, target, figure, false, target.figure.flip_h != reverse_fallbacks)
			by_source[target] = figure
		else:
			_actors[target_id] = by_source[target]
		var figure: BattleCloseUpFigure = by_source[target]
		if target.profile != null:
			if event.get("type") in ["attack", "counter"] and not BattleImpactProfile.is_miss(event) and BattleFigureAnimator.receives_hurt(event):
				figure.reserve_pose(target.profile, target._resolve_pose(BattleFigureAnimator.HURT))
			if BattleImpactProfile.is_block(event) or event.get("type") == "block":
				figure.reserve_pose(target.profile, target.profile.resolve_status_pose({"block": true}))
			if BattleImpactProfile.is_lethal(event) and target.has_death_pose():
				figure.reserve_pose(target.profile, target._resolve_pose(BattleFigureAnimator.DEAD))
			if event.get("type") == "status_applied":
				figure.reserve_pose(target.profile, target.profile.resolve_status_pose({str(event.get("status_id", "")): true}))
	if source.profile != null and _has_action_pose(events[0]):
		attacker_figure.reserve_pose(source.profile, source.action_pose(events[0]))
	_layout_pair()
	var animators_by_figure: Dictionary = {}
	for id in _actors:
		var figure: BattleCloseUpFigure = _actors[id]
		if not animators_by_figure.has(figure):
			var original: BattleFigureAnimator = sources[id]
			var animator := _create_animator(figure, original)
			_animators.append(animator)
			animators_by_figure[figure] = animator
		_actors[id] = animators_by_figure[figure]
	attacker_animator = _actors[actor_id]
	target_animator = _animators[1] if _animators.size() > 1 else attacker_animator
	show()


func _configure_actor(id: String, source: BattleFigureAnimator, figure: BattleCloseUpFigure, faces_right: bool, fallback_flip: bool) -> void:
	figure.configure(source.profile, faces_right, source.figure.texture, fallback_flip)
	_figures.append(figure)
	_actors[id] = figure
	if source.profile != null:
		figure.reserve_pose(source.profile, source.profile.resolve_status_pose(source.active_status_poses))
		if not source.held_ability_id.is_empty():
			figure.reserve_pose(source.profile, source._resolve_pose(BattleFigureAnimator.STRIKE, source.held_ability_id))


func _create_animator(figure: BattleCloseUpFigure, source: BattleFigureAnimator) -> BattleFigureAnimator:
	var animator := BattleFigureAnimator.new(figure, BattleFigureLayout.combat_profile(figure),
		figure.get_node_or_null("CombatIdleViewport") as SubViewport)
	animator.set_status_poses(source.active_status_poses)
	if source._rig_defeated:
		animator.mark_defeated()
	elif not source.held_ability_id.is_empty() and not figure == attacker_figure:
		animator.hold_grip(source.held_ability_id, animator.home)
	return animator


func animator_for(actor_id: String) -> BattleFigureAnimator:
	return _actors.get(actor_id) as BattleFigureAnimator


func _has_action_pose(event: Dictionary) -> bool:
	return not str(event.get("ability_id", "")).is_empty() or event.get("type") in ["attack", "counter", "grip"]


func strike(event: Dictionary) -> void:
	if attacker_animator != null and _has_action_pose(event):
		attacker_animator.stationary_strike(null, event)


func react(event: Dictionary) -> void:
	var target := animator_for(str(event.get("target_id", "")))
	if target == null:
		return
	if BattleImpactProfile.is_block(event):
		target.update_status_pose("block", true)
	if not BattleImpactProfile.is_miss(event) and BattleFigureAnimator.receives_hurt(event) and target != attacker_animator and target.held_ability_id.is_empty():
		target.set_pose(BattleFigureAnimator.HURT)
	target.react_to_status_hit(event)
	var tint := Color.WHITE
	if not BattleImpactProfile.is_miss(event):
		if BattleImpactProfile.hp_damage(event) > 0:
			tint = Color("#ff6464")
		elif BattleImpactProfile.is_block(event) or BattleImpactProfile.armor_damage(event) > 0:
			tint = Color("#81c9ff")
		elif BattleFigureAnimator.receives_hurt(event):
			tint = Color("#d0d5de")
	_contact_tints[target] = tint
	target.figure.modulate = tint


func advance_attack(progress: float, event: Dictionary) -> void:
	if attacker_animator != null:
		attacker_animator.advance_stationary_strike(progress, event)
	for animator in _contact_tints:
		animator.advance_stationary_hurt(progress)
		animator.figure.modulate = (_contact_tints[animator] as Color).lerp(Color.WHITE, progress)


func finish_reaction(event: Dictionary, defeated: bool) -> void:
	var target := animator_for(str(event.get("target_id", "")))
	if target == null:
		return
	target.figure.modulate = Color.WHITE
	if event.has("active_block_after"):
		target.update_status_pose("block", int(event["active_block_after"]) > 0)
	if defeated:
		target.mark_defeated()
	elif target.state == BattleFigureAnimator.HURT:
		target.set_pose(BattleFigureAnimator.IDLE)


func apply_status(event: Dictionary, active: bool) -> void:
	var target := animator_for(str(event.get("target_id", event.get("actor_id", ""))))
	if target == null:
		return
	var status_id := str(event.get("status_id", ""))
	target.update_status_pose(status_id, active)
	if target == attacker_animator and target.profile != null and target.profile.status_poses.has(status_id):
		target.set_pose(BattleFigureAnimator.IDLE)
	if active:
		var icon: Texture2D = BattleStatusPresenter.STATUS_ICONS.get(status_id)
		var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
		if icon == null and ability != null:
			icon = ability.icon
		if icon != null:
			flash_status(target, icon)


func flash_status(target: BattleFigureAnimator, icon: Texture2D) -> void:
	var marker := preload("res://scenes/ui/battle/components/battle_status_marker.tscn").instantiate() as TextureRect
	marker.texture = icon
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects.add_child(marker)
	var side := minf(target.figure.size.x, target.figure.size.y) * BattleStatusPresenter.BLEED_MARKER_SCALE
	marker.size = Vector2.ONE * side
	marker.position = effect_point(target, Vector2(0.5, 0.35)) - marker.size * 0.5
	var fade := marker.create_tween()
	fade.tween_property(marker, "modulate:a", 0.0, BattleStatusPresenter.BLEED_FLASH_OUT_SECONDS)
	fade.tween_callback(marker.queue_free)


func effect_point(animator: BattleFigureAnimator, point: Vector2) -> Vector2:
	return effects.point(animator, point)


func dismiss() -> void:
	hide()
	_contact_tints.clear()
	for animator in _animators:
		animator.dispose()
	_animators.clear()
	_actors.clear()
	attacker_animator = null
	target_animator = null
	effects.clear_effects(_stage)
	for figure in _figures:
		if figure != attacker_figure and figure != target_figure:
			figure.clear_figure()
			figure.get_parent().remove_child(figure)
			figure.queue_free()
	_figures.clear()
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
	var left := _attacker_slot.get_rect()
	var right := _target_slot.get_rect()
	if not left.has_area() or not right.has_area():
		return
	var figures: Array[BattleCloseUpFigure] = _figures
	if figures.is_empty():
		figures = [attacker_figure, target_figure]
	var bounds: Array[Rect2] = []
	if figures.size() == 2:
		bounds.assign([left, right])
	else:
		var stage_bounds := left.merge(right)
		var width := stage_bounds.size.x / figures.size()
		for i in figures.size():
			bounds.append(Rect2(stage_bounds.position + Vector2(width * i, 0), Vector2(width, stage_bounds.size.y)))
	var ground_y := _ground_line.get_rect().get_center().y
	var unit := minf(left.size.y, right.size.y)
	var grounds: Array[Vector2] = []
	for i in figures.size():
		var parent := figures[i].get_parent() as Control
		var field := Rect2(bounds[i].position - parent.position, bounds[i].size)
		var ground := Vector2(field.get_center().x, ground_y - parent.position.y)
		grounds.append(ground)
		unit = figures[i].fit_unit(field, ground, unit)
	for i in figures.size():
		figures[i].place(grounds[i], unit)
	for animator in _animators:
		animator.refresh_stationary_layout()


func begin_delivery(events: Array[Dictionary]) -> void:
	if attacker_animator != null:
		strike(events[0])
		effects.begin_delivery(attacker_animator, _actors, events)


func advance_effects(seconds: float) -> void:
	effects.apply_shake(_stage, effects.advance_contact(seconds))


func add_support(event: Dictionary) -> void:
	var target := animator_for(str(event.get("target_id", event.get("actor_id", ""))))
	if target != null:
		effects.add_support(target, event)
