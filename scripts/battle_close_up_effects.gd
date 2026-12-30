class_name BattleCloseUpEffects
extends Control

@export var catalog: BattleEffectCatalog = preload("res://combat_visuals/effects.tres")

var _impacts: Array[Dictionary] = []
var _supports: Array[BattleSupportEffect] = []


func add_impact(actor: BattleFigureAnimator, target: BattleFigureAnimator, event: Dictionary, profile: BattleImpactProfile, play_sound: bool, field_reaction: bool = false) -> bool:
	var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
	var allow_slash := ability == null or int(event.get("damage_delivery", ability.damage_delivery)) == AbilityDefinition.DamageDelivery.MELEE or ability.impact_profile != null
	var pose := actor.action_pose(event) if field_reaction else actor.current_pose
	var source := point(actor, pose.contact_anchor if pose != null and pose.has_contact_anchor() else Vector2(0.5, 0.5))
	var destination := point(target, actor.target_contact_point(target.current_pose, pose))
	var contact_point := source if not field_reaction and BattleImpactProfile.is_miss(event) else destination
	var reference_height := target.visual_height()
	var effect := BattleImpactEffect.new()
	add_child(effect)
	effect.configure(profile, event, contact_point, signf(point(target, Vector2(0.5, 0.5)).x - point(actor, Vector2(0.5, 0.5)).x), reference_height,
		not field_reaction and allow_slash and (pose == null or not pose.embedded_slash), pose == null or not pose.suppress_impact_visual, play_sound)
	_impacts.append({"effect": effect, "target": target})
	return play_sound and profile.sound_for(event) != null


func add_support(target: BattleFigureAnimator, event: Dictionary) -> void:
	var color := catalog.support_color(event)
	if color.a <= 0.0:
		return
	var effect := BattleSupportEffect.new()
	add_child(effect)
	effect.position = point(target, Vector2(0.5, 0.5))
	effect.configure(catalog, color, target.visual_height())
	_supports.append(effect)


func advance_contact(seconds: float) -> void:
	for entry in _impacts:
		(entry.effect as BattleImpactEffect).advance(seconds)
	for effect in _supports:
		effect.advance(seconds)


func shake_for(target: BattleFigureAnimator) -> Vector2:
	var shake := Vector2.ZERO
	for entry in _impacts:
		if entry.target != target:
			continue
		var effect: BattleImpactEffect = entry.effect
		var offset := effect.shake_offset(target.visual_height())
		if offset.length_squared() > shake.length_squared():
			shake = offset
	return shake


func clear_effects() -> void:
	for entry in _impacts:
		(entry.effect as BattleImpactEffect).stop_sound()
	_impacts.clear()
	_supports.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


func point(actor: BattleFigureAnimator, anchor: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * (actor.figure.get_parent().get_global_transform() * actor.visible_point(anchor))
