class_name BattleFigureAnimator
extends RefCounted

const IDLE: StringName = &"idle"
const STRIKE: StringName = &"strike"
const HURT: StringName = &"hurt"
const DODGE: StringName = &"dodge"
const DEAD: StringName = &"dead"
const DEFEATED_MODULATE: Color = Color("#87909c")

var figure: TextureRect
var profile: CombatVisualProfile
var state: StringName = IDLE
var current_pose: CombatVisualPose
var ground: Vector2
var reference_height: float
var _pose_sprite: TextureRect
var _scene_viewports: Dictionary = {}
var _pose_geometries: Dictionary = {}
var _idle_self_modulate: Color
var _idle_modulate: Color
var _rig_viewport: SubViewport
var _rig_player: Node
var _rig_active: bool = false
var _rig_defeated: bool = false
var _status_viewport: SubViewport
var _status_player: AnimationPlayer
var _status_rig_scene: PackedScene
var _status_bounds: Rect2
var _shader_pose: CombatVisualPose
var _pose_effect_material: ShaderMaterial
var _pose_effect_tween: Tween
var held_ability_id: String = ""
var active_status_poses: Dictionary = {}


func _init(node: TextureRect, visual_profile: CombatVisualProfile = null, rig_viewport: SubViewport = null) -> void:
	figure = node
	profile = visual_profile
	_idle_self_modulate = figure.self_modulate
	_idle_modulate = figure.modulate
	if profile == null or profile.resolve_pose(IDLE) == null:
		profile = null
		return
	_rig_viewport = rig_viewport
	_rig_player = BattleFigureLayout.rig_playback_for_viewport(_rig_viewport)
	current_pose = profile.resolve_pose(IDLE)
	ground = BattleFigureLayout.ground_point(figure)
	reference_height = BattleFigureLayout.reference_height(figure, profile)
	figure.pivot_offset = ground
	_pose_sprite = TextureRect.new()
	_pose_sprite.name = "CombatPose"
	_pose_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pose_sprite.stretch_mode = TextureRect.STRETCH_SCALE
	_pose_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pose_sprite.flip_h = figure.flip_h
	_pose_sprite.material = figure.material
	_pose_sprite.hide()
	figure.add_child(_pose_sprite)
	figure.move_child(_pose_sprite, 0)


func _can_sample_rig(pose: CombatVisualPose) -> bool:
	return pose != null and not pose.rig_animation.is_empty() and (pose.rig_scene == null or pose.rig_scene == profile.idle_rig) and is_instance_valid(_rig_player) and _rig_player.has_animation(pose.rig_animation)


func _resolve_pose(next_state: StringName, ability_id: String = "") -> CombatVisualPose:
	var pose: CombatVisualPose = profile.resolve_pose(next_state, ability_id)
	if pose != null and not pose.rig_animation.is_empty() and not _can_sample_rig(pose) and (pose.rig_scene == null or pose.rig_canvas_size == Vector2.ZERO):
		return profile.resolve_pose(next_state, ability_id, false)
	return pose


func action_pose(event: Dictionary) -> CombatVisualPose:
	if profile == null:
		return null
	var pose := profile.resolve_action_pose(event)
	if pose != null and pose != profile.resolve_pose(IDLE) and not pose.rig_animation.is_empty() and not _can_sample_rig(pose) and (pose.rig_scene == null or pose.rig_canvas_size == Vector2.ZERO):
		return profile.resolve_action_pose(event, false)
	return pose


func _texture_for_pose(pose: CombatVisualPose) -> Texture2D:
	if pose == null:
		return null
	if not pose.has_scene_layout():
		return pose.texture
	var viewport := _scene_viewports.get(pose.rig_scene) as SubViewport
	if not is_instance_valid(viewport):
		viewport = CombatPoseScene.viewport_for(_pose_sprite, pose.rig_scene, pose.scene_geometry()["bounds"])
		if viewport == null:
			return null
		_scene_viewports[pose.rig_scene] = viewport
	return viewport.get_texture()


func _pose_geometry(pose: CombatVisualPose) -> Dictionary:
	if not _pose_geometries.has(pose):
		_pose_geometries[pose] = BattleRigCanvas.pose_geometry(profile, pose)
	return _pose_geometries[pose]


