class_name BattleFigureAnimator
extends RefCounted

const IDLE: StringName = &"idle"
const WIND_UP: StringName = &"wind_up"
const STRIKE: StringName = &"strike"
const HURT: StringName = &"hurt"
const DEAD: StringName = &"dead"
const DEFEATED_MODULATE: Color = Color("#87909c")

var figure: TextureRect
var profile: CombatVisualProfile
var state: StringName = IDLE
var current_pose: CombatVisualPose
var home: Vector2
var ground: Vector2
var reference_height: float
var visual_lift: float = 0.0
var _pose_sprite: TextureRect
var _scene_viewports: Dictionary = {}
var _pose_geometries: Dictionary = {}
var _beam: Sprite2D
var _motion_trail: BattleMotionTrail
var _soul_absorption: BattleSoulAbsorption
var _beam_motion: BattleBeamVisual.Motion
var _beam_origin: Vector2
var _beam_destination: Vector2
var _idle_self_modulate: Color
var _idle_modulate: Color
var _idle_scale: Vector2
var _idle_z_index: int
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
var grip_return_home: Vector2
var _grip_release_start: Vector2
var _rig_windup_start: float = 0.0


func _init(node: TextureRect, visual_profile: CombatVisualProfile = null, rig_viewport: SubViewport = null) -> void:
	figure = node
	profile = visual_profile
	home = figure.position
	_idle_self_modulate = figure.self_modulate
	_idle_modulate = figure.modulate
	_idle_scale = figure.scale
	_idle_z_index = figure.z_index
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


func _attack_pose(event: Dictionary) -> CombatVisualPose:
	var ability_id: String = str(event.get("ability_id", ""))
	if str(event.get("type", "")) == "counter" and profile != null:
		var poses: CombatVisualPoseSet = profile.ability_poses.get(ability_id)
		if poses != null and poses.counter_strike != null and poses.counter_strike.texture != null:
			return poses.counter_strike
	return _resolve_pose(STRIKE, ability_id)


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


func is_rendering_pose(pose: CombatVisualPose) -> bool:
	if pose == null or current_pose != pose or not is_instance_valid(_pose_sprite) or not _pose_sprite.visible:
		return false
	if _can_sample_rig(pose):
		return _pose_sprite.texture == _rig_viewport.get_texture()
	if pose.has_scene_layout():
		var viewport := _scene_viewports.get(pose.rig_scene) as SubViewport
		return is_instance_valid(viewport) and viewport.get_child_count() > 0 and viewport.get_child(0).scene_file_path == pose.rig_scene.resource_path and _pose_sprite.texture == viewport.get_texture()
	if pose.rig_scene != null and is_instance_valid(_status_viewport):
		return _pose_sprite.texture == _status_viewport.get_texture()
	return pose.texture != null and _pose_sprite.texture == pose.texture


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
		if _show_status_pose():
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
	_clear_beam()
	_clear_motion_trail()
	_clear_soul_absorption()
	if not is_instance_valid(figure):
		return
	if not held_ability_id.is_empty() and not _rig_defeated:
		_show_held_pose()
	else:
		set_pose(IDLE)
	visual_lift = 0.0
	figure.position = home
	figure.scale = _idle_scale
	figure.modulate = _idle_modulate
	figure.z_index = 2 if not held_ability_id.is_empty() and not _rig_defeated else _idle_z_index


func _show_held_pose() -> void:
	set_pose(STRIKE, held_ability_id)
	if current_pose != null and not current_pose.rig_hold_animation.is_empty() and is_instance_valid(_rig_player) and _rig_player.has_animation(current_pose.rig_hold_animation):
		_play_live_rig(current_pose.rig_hold_animation)
		if not _can_sample_rig(current_pose):
			_show_live_canvas(current_pose.rig_hold_animation)
	elif _can_sample_rig(current_pose):
		_sample_rig(maxf(current_pose.rig_progress, current_pose.rig_hold_progress), current_pose.rig_animation)


