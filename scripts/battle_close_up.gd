@tool
class_name BattleCloseUp
extends Control

@export_range(0.1, 2.0, 0.05, "or_greater") var figure_scale: float = 1.0:
	set(value):
		figure_scale = maxf(value, 0.1)
		if is_node_ready():
			_queue_layout()

@export var preview_enabled: bool = true
@export var preview_attacker: CombatVisualProfile:
	set(value):
		preview_attacker = value
		_queue_preview()
@export var preview_target: CombatVisualProfile:
	set(value):
		preview_target = value
		_queue_preview()

@export var preview_ability_id: String = "":
	set(value):
		preview_ability_id = value
		_queue_preview()
@export_enum("Hit", "Dodge") var preview_reaction: int = 0:
	set(value):
		preview_reaction = value
		_queue_preview()

@onready var _hero_figure: BattleCloseUpFigure = %AttackerFigure
@onready var _enemy_figure: BattleCloseUpFigure = %TargetFigure
@onready var effects: BattleCloseUpEffects = %Effects
@onready var _hero_slot: Control = %AttackerSlot
@onready var _enemy_slot: Control = %TargetSlot
@onready var _ground_line: ReferenceRect = %GroundLine

var attacker_figure: BattleCloseUpFigure
var attacker_animator: BattleFigureAnimator
var target_animator: BattleFigureAnimator

const FIGURE_SCENE := preload("res://scenes/ui/battle/components/battle_close_up_figure.tscn")

var _actors: Dictionary = {}
var _figures: Array[BattleCloseUpFigure] = []
var _animators: Array[BattleFigureAnimator] = []
var _contact_tints: Dictionary = {}
var _dodge_profiles: Dictionary = {}
var _attack_poses_locked := false
var _layout_queued := false
var _preview_queued := false
var _preview_resources: Array[Resource] = []


func _ready() -> void:
	for node in [_hero_slot, _enemy_slot, _ground_line]:
		node.item_rect_changed.connect(_queue_layout)
	if Engine.is_editor_hint():
		_queue_preview()
	else:
		dismiss()


func _present_preview() -> void:
	var attack_pose := preview_attacker.resolve_action_pose({"type": "attack", "ability_id": preview_ability_id}, false) if preview_attacker != null else null
	var reaction_state: StringName = &"dodge" if preview_reaction == 1 else &"hurt"
	var reaction_pose := preview_target.resolve_pose(reaction_state, "", false) if preview_target != null else null
	for pose in [attack_pose, reaction_pose]:
		if pose != null:
			_watch_preview(pose)
			_watch_preview(pose.rig_scene)
	_hero_figure.configure_preview_pose(preview_attacker, true, attack_pose)
	_enemy_figure.configure_preview_pose(preview_target, false, reaction_pose)
	_layout_pair()
	show()


func begin_action(actor_id: String, sources: Dictionary, events: Array[Dictionary], hero_ids: Array[String]) -> void:
	dismiss()
	var source: BattleFigureAnimator = sources.get(actor_id)
	if source == null:
		return
	var action := _action_event(events)
	_attack_poses_locked = events.any(func(event: Dictionary) -> bool:
		return event.get("type") in ["attack", "counter", "grip", "status_attempt", "miss"])
	var by_source: Dictionary = {}
	attacker_figure = _figure_for_team(actor_id in hero_ids)
	_configure_actor(actor_id, source, attacker_figure, actor_id in hero_ids, source.figure.flip_h)
	by_source[source] = attacker_figure
	for event in events:
		var target_id := str(event.get("target_id", actor_id))
		var target: BattleFigureAnimator = sources.get(target_id)
		if target == null:
			continue
		if not by_source.has(target):
			var figure := _figure_for_team(target_id in hero_ids)
			_configure_actor(target_id, target, figure, target_id in hero_ids, target.figure.flip_h)
			by_source[target] = figure
		else:
			_actors[target_id] = by_source[target]
		var figure: BattleCloseUpFigure = by_source[target]
		if target.profile != null:
			var reaction := BattleFigureAnimator.reaction_state(event)
			if not reaction.is_empty() and target != source:
				figure.reserve_pose(target.profile, target._resolve_pose(reaction))
			if BattleImpactProfile.is_block(event) or event.get("type") == "block":
				figure.reserve_pose(target.profile, target.profile.resolve_status_pose({"block": true}))
			if event.get("type") == "status_applied":
				figure.reserve_pose(target.profile, target.profile.resolve_status_pose({str(event.get("status_id", "")): true}))
	if source.profile != null and _has_action_pose(action):
		attacker_figure.reserve_pose(source.profile, source.action_pose(action))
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
	strike(action)
	for event in events:
		var target := animator_for(str(event.get("target_id", "")))
		if target != null and target != attacker_animator:
			var reaction := BattleFigureAnimator.reaction_state(event)
			if not reaction.is_empty():
				target.set_pose(reaction)
				if reaction == BattleFigureAnimator.DODGE:
					_dodge_profiles[target] = effects.catalog.impact_for(source.profile, event)
				else:
					_dodge_profiles.erase(target)
		if event.get("type") in ["attack", "counter"]:
			react(event)
	if _attack_poses_locked:
		for animator in _animators:
			animator.freeze_pose()
	show()