func _pose_rect(pose: CombatVisualPose) -> Rect2:
	if _can_sample_rig(pose) or pose == profile.resolve_pose(IDLE):
		return BattleFigureLayout.visual_rect(figure)
	var geometry := _pose_geometry(pose)
	return BattleRigCanvas.frame_on_slot(geometry, ground, reference_height / BattleRigCanvas.reference_height_for_slot(profile, 1.0), figure.flip_h)


func _pose_size(pose: CombatVisualPose) -> Vector2:
	return _pose_rect(pose).size


func _pose_local_point(pose: CombatVisualPose, point: Vector2) -> Vector2:
	var rect := _pose_rect(pose)
	var render_point := point
	if (_can_sample_rig(pose) or pose == profile.resolve_pose(IDLE)) and profile.uses_idle_rig():
		render_point = BattleRigCanvas.canvas_point(point, profile.idle_rig_canvas_size, profile.idle_render_frame())
	elif pose.rig_scene != null and pose.rig_canvas_size != Vector2.ZERO:
		var frame: Rect2 = _pose_geometry(pose).get("frame", Rect2())
		if frame.has_area():
			render_point = BattleRigCanvas.canvas_point(point, pose.rig_canvas_size, frame)
	return rect.position + CombatVisualPose.point_offset(render_point, rect.size, figure.flip_h)


func _sample_rig(progress: float, animation: StringName) -> void:
	if not is_instance_valid(_rig_player) or not _rig_player.has_animation(animation):
		return
	if not _rig_active or _rig_player.assigned_animation != animation:
		_rig_player.play(animation)
		_rig_player.pause()
		_rig_active = true
	_rig_player.seek(clampf(progress, 0.0, 1.0) * _rig_player.get_animation(animation).length, true)


func _play_live_rig(animation: StringName) -> void:
	if not is_instance_valid(_rig_player) or not _rig_player.has_animation(animation):
		return
	_rig_player.play(animation)
	_rig_player.advance(0.0)
	_rig_active = true


func _restore_rig_idle() -> void:
	if is_instance_valid(_rig_player) and _rig_player.has_animation(IDLE):
		if _rig_active or not _rig_player.is_playing() or _rig_player.assigned_animation != IDLE:
			_rig_player.play(IDLE)
			_rig_player.advance(0.0)
		if _rig_defeated:
			_rig_player.pause()
	_rig_active = false


func set_status_poses(statuses: Dictionary) -> void:
	active_status_poses.clear()
	if profile != null:
		for status_id in profile.status_poses:
			if statuses.has(status_id):
				active_status_poses[status_id] = true
	if state == IDLE and held_ability_id.is_empty() and not _rig_defeated:
		set_pose(IDLE)


func update_status_pose(status_id: String, active: bool) -> void:
	if profile == null or not profile.status_poses.has(status_id):
		return
	if active:
		active_status_poses[status_id] = true
	else:
		active_status_poses.erase(status_id)
	if state == IDLE and held_ability_id.is_empty() and not _rig_defeated:
		set_pose(IDLE)


func _apply_pose_shader(pose: CombatVisualPose) -> void:
	if _shader_pose == pose:
		return
	if _pose_effect_tween != null and _pose_effect_tween.is_valid():
		_pose_effect_tween.kill()
	_pose_effect_tween = null
	_shader_pose = pose
	_pose_effect_material = null
	_pose_sprite.material = figure.material
	if pose == null or pose.pose_shader == null:
		return
	_pose_effect_material = ShaderMaterial.new()
	_pose_effect_material.shader = pose.pose_shader
	for key in pose.pose_shader_parameters:
		_pose_effect_material.set_shader_parameter(key, pose.pose_shader_parameters[key])
	_pose_sprite.material = _pose_effect_material