func hold_grip(ability_id: String, return_home: Vector2) -> void:
	held_ability_id = ability_id
	grip_return_home = return_home
	home = figure.position
	reset()


func clear_grip() -> void:
	if held_ability_id.is_empty():
		return
	held_ability_id = ""
	home = grip_return_home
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


func queue_grip_release(tween: Tween, seconds: float) -> void:
	tween.tween_callback(func() -> void: _grip_release_start = figure.position)
	tween.tween_method(_advance_grip_release, 0.0, 1.0, seconds)
	tween.tween_callback(clear_grip)


func _advance_grip_release(progress: float) -> void:
	if held_ability_id.is_empty():
		return
	if not _rig_defeated and _can_sample_rig(current_pose):
		_sample_rig(lerpf(maxf(current_pose.rig_progress, current_pose.rig_hold_progress), 1.0, progress), current_pose.rig_animation)
	figure.position = _grip_release_start.lerp(grip_return_home, progress)


func prepare_attack(target: BattleFigureAnimator, ability_id: String) -> void:
	figure.z_index = 2
	target.figure.z_index = 1
	set_pose(WIND_UP, ability_id)


func _prepare_rig_attack(target: BattleFigureAnimator, ability_id: String, pose: CombatVisualPose, animation: StringName) -> void:
	_rig_windup_start = pose.rig_progress if state == WIND_UP and current_pose == pose else 0.0
	prepare_attack(target, ability_id)
	_sample_rig(_rig_windup_start, animation)


func _advance_rig_windup(progress: float, destination: float, animation: StringName) -> void:
	_sample_rig(lerpf(_rig_windup_start, destination, progress), animation)


func strike(target: BattleFigureAnimator, event: Dictionary, strike_scale: float) -> void:
	var ability_id := str(event.get("ability_id", ""))
	var pose := _attack_pose(event) if profile != null else null
	set_pose(STRIKE, ability_id, _attack_rig_animation(pose, event), pose)
	if profile != null:
		figure.scale = _idle_scale * strike_scale
	if receives_hurt(event) and target.held_ability_id.is_empty():
		target.set_pose(HURT)


func stationary_strike(target: BattleFigureAnimator, event: Dictionary) -> void:
	var pose := action_pose(event)
	if profile != null and pose == profile.resolve_pose(IDLE):
		set_pose(IDLE)
	else:
		set_pose(STRIKE, str(event.get("ability_id", "")), _attack_rig_animation(pose, event), pose)
	if target != null and not BattleImpactProfile.is_miss(event) and receives_hurt(event):
		target.set_pose(HURT)


func advance_stationary_strike(progress: float, event: Dictionary) -> void:
	if state == STRIKE and _can_sample_rig(current_pose):
		_sample_rig(lerpf(current_pose.rig_progress, 1.0, progress), _attack_rig_animation(current_pose, event))


func advance_stationary_hurt(progress: float) -> void:
	_advance_hurt(progress, 1.0)


func refresh_stationary_layout() -> void:
	home = figure.position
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
		home = grip_return_home
		held_ability_id = ""
	_rig_defeated = true
	_idle_modulate = Color.WHITE if has_death_pose() else DEFEATED_MODULATE
	reset()


static func receives_hurt(event: Dictionary) -> bool:
	return BattleImpactProfile.hp_damage(event) > 0 or int(event.get("energy_loss", 0)) > 0 or (not BattleImpactProfile.is_miss(event) and bool(event.get("equipment_damage_only", false)) and bool(event.get("armor_damaged", false)))


func _hurt_duration(event: Dictionary, available: float) -> float:
	if profile == null or not receives_hurt(event):
		return 0.0
	var pose := profile.resolve_pose(HURT)
	if not _can_sample_rig(pose):
		return 0.0
	return minf(available, _rig_player.get_animation(pose.rig_animation).length)