func _action_event(events: Array[Dictionary]) -> Dictionary:
	for event in events:
		if event.get("type") in ["attack", "counter"]:
			return event
	return events[0]


func attack_poses_locked() -> bool:
	return _attack_poses_locked


func _figure_for_team(is_hero: bool) -> BattleCloseUpFigure:
	var figure := _hero_figure if is_hero else _enemy_figure
	if not _figures.has(figure):
		return figure
	var slot := _hero_slot if is_hero else _enemy_slot
	var extra := FIGURE_SCENE.instantiate() as BattleCloseUpFigure
	slot.add_child(extra)
	return extra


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
		animator.hold_grip(source.held_ability_id)
	return animator


func animator_for(actor_id: String) -> BattleFigureAnimator:
	return _actors.get(actor_id) as BattleFigureAnimator


func _has_action_pose(event: Dictionary) -> bool:
	return not str(event.get("ability_id", "")).is_empty() or event.get("type") in ["attack", "counter", "grip"]


func strike(event: Dictionary) -> void:
	if attacker_animator != null and _has_action_pose(event):
		attacker_animator.stationary_strike(event)


func react(event: Dictionary) -> void:
	var target := animator_for(str(event.get("target_id", "")))
	if target == null:
		return
	if BattleImpactProfile.is_block(event) and not _attack_poses_locked:
		target.update_status_pose("block", true)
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
		if _attack_poses_locked:
			attacker_figure.set_motion_offset(effects.catalog.attack_offset(progress, attacker_animator.visual_height(), attacker_figure.get_parent() == _hero_slot))
		else:
			attacker_animator.advance_stationary_strike(progress, event)
	for animator: BattleFigureAnimator in _dodge_profiles:
		var profile: BattleImpactProfile = _dodge_profiles[animator]
		(animator.figure as BattleCloseUpFigure).set_motion_offset(profile.dodge_offset(progress, animator.visual_height(), animator.figure.get_parent() == _enemy_slot))
	for animator in _contact_tints:
		if not _attack_poses_locked:
			animator.advance_stationary_hurt(progress)
		animator.figure.modulate = (_contact_tints[animator] as Color).lerp(Color.WHITE, progress)


func apply_status(event: Dictionary, active: bool) -> void:
	var target := animator_for(str(event.get("target_id", event.get("actor_id", ""))))
	if target == null:
		return
	var status_id := str(event.get("status_id", ""))
	if not _attack_poses_locked:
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
	_dodge_profiles.clear()
	_attack_poses_locked = false
	for animator in _animators:
		animator.dispose()
	_animators.clear()
	_actors.clear()
	attacker_animator = null
	target_animator = null
	effects.clear_effects()
	for figure in _figures:
		if figure != _hero_figure and figure != _enemy_figure:
			figure.clear_figure()
			figure.get_parent().remove_child(figure)
			figure.queue_free()
	_figures.clear()
	_hero_figure.clear_figure()
	_enemy_figure.clear_figure()
	attacker_figure = null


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
	_present_preview()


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
	var left := _hero_slot.get_rect()
	var right := _enemy_slot.get_rect()
	if not left.has_area() or not right.has_area():
		return
	var figures: Array[BattleCloseUpFigure] = _figures
	if figures.is_empty():
		figures = [_hero_figure, _enemy_figure]
	var ground_y := _ground_line.get_rect().get_center().y
	var unit := minf(left.size.y, right.size.y)
	var grounds: Dictionary = {}
	for slot: Control in [_hero_slot, _enemy_slot]:
		var side_figures := figures.filter(func(figure: BattleCloseUpFigure) -> bool:
			return figure.get_parent() == slot)
		if side_figures.is_empty():
			continue
		var width := slot.size.x / side_figures.size()
		for i in side_figures.size():
			var figure: BattleCloseUpFigure = side_figures[i]
			var field := Rect2(Vector2(width * i, 0), Vector2(width, slot.size.y))
			var ground := Vector2(field.get_center().x, ground_y - slot.position.y)
			grounds[figure] = ground
			unit = figure.fit_unit(field, ground, unit)
	for figure in figures:
		figure.place(grounds[figure], unit * figure_scale)
	for animator in _animators:
		animator.refresh_stationary_layout()


func advance_effects(seconds: float) -> void:
	effects.advance_contact(seconds)
	for animator: BattleFigureAnimator in _animators:
		if animator != attacker_animator and animator.state != BattleFigureAnimator.DODGE:
			(animator.figure as BattleCloseUpFigure).set_motion_offset(effects.shake_for(animator))


func add_support(event: Dictionary) -> void:
	var target := animator_for(str(event.get("target_id", event.get("actor_id", ""))))
	if target != null:
		effects.add_support(target, event)