func react_to_status_hit(event: Dictionary) -> void:
	if profile == null or _rig_defeated or BattleImpactProfile.is_miss(event) or not event.has("damage_delivery"):
		return
	var pose := profile.resolve_status_pose(active_status_poses)
	if pose == null or not pose.preserve_on_hurt or pose.pose_shader == null:
		return
	if state != IDLE and state != HURT:
		return
	if not _show_status_pose() or _pose_effect_material == null:
		return
	if _pose_effect_tween != null and _pose_effect_tween.is_valid():
		_pose_effect_tween.kill()
	var magical := int(event.get("damage_delivery", -1)) == AbilityDefinition.DamageDelivery.MAGIC
	_pose_effect_material.set_shader_parameter("hit_pulse", 1.0)
	_pose_effect_material.set_shader_parameter("magic_flash", 1.0 if magical else 0.0)
	_pose_effect_tween = figure.create_tween()
	_pose_effect_tween.tween_method(_fade_pose_hit, 1.0, 0.0, 0.42)


func _fade_pose_hit(value: float) -> void:
	if _pose_effect_material != null:
		_pose_effect_material.set_shader_parameter("hit_pulse", value)


func _show_status_pose() -> bool:
	if _rig_defeated:
		return false
	var pose := profile.resolve_status_pose(active_status_poses)
	if pose == null:
		return false
	if pose.rig_scene != null and not pose.has_scene_layout() and _show_status_rig(pose):
		current_pose = pose
		_apply_pose_shader(pose)
		return true
	if _can_sample_rig(pose) and _show_live_canvas(pose.rig_animation):
		current_pose = pose
		_apply_pose_shader(pose)
		return true
	var texture := _texture_for_pose(pose)
	if texture == null:
		return false
	_restore_rig_idle()
	if is_instance_valid(_rig_player):
		_rig_player.pause()
	current_pose = pose
	_apply_pose_shader(pose)
	_pose_sprite.texture = texture
	var rect := _pose_rect(pose)
	_pose_sprite.size = rect.size
	_pose_sprite.position = rect.position
	_pose_sprite.self_modulate = _idle_self_modulate
	figure.self_modulate.a = 0.0
	_pose_sprite.show()
	return true


func _show_status_rig(pose: CombatVisualPose) -> bool:
	if pose.rig_canvas_size.x <= 0.0 or pose.rig_canvas_size.y <= 0.0:
		return false
	var geometry := _pose_geometry(pose)
	if geometry.is_empty():
		return false
	if _status_rig_scene != pose.rig_scene or _status_bounds != geometry["frame"] or not is_instance_valid(_status_viewport):
		_clear_status_rig()
		var instance := pose.rig_scene.instantiate()
		if not instance is Node2D:
			instance.free()
			return false
		var viewport := SubViewport.new()
		viewport.name = "CombatStatusViewport"
		viewport.size = Vector2i(pose.rig_canvas_size)
		viewport.disable_3d = true
		viewport.transparent_bg = true
		viewport.world_2d = World2D.new()
		viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		figure.add_child(viewport)
		viewport.add_child(instance)
		_status_player = instance.get_node_or_null("AnimationPlayer") as AnimationPlayer
		_status_bounds = geometry["frame"]
		BattleRigCanvas.configure_viewport(viewport, instance as Node2D, _status_bounds)
		_status_viewport = viewport
		_status_rig_scene = pose.rig_scene
	if not is_instance_valid(_status_player) or not _status_player.has_animation(pose.rig_animation):
		return false
	_restore_rig_idle()
	if is_instance_valid(_rig_player):
		_rig_player.pause()
	if not _status_player.is_playing() or _status_player.assigned_animation != pose.rig_animation:
		_status_player.play(pose.rig_animation)
		_status_player.advance(0.0)
	_pose_sprite.texture = _status_viewport.get_texture()
	var rect := _pose_rect(pose)
	_pose_sprite.size = rect.size
	_pose_sprite.position = rect.position
	_pose_sprite.self_modulate = _idle_self_modulate
	figure.self_modulate.a = 0.0
	_pose_sprite.show()
	return true


func _clear_status_rig() -> void:
	if is_instance_valid(_status_viewport):
		_status_viewport.queue_free()
	_status_viewport = null
	_status_player = null
	_status_rig_scene = null
	_status_bounds = Rect2()