func _advance_hurt(elapsed: float, duration: float) -> void:
	if state != HURT or _rig_defeated or not held_ability_id.is_empty() or not _can_sample_rig(current_pose):
		return
	_sample_rig(lerpf(current_pose.rig_progress, 1.0, clampf(elapsed / duration, 0.0, 1.0)), current_pose.rig_animation)


func pose_point_at_home(pose: CombatVisualPose, point: Vector2, scale_multiplier: float = 1.0) -> Vector2:
	if profile == null or pose == null:
		return home + figure.pivot_offset + (figure.size * point - figure.pivot_offset) * _idle_scale * scale_multiplier
	var offset := _pose_local_point(pose, point) - ground
	return home + ground + offset * _idle_scale * scale_multiplier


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


func melee_contact(target: BattleFigureAnimator, event: Dictionary, choreography: BattleMeleeChoreography) -> Vector2:
	var attack_pose: CombatVisualPose = _resolve_pose(STRIKE, str(event.get("ability_id", "")))
	var hurt_state: StringName = HURT if receives_hurt(event) else IDLE
	var target_status_pose: CombatVisualPose = target.profile.resolve_status_pose(target.active_status_poses) if target.profile != null else null
	var keep_status_pose := target_status_pose != null and target_status_pose.preserve_on_hurt
	var target_pose: CombatVisualPose = target_status_pose if keep_status_pose else (target.current_pose if not target.held_ability_id.is_empty() or (hurt_state == IDLE and not target.active_status_poses.is_empty()) else (target._resolve_pose(hurt_state) if target.profile != null else null))
	var target_anchor: Vector2 = target_contact_point(target_pose, attack_pose)
	var target_point: Vector2 = target.pose_point_at_home(target_pose, target_anchor)
	var weapon_point: Vector2 = pose_point_at_home(attack_pose, attack_pose.contact_anchor, choreography.strike_scale)
	var destination: Vector2 = home + target_point - weapon_point
	if profile != null and profile.straight_melee_advance:
		destination.y = home.y
	if BattleImpactProfile.is_miss(event):
		var direction: float = signf(target.home.x - home.x)
		destination.x -= direction * reference_height * choreography.dodge_gap_fraction
	return destination


func queue_melee(tween: Tween, target: BattleFigureAnimator, event: Dictionary,
		choreography: BattleMeleeChoreography, impact: Callable, hit_stop: float = 0.0,
		effect_advance: Callable = Callable(), effect_finish: Callable = Callable(), dodge_recoil: float = 0.0,
		windup_impact: Callable = Callable(), extra_targets: Array[BattleFigureAnimator] = []) -> bool:
	if profile == null or choreography == null:
		return false
	var pose: CombatVisualPose = _attack_pose(event)
	if pose == null or not pose.has_contact_anchor():
		return false
	var pose_set: CombatVisualPoseSet = profile.ability_poses.get(str(event.get("ability_id", "")))
	if pose_set != null and (pose == pose_set.strike or pose == pose_set.counter_strike) and pose_set.melee_choreography != null:
		choreography = pose_set.melee_choreography
	var contact: Vector2 = melee_contact(target, event, choreography)
	var direction: float = signf(target.home.x - home.x)
	var windup: Vector2 = home - Vector2(direction * reference_height * choreography.windup_fraction, 0.0)
	var approach: float = choreography.approach_duration(windup.distance_to(contact), reference_height)
	var lift_fraction: float = 0.0 if profile != null and profile.straight_melee_advance else choreography.approach_lift_fraction
	queue_attack(tween, target, event, contact, windup, choreography.windup_seconds,
		approach, choreography.contact_seconds + choreography.hold_seconds, choreography.recover_seconds,
		choreography.hurt_recoil_fraction, choreography.strike_scale, impact, choreography.contact_seconds, hit_stop, effect_advance, effect_finish, dodge_recoil, lift_fraction, choreography.recovery_move_delay_fraction, choreography.rig_linear_timing, windup_impact, extra_targets)
	return true


func _clear_motion_trail() -> void:
	if is_instance_valid(_motion_trail):
		_motion_trail.hide()
		_motion_trail.queue_free()
	_motion_trail = null


