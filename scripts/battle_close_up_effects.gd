class_name BattleCloseUpEffects
extends Control

@export var catalog: BattleEffectCatalog = preload("res://combat_visuals/effects.tres")

var _deliveries: Array[Dictionary] = []
var _souls: Array[BattleSoulAbsorption] = []
var _impacts: Array[Dictionary] = []
var _supports: Array[BattleSupportEffect] = []
var _shake := Vector2.ZERO


func travel_seconds(visual: CombatVisualProfile, events: Array[Dictionary]) -> float:
	var duration := 0.0
	for event in events:
		var delivery := catalog.delivery_for(visual, event)
		if delivery != null:
			duration = maxf(duration, delivery.travel_seconds)
		var scene := catalog.soul_for(visual, event)
		if scene != null:
			var instance := scene.instantiate()
			if instance is BattleSoulAbsorption:
				duration = maxf(duration, instance.travel_seconds)
			instance.free()
	return duration


func begin_delivery(actor: BattleFigureAnimator, targets: Dictionary, events: Array[Dictionary]) -> void:
	for event in events:
		var target: BattleFigureAnimator = targets.get(str(event.get("target_id", "")))
		if target == null or target == actor:
			continue
		var definition := catalog.delivery_for(actor.profile, event)
		if definition != null:
			var effect := BattleDeliveryEffect.new()
			add_child(effect)
			effect.configure(definition)
			var profile := catalog.impact_for(actor.profile, event)
			_deliveries.append({"effect": effect, "actor": actor, "target": target, "event": event,
				"fade_seconds": profile.effect_seconds if profile != null else 0.0})
		var scene := catalog.soul_for(actor.profile, event)
		if scene != null:
			var instance := scene.instantiate()
			if instance is BattleSoulAbsorption:
				var soul := instance as BattleSoulAbsorption
				add_child(soul)
				var mouth := actor.current_pose.mouth_anchor if actor.current_pose != null else Vector2(0.5, 0.25)
				soul.begin(target.visible_texture_node(), get_global_transform() * point(actor, mouth))
				_souls.append(soul)
			else:
				instance.free()
	advance_delivery(0.0)


func advance_delivery(seconds: float) -> void:
	for entry in _deliveries:
		var effect: BattleDeliveryEffect = entry.effect
		var actor: BattleFigureAnimator = entry.actor
		var target: BattleFigureAnimator = entry.target
		var event: Dictionary = entry.event
		var origin := point(actor, actor.current_pose.effect_anchor if actor.current_pose != null else Vector2(0.5, 0.5))
		var pose := target._resolve_pose(BattleFigureAnimator.HURT) if target.profile != null and BattleFigureAnimator.receives_hurt(event) else target.current_pose
		var anchor := actor.target_contact_point(pose, actor.current_pose)
		var destination: Vector2 = get_global_transform().affine_inverse() * (target.figure.get_parent().get_global_transform() * target.pose_point_at_home(pose, anchor))
		if BattleImpactProfile.is_miss(event):
			destination.y -= target.figure.size.y * effect.config.miss_offset_fraction
		effect.advance(seconds / effect.config.travel_seconds, origin, destination, height(actor))
		if seconds >= effect.config.travel_seconds and effect.config.motion == BattleBeamVisual.Motion.PROJECTILE:
			effect.hide()
	for soul in _souls:
		soul.advance(seconds / soul.travel_seconds)


func contact() -> void:
	for entry in _deliveries:
		(entry.effect as BattleDeliveryEffect).contact()
	for soul in _souls:
		soul.hide()


func add_impact(actor: BattleFigureAnimator, target: BattleFigureAnimator, event: Dictionary, profile: BattleImpactProfile, play_sound: bool) -> bool:
	var delivery := catalog.delivery_for(actor.profile, event)
	var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
	var allow_slash := delivery == null and (ability == null or ability.damage_delivery == AbilityDefinition.DamageDelivery.MELEE or ability.impact_profile != null)
	var pose := actor.current_pose
	var source := point(actor, pose.contact_anchor if pose != null and pose.has_contact_anchor() else Vector2(0.5, 0.5))
	var destination := point(target, actor.target_contact_point(target.current_pose, pose))
	var contact_point := source if BattleImpactProfile.is_miss(event) else destination
	var reference_height := height(target)
	var effect := BattleImpactEffect.new()
	add_child(effect)
	effect.configure(profile, event, contact_point, signf(point(target, Vector2(0.5, 0.5)).x - point(actor, Vector2(0.5, 0.5)).x), reference_height,
		allow_slash and (pose == null or not pose.embedded_slash), pose == null or not pose.suppress_impact_visual, play_sound)
	_impacts.append({"effect": effect, "height": reference_height})
	return play_sound and profile.sound_for(event) != null


func add_support(target: BattleFigureAnimator, event: Dictionary) -> void:
	var color := catalog.support_color(event)
	if color.a <= 0.0:
		return
	var effect := BattleSupportEffect.new()
	add_child(effect)
	effect.position = point(target, Vector2(0.5, 0.5))
	effect.configure(catalog, color, height(target))
	_supports.append(effect)


func advance_contact(seconds: float) -> Vector2:
	var shake := Vector2.ZERO
	for entry in _impacts:
		var effect: BattleImpactEffect = entry.effect
		effect.advance(seconds)
		var offset := effect.shake_offset(float(entry.height))
		if offset.length_squared() > shake.length_squared():
			shake = offset
	for effect in _supports:
		effect.advance(seconds)
	for entry in _deliveries:
		var effect: BattleDeliveryEffect = entry.effect
		if effect.visible:
			var fade_seconds := float(entry.fade_seconds)
			effect.modulate.a = 1.0 - clampf(seconds / fade_seconds, 0.0, 1.0) if fade_seconds > 0.0 else 0.0
	return shake


func apply_shake(stage: Control, offset: Vector2) -> void:
	var delta := offset - _shake
	if delta.is_zero_approx():
		return
	stage.position += delta
	position += delta
	_shake = offset


func clear_effects(stage: Control) -> void:
	apply_shake(stage, Vector2.ZERO)
	for entry in _impacts:
		(entry.effect as BattleImpactEffect).stop_sound()
	_impacts.clear()
	_supports.clear()
	_deliveries.clear()
	_souls.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


func point(actor: BattleFigureAnimator, anchor: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * (actor.figure.get_parent().get_global_transform() * actor.visible_point(anchor))


func height(actor: BattleFigureAnimator) -> float:
	return actor.reference_height if actor.reference_height > 0.0 else actor.figure.size.y