func _show_live_canvas(animation: StringName) -> bool:
	if not is_instance_valid(_rig_viewport) or not is_instance_valid(_rig_player) or not _rig_player.has_animation(animation):
		return false
	var rect := BattleFigureLayout.visual_rect(figure)
	_play_live_rig(animation)
	_pose_sprite.texture = _rig_viewport.get_texture()
	_pose_sprite.size = rect.size
	_pose_sprite.position = rect.position
	_pose_sprite.self_modulate = _idle_self_modulate
	figure.self_modulate.a = 0.0
	_pose_sprite.show()
	return true


func set_pose(next_state: StringName, ability_id: String = "", animation_override: StringName = &"", pose_override: CombatVisualPose = null) -> void:
	if _rig_defeated:
		next_state = DEAD if has_death_pose() else IDLE
		ability_id = ""
		animation_override = &""
		pose_override = null
	state = next_state
	if profile == null:
		return
	current_pose = pose_override if pose_override != null else _resolve_pose(next_state, ability_id)
	if state == HURT:
		var status_pose := profile.resolve_status_pose(active_status_poses)
		if status_pose != null and status_pose.preserve_on_hurt and _show_status_pose():
			return
	if state != IDLE and is_instance_valid(_status_player):
		_status_player.pause()
	if current_pose == profile.resolve_pose(IDLE):
		if state != DODGE and _show_status_pose():
			return
		_apply_pose_shader(null)
		_restore_rig_idle()
		if is_instance_valid(_status_player):
			_status_player.pause()
		_pose_sprite.hide()
		figure.self_modulate = _idle_self_modulate
		return
	_apply_pose_shader(current_pose)
	if current_pose.rig_scene != null and current_pose.rig_canvas_size != Vector2.ZERO and not _can_sample_rig(current_pose) and _show_status_rig(current_pose):
		return
	_pose_sprite.size = _pose_size(current_pose)
	if _can_sample_rig(current_pose):
		if state == HURT and _rig_player.has_animation(IDLE):
			_sample_rig(0.0, IDLE)
		_sample_rig(current_pose.rig_progress, animation_override if not animation_override.is_empty() else current_pose.rig_animation)
		_pose_sprite.texture = _rig_viewport.get_texture()
		_pose_sprite.position = BattleFigureLayout.visual_rect(figure).position
	else:
		_restore_rig_idle()
		if is_instance_valid(_rig_player):
			_rig_player.pause()
		_pose_sprite.texture = _texture_for_pose(current_pose)
		_pose_sprite.position = _pose_rect(current_pose).position
	_pose_sprite.self_modulate = _idle_self_modulate
	figure.self_modulate.a = 0.0
	_pose_sprite.show()


func reset() -> void:
	if not is_instance_valid(figure):
		return
	if not held_ability_id.is_empty() and not _rig_defeated:
		_show_held_pose()
	else:
		set_pose(IDLE)
	figure.modulate = _idle_modulate


func _show_held_pose() -> void:
	set_pose(STRIKE, held_ability_id)
	if current_pose != null and not current_pose.rig_hold_animation.is_empty() and is_instance_valid(_rig_player) and _rig_player.has_animation(current_pose.rig_hold_animation):
		_play_live_rig(current_pose.rig_hold_animation)
		if not _can_sample_rig(current_pose):
			_show_live_canvas(current_pose.rig_hold_animation)
	elif _can_sample_rig(current_pose):
		_sample_rig(maxf(current_pose.rig_progress, current_pose.rig_hold_progress), current_pose.rig_animation)


func hold_grip(ability_id: String) -> void:
	held_ability_id = ability_id
	reset()


func clear_grip() -> void:
	if held_ability_id.is_empty():
		return
	held_ability_id = ""
	reset()


func dispose() -> void:
	if is_instance_valid(_pose_sprite):
		_apply_pose_shader(null)
	_clear_status_rig()
	active_status_poses.clear()
	clear_grip()
	reset()
	if is_instance_valid(_pose_sprite):
		figure.remove_child(_pose_sprite)
		_pose_sprite.queue_free()
		figure.self_modulate = _idle_self_modulate
	_scene_viewports.clear()


func stationary_strike(event: Dictionary) -> void:
	var pose := action_pose(event)
	if profile != null and pose == profile.resolve_pose(IDLE):
		set_pose(IDLE)
	else:
		set_pose(STRIKE, str(event.get("ability_id", "")), _attack_rig_animation(pose, event), pose)