func _begin_motion_trail(scene: PackedScene, pose: CombatVisualPose, start: Vector2, destination: Vector2, lift: float) -> void:
	if pose == null or not is_instance_valid(figure) or figure.get_parent() == null:
		return
	var texture := _texture_for_pose(pose)
	if texture == null:
		return
	if not is_instance_valid(_motion_trail):
		var instance := scene.instantiate()
		_motion_trail = instance as BattleMotionTrail
		if _motion_trail == null:
			if is_instance_valid(instance):
				instance.free()
			return
		figure.get_parent().add_child(_motion_trail)
	var size := pose.rendered_size(reference_height) * figure.scale.abs()
	var anchor := figure.get_transform() * ground - figure.position
	_motion_trail.begin(texture, start + anchor, destination + anchor, size, pose.ground_anchor, figure.flip_h, lift)

func _advance_motion_trail(progress: float, fade_end: bool) -> void:
	if is_instance_valid(_motion_trail):
		_motion_trail.advance(progress, fade_end)


func _fade_motion_trail(progress: float) -> void:
	if is_instance_valid(_motion_trail):
		_motion_trail.fade(progress)


func _clear_beam() -> void:
	if is_instance_valid(_beam):
		_beam.hide()
		_beam.queue_free()
	_beam = null


func _start_beam(target: BattleFigureAnimator, event: Dictionary, config: BattleBeamVisual) -> void:
	_clear_beam()
	set_pose(STRIKE, str(event.get("ability_id", "")))
	var source: Vector2 = visible_point(current_pose.effect_anchor)
	var target_pose: CombatVisualPose = target._resolve_pose(HURT if receives_hurt(event) else IDLE) if target.profile != null else null
	var end: Vector2 = target.pose_point_at_home(target_pose, target_pose.hit_anchor if target_pose != null else Vector2(0.5, 0.5))
	if BattleImpactProfile.is_miss(event):
		end.y -= target.figure.size.y * config.miss_offset_fraction
	var delta: Vector2 = end - source
	_beam = Sprite2D.new()
	_beam.name = "CombatBeam"
	_beam.texture = config.texture
	_beam.centered = false
	_beam_motion = config.motion
	_beam_origin = source
	_beam_destination = end
	_beam.position = source
	_beam.rotation = delta.angle()
	var scale_y: float = reference_height * config.height_fraction / config.texture.get_height()
	if _beam_motion == BattleBeamVisual.Motion.PROJECTILE:
		_beam.offset = -config.texture.get_size() * config.projectile_anchor.clamp(Vector2.ZERO, Vector2.ONE)
		_beam.scale = Vector2.ONE * scale_y
	else:
		_beam.offset = Vector2(0.0, -config.texture.get_height() * 0.5)
		_beam.scale = Vector2(maxf(delta.length(), 1.0) / config.texture.get_width(), scale_y)
	_beam.set_meta(&"full_scale", _beam.scale)
	_beam.set_meta(&"flight_angle", _beam.rotation)
	_beam.set_meta(&"projectile_turns", config.projectile_turns)
	_beam.z_index = 3
	figure.get_parent().add_child(_beam)
	_advance_beam(0.0)


func _advance_beam(progress: float) -> void:
	if not is_instance_valid(_beam):
		return
	if _beam_motion == BattleBeamVisual.Motion.PROJECTILE:
		_beam.position = _beam_origin.lerp(_beam_destination, progress)
		_beam.rotation = float(_beam.get_meta(&"flight_angle")) + TAU * float(_beam.get_meta(&"projectile_turns")) * progress
	else:
		var full_scale: Vector2 = _beam.get_meta(&"full_scale")
		_beam.scale.x = full_scale.x * maxf(progress, 0.001)
	_beam.modulate.a = minf(1.0, progress * 5.0)


func _finish_projectile_flight() -> void:
	if is_instance_valid(_beam) and _beam_motion == BattleBeamVisual.Motion.PROJECTILE:
		_beam.hide()


func _fade_beam(progress: float) -> void:
	if is_instance_valid(_beam):
		_beam.modulate.a = 1.0 - progress


func queue_beam(tween: Tween, target: BattleFigureAnimator, event: Dictionary,
		choreography: BattleMeleeChoreography, impact: Callable, hit_stop: float,
		effect_advance: Callable, effect_finish: Callable, dodge_recoil: float) -> bool:
	var ability_id: String = str(event.get("ability_id", ""))
	var config: BattleBeamVisual = profile.resolve_beam_visual(ability_id) if profile != null else null
	if profile == null or config == null or config.texture == null or not config.applies_to(AbilityCatalog.get_ability(ability_id)) or choreography == null:
		return false
	var direction: Vector2 = (target.home - home).normalized()
	tween.tween_callback(prepare_attack.bind(target, ability_id))
	tween.tween_interval(choreography.windup_seconds)
	tween.tween_callback(_start_beam.bind(target, event, config))
	var travel := tween.tween_method(_advance_beam, 0.0, 1.0, config.travel_seconds)
	if config.motion == BattleBeamVisual.Motion.PROJECTILE:
		travel.set_trans(Tween.TRANS_LINEAR)
	else:
		travel.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_callback(strike.bind(target, event, 1.0))
	tween.tween_callback(impact)
	tween.tween_callback(_finish_projectile_flight)
	if hit_stop > 0.0:
		if effect_advance.is_valid():
			tween.tween_method(effect_advance, 0.0, hit_stop, hit_stop).set_trans(Tween.TRANS_LINEAR)
		else:
			tween.tween_interval(hit_stop)
	var hold: float = choreography.contact_seconds + choreography.hold_seconds
	var hurt_duration := target._hurt_duration(event, hold + choreography.recover_seconds)
	tween.tween_interval(hold)
	if hurt_duration > 0.0:
		tween.parallel().tween_method(target._advance_hurt.bind(hurt_duration), 0.0, hold, hold).set_trans(Tween.TRANS_LINEAR)
	if receives_hurt(event):
		tween.parallel().tween_property(target.figure, "position", target.home + direction * target.figure.size.x * choreography.hurt_recoil_fraction, choreography.contact_seconds)
	elif bool(event.get("dodged", false)):
		tween.parallel().tween_property(target.figure, "position", target.home + direction * target.figure.size.x * dodge_recoil, choreography.contact_seconds)
	if effect_advance.is_valid():
		tween.parallel().tween_method(effect_advance, hit_stop, hit_stop + hold, hold).set_trans(Tween.TRANS_LINEAR)
	tween.tween_method(_fade_beam, 0.0, 1.0, choreography.recover_seconds).set_trans(Tween.TRANS_LINEAR)
	if hurt_duration > 0.0:
		tween.parallel().tween_method(target._advance_hurt.bind(hurt_duration), hold, hold + choreography.recover_seconds, choreography.recover_seconds).set_trans(Tween.TRANS_LINEAR)
	tween.parallel().tween_property(target.figure, "position", target.home, choreography.recover_seconds)
	tween.parallel().tween_property(target.figure, "modulate", target._idle_modulate, choreography.recover_seconds)
	if effect_advance.is_valid():
		tween.parallel().tween_method(effect_advance, hit_stop + hold, hit_stop + hold + choreography.recover_seconds, choreography.recover_seconds).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(_clear_beam)
	tween.tween_callback(set_pose.bind(&"recovery", ability_id))
	tween.tween_interval(choreography.recover_seconds)
	if effect_finish.is_valid():
		tween.tween_callback(effect_finish)
	tween.tween_callback(reset)
	tween.tween_callback(target.reset)
	return true


func _clear_soul_absorption() -> void:
	if is_instance_valid(_soul_absorption):
		_soul_absorption.hide()
		_soul_absorption.queue_free()
	_soul_absorption = null