func freeze_pose() -> void:
	if is_instance_valid(_rig_player):
		_rig_player.pause()
	if is_instance_valid(_status_player):
		_status_player.pause()


func advance_stationary_strike(progress: float, event: Dictionary) -> void:
	if state == STRIKE and _can_sample_rig(current_pose):
		_sample_rig(lerpf(current_pose.rig_progress, 1.0, progress), _attack_rig_animation(current_pose, event))


func advance_stationary_hurt(progress: float) -> void:
	_advance_hurt(progress, 1.0)


func refresh_stationary_layout() -> void:
	if profile == null:
		return
	ground = BattleFigureLayout.ground_point(figure)
	reference_height = BattleFigureLayout.reference_height(figure, profile)
	figure.pivot_offset = ground
	if current_pose != null and is_instance_valid(_pose_sprite) and _pose_sprite.visible:
		var pose := current_pose
		if state == IDLE or state == HURT:
			var status_pose := profile.resolve_status_pose(active_status_poses)
			if status_pose != null and (state == IDLE or status_pose.preserve_on_hurt):
				pose = status_pose
		var rect := _pose_rect(pose)
		_pose_sprite.position = rect.position
		_pose_sprite.size = rect.size


func has_death_pose() -> bool:
	return profile != null and profile.has_death_pose()


func mark_defeated() -> void:
	if not held_ability_id.is_empty():
		held_ability_id = ""
	_rig_defeated = true
	_idle_modulate = Color.WHITE if has_death_pose() else DEFEATED_MODULATE
	reset()


static func reaction_state(event: Dictionary) -> StringName:
	var kind := str(event.get("type", ""))
	if kind == "miss" or (kind in ["attack", "counter", "grip", "status_attempt"] and BattleImpactProfile.is_miss(event)):
		return BattleFigureAnimator.DODGE
	if kind in ["attack", "counter"]:
		return BattleFigureAnimator.HURT
	if kind == "status_applied" and event.get("target_id") != event.get("actor_id"):
		var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
		if ability != null and ability.is_area_attack():
			return BattleFigureAnimator.HURT
	return &""


static func receives_hurt(event: Dictionary) -> bool:
	return BattleImpactProfile.hp_damage(event) > 0 or int(event.get("energy_loss", 0)) > 0 or (not BattleImpactProfile.is_miss(event) and bool(event.get("equipment_damage_only", false)) and bool(event.get("armor_damaged", false)))


func _advance_hurt(elapsed: float, duration: float) -> void:
	if state != HURT or _rig_defeated or not held_ability_id.is_empty() or not _can_sample_rig(current_pose):
		return
	_sample_rig(lerpf(current_pose.rig_progress, 1.0, clampf(elapsed / duration, 0.0, 1.0)), current_pose.rig_animation)


func pose_point(pose: CombatVisualPose, point: Vector2) -> Vector2:
	var local := figure.size * point if profile == null or pose == null else _pose_local_point(pose, point)
	return figure.get_transform() * local


func _attack_rig_animation(pose: CombatVisualPose, event: Dictionary) -> StringName:
	if not _can_sample_rig(pose):
		return &""
	if BattleImpactProfile.is_miss(event) and not pose.rig_miss_animation.is_empty() and _rig_player.has_animation(pose.rig_miss_animation):
		return pose.rig_miss_animation
	return pose.rig_animation


func target_contact_point(target_pose: CombatVisualPose, attack_pose: CombatVisualPose) -> Vector2:
	if attack_pose != null and attack_pose.target_contact_height_fraction >= 0.0:
		var anchor := target_pose.ground_anchor if target_pose != null else Vector2(0.5, 0.95)
		anchor.y = maxf(0.0, anchor.y - attack_pose.target_contact_height_fraction)
		return anchor
	return target_pose.hit_anchor if target_pose != null else Vector2(0.5, 0.5)


func visual_height() -> float:
	return reference_height if reference_height > 0.0 else figure.size.y


func visible_ground() -> Vector2:
	return figure.get_transform() * (ground if profile != null else BattleFigureLayout.ground_point(figure))


func visible_point(point: Vector2) -> Vector2:
	return pose_point(current_pose, point)