func _start_soul_absorption(scene: PackedScene, target: BattleFigureAnimator) -> void:
	_clear_soul_absorption()
	if current_pose == null or not is_instance_valid(target.figure) or figure.get_parent() == null:
		return
	_soul_absorption = scene.instantiate() as BattleSoulAbsorption
	if _soul_absorption == null:
		return
	figure.get_parent().add_child(_soul_absorption)
	var source: TextureRect = target._pose_sprite if is_instance_valid(target._pose_sprite) and target._pose_sprite.visible else target.figure
	_soul_absorption.begin(source, figure.get_parent().get_global_transform() * visible_point(current_pose.mouth_anchor))


func _advance_soul_absorption(progress: float) -> void:
	if is_instance_valid(_soul_absorption):
		_soul_absorption.advance(progress)


func queue_soul_absorption(tween: Tween, target: BattleFigureAnimator, event: Dictionary, impact: Callable) -> bool:
	var ability_id := str(event.get("ability_id", ""))
	var poses: CombatVisualPoseSet = profile.ability_poses.get(ability_id) if profile != null else null
	if poses == null or poses.soul_absorption == null:
		return false
	var config := poses.soul_absorption.instantiate() as BattleSoulAbsorption
	if config == null:
		return false
	var windup := config.windup_seconds
	var travel := config.travel_seconds
	var hold := config.hold_seconds
	var recovery := config.recover_seconds
	config.free()
	tween.tween_callback(set_pose.bind(WIND_UP, ability_id))
	tween.tween_interval(windup)
	tween.tween_callback(set_pose.bind(STRIKE, ability_id))
	if bool(event.get("status_applied", false)) and not bool(event.get("dodged", false)):
		tween.tween_callback(_start_soul_absorption.bind(poses.soul_absorption, target))
		tween.tween_method(_advance_soul_absorption, 0.0, 1.0, travel).set_trans(Tween.TRANS_LINEAR)
		tween.tween_callback(_clear_soul_absorption)
	else:
		tween.tween_interval(hold)
	tween.tween_callback(impact)
	tween.tween_interval(hold)
	tween.tween_callback(set_pose.bind(&"recovery", ability_id))
	tween.tween_interval(recovery)
	tween.tween_callback(reset)
	return true


func queue_ranged(tween: Tween, target: BattleFigureAnimator, event: Dictionary,
		choreography: BattleMeleeChoreography, impact: Callable, hit_stop: float = 0.0,
		effect_advance: Callable = Callable(), effect_finish: Callable = Callable(), dodge_recoil: float = 0.0) -> void:
	var ability_id := str(event.get("ability_id", ""))
	var poses: CombatVisualPoseSet = profile.ability_poses.get(ability_id) if profile != null else null
	var timing := poses.melee_choreography if poses != null and poses.melee_choreography != null else choreography
	if timing == null:
		timing = BattleMeleeChoreography.new()
	if queue_beam(tween, target, event, timing, impact, hit_stop, effect_advance, effect_finish, dodge_recoil):
		return
	queue_attack(tween, target, event, home, home, timing.windup_seconds, 0.0,
		timing.contact_seconds + timing.hold_seconds, timing.recover_seconds,
		timing.hurt_recoil_fraction, 1.0, impact, timing.contact_seconds, hit_stop,
		effect_advance, effect_finish, dodge_recoil)


func queue_attack(tween: Tween, target: BattleFigureAnimator, event: Dictionary,
		contact: Vector2, windup: Vector2, windup_seconds: float, approach_seconds: float,
		hold_seconds: float, recover_seconds: float, recoil_fraction: float, strike_scale: float,
		impact: Callable, contact_seconds: float = 0.09, hit_stop: float = 0.0,
		effect_advance: Callable = Callable(), effect_finish: Callable = Callable(), dodge_recoil: float = 0.0, lift_fraction: float = 0.0, recovery_move_delay_fraction: float = 0.0, rig_linear_timing: bool = false,
		windup_impact: Callable = Callable(), extra_targets: Array[BattleFigureAnimator] = []) -> void:
	var ability_id: String = str(event.get("ability_id", ""))
	var windup_pose: CombatVisualPose = _resolve_pose(WIND_UP, ability_id) if profile != null else null
	var strike_pose: CombatVisualPose = _attack_pose(event) if profile != null else null
	var rig_motion: bool = _can_sample_rig(windup_pose) and _can_sample_rig(strike_pose) and windup_pose.rig_animation == strike_pose.rig_animation
	var attack_animation := _attack_rig_animation(strike_pose, event)
	var pose_set: CombatVisualPoseSet = profile.ability_poses.get(ability_id) if profile != null else null
	var trail_scene: PackedScene = pose_set.motion_trail if pose_set != null and approach_seconds > 0.0 and not windup.is_equal_approx(contact) else null
	var hold_progress := maxf(strike_pose.rig_progress, strike_pose.rig_hold_progress) if rig_motion else 0.0
	if rig_motion:
		tween.tween_callback(_prepare_rig_attack.bind(target, ability_id, windup_pose, attack_animation))
	else:
		tween.tween_callback(prepare_attack.bind(target, ability_id))
	tween.tween_property(figure, "position", windup, windup_seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if rig_motion:
		tween.parallel().tween_method(_advance_rig_windup.bind(windup_pose.rig_progress, attack_animation), 0.0, 1.0, windup_seconds).set_trans(Tween.TRANS_LINEAR if rig_linear_timing else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if windup_impact.is_valid():
		if not rig_motion:
			tween.tween_callback(set_pose.bind(STRIKE, ability_id))
		tween.tween_callback(windup_impact)
	if trail_scene != null:
		tween.tween_callback(_begin_motion_trail.bind(trail_scene, windup_pose, windup, contact, reference_height * lift_fraction))
	if lift_fraction > 0.0 and reference_height > 0.0:
		tween.tween_method(_approach_with_lift.bind(windup, contact, reference_height * lift_fraction), 0.0, 1.0, approach_seconds).set_trans(Tween.TRANS_LINEAR)
	else:
		tween.tween_property(figure, "position", contact, approach_seconds).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	if trail_scene != null:
		tween.parallel().tween_method(_advance_motion_trail.bind(false), 0.0, 1.0, approach_seconds).set_trans(Tween.TRANS_LINEAR if lift_fraction > 0.0 else Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	if rig_motion:
		tween.parallel().tween_method(_sample_rig.bind(attack_animation), windup_pose.rig_progress, strike_pose.rig_progress, approach_seconds).set_trans(Tween.TRANS_LINEAR if rig_linear_timing else Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	tween.tween_callback(strike.bind(target, event, strike_scale))
	tween.tween_callback(impact)
	if hit_stop > 0.0:
		if effect_advance.is_valid():
			tween.tween_method(effect_advance, 0.0, hit_stop, hit_stop).set_trans(Tween.TRANS_LINEAR)
		else:
			tween.tween_interval(hit_stop)
	var hurt_duration := target._hurt_duration(event, hold_seconds + recover_seconds)
	tween.tween_interval(hold_seconds)
	if trail_scene != null and hold_seconds > 0.0:
		tween.parallel().tween_method(_fade_motion_trail, 0.0, 1.0, hold_seconds).set_trans(Tween.TRANS_LINEAR)
	if hurt_duration > 0.0:
		tween.parallel().tween_method(target._advance_hurt.bind(hurt_duration), 0.0, hold_seconds, hold_seconds).set_trans(Tween.TRANS_LINEAR)
	if rig_motion and hold_progress > strike_pose.rig_progress:
		tween.parallel().tween_method(_sample_rig.bind(attack_animation), strike_pose.rig_progress, hold_progress, hold_seconds).set_trans(Tween.TRANS_LINEAR)
	var direction: Vector2 = (target.home - home).normalized()
	if target.profile != null and receives_hurt(event):
		var recoil: Vector2 = target.home + direction * target.figure.size.x * recoil_fraction
		tween.parallel().tween_property(target.figure, "position", recoil, minf(contact_seconds, hold_seconds))
	elif bool(event.get("dodged", false)) and dodge_recoil > 0.0:
		var evade: Vector2 = target.home + direction * target.figure.size.x * dodge_recoil
		tween.parallel().tween_property(target.figure, "position", evade, minf(contact_seconds, hold_seconds)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	if effect_advance.is_valid():
		tween.parallel().tween_method(effect_advance, hit_stop, hit_stop + hold_seconds, hold_seconds).set_trans(Tween.TRANS_LINEAR)
	if event.get("type") == "grip" and not BattleImpactProfile.is_miss(event):
		tween.tween_callback(func() -> void: hold_grip(ability_id, home))
		return
	if not rig_motion:
		tween.tween_callback(set_pose.bind(IDLE, ""))
	var move_delay := recover_seconds * clampf(recovery_move_delay_fraction, 0.0, 0.9)
	if trail_scene != null and recover_seconds > 0.0:
		tween.tween_callback(_begin_motion_trail.bind(trail_scene, strike_pose, contact, home, 0.0))
	tween.tween_property(figure, "position", home, recover_seconds - move_delay).set_delay(move_delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if trail_scene != null and recover_seconds > 0.0:
		tween.parallel().tween_method(_advance_motion_trail.bind(true), 0.0, 1.0, recover_seconds - move_delay).set_delay(move_delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if hurt_duration > 0.0:
		tween.parallel().tween_method(target._advance_hurt.bind(hurt_duration), hold_seconds, hold_seconds + recover_seconds, recover_seconds).set_trans(Tween.TRANS_LINEAR)
	if rig_motion:
		tween.parallel().tween_method(_sample_rig.bind(attack_animation), hold_progress, 1.0, recover_seconds).set_trans(Tween.TRANS_LINEAR if rig_linear_timing else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(figure, "scale", _idle_scale, recover_seconds)
	tween.parallel().tween_property(target.figure, "position", target.home, recover_seconds)
	tween.parallel().tween_property(target.figure, "modulate", target._idle_modulate, recover_seconds)
	for extra in extra_targets:
		tween.parallel().tween_property(extra.figure, "position", extra.home, recover_seconds)
		tween.parallel().tween_property(extra.figure, "modulate", extra._idle_modulate, recover_seconds)
	if effect_advance.is_valid():
		tween.parallel().tween_method(effect_advance, hit_stop + hold_seconds, hit_stop + hold_seconds + recover_seconds, recover_seconds).set_trans(Tween.TRANS_LINEAR)
	if effect_finish.is_valid():
		tween.tween_callback(effect_finish)
	tween.tween_callback(reset)
	tween.tween_callback(target.reset)
	for extra in extra_targets:
		tween.tween_callback(extra.reset)


func react_to_area_hit(event: Dictionary, source: BattleFigureAnimator, recoil_fraction: float, dodge_recoil: float) -> void:
	if receives_hurt(event) and held_ability_id.is_empty():
		set_pose(HURT)
	var direction: Vector2 = (home - source.home).normalized()
	if receives_hurt(event):
		figure.position = home + direction * figure.size.x * recoil_fraction
	elif bool(event.get("dodged", false)):
		figure.position = home + direction * figure.size.x * dodge_recoil


func _approach_with_lift(progress: float, start: Vector2, destination: Vector2, height: float) -> void:
	visual_lift = maxf(0.0, sin(progress * PI) * height) if progress < 1.0 else 0.0
	figure.position = start.lerp(destination, progress) - Vector2(0.0, visual_lift)


func visible_ground() -> Vector2:
	return figure.get_transform() * (ground if profile != null else BattleFigureLayout.ground_point(figure))


func visible_point(point: Vector2) -> Vector2:
	var local := figure.size * point if profile == null or current_pose == null else _pose_local_point(current_pose, point)
	return figure.get_transform() * local


func visible_texture_node() -> TextureRect:
	return _pose_sprite if is_instance_valid(_pose_sprite) and _pose_sprite.visible else figure
