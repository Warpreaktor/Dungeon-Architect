extends SceneTree


func _initialize() -> void:
	for hero_id in HeroCatalog.list_ids():
		assert(HeroCatalog.has(hero_id), "Hero resource failed to load: " + hero_id)
		assert(HeroCatalog.get_hero(hero_id).hero_id == hero_id)
	var hero: HeroDefinition = HeroCatalog.get_hero("varg")
	var monster: MonsterDefinition = MonsterCatalog.get_monster("skeleton")
	assert(hero.portrait != null and monster.portrait != null)
	_check_profile(hero.combat_visual_profile, true)
	for hero_id in ["greb", "burolom"]:
		var definition: HeroDefinition = HeroCatalog.get_hero(hero_id)
		_check_profile(definition.combat_visual_profile, true, hero_id != "greb")
		assert(definition.combat_visual_profile.strike.has_contact_anchor())
		assert(definition.combat_visual_profile.straight_melee_advance)
		var textures: Array[Texture2D] = []
		for state in [&"idle", &"wind_up", &"strike", &"hurt"]:
			var texture: Texture2D = CombatVisualProfile.texture_for(definition.combat_visual_profile, definition.portrait, state)
			assert(texture != definition.portrait)
			if hero_id == "greb" and state == &"strike":
				assert(texture == definition.combat_visual_profile.wind_up.texture)
			else:
				assert(not textures.has(texture))
			textures.append(texture)
	var luma := HeroCatalog.get_hero("luma").combat_visual_profile
	_check_profile(luma, true, false)
	assert(luma.beam_visual.motion == BattleBeamVisual.Motion.PROJECTILE)
	assert(luma.beam_visual.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
	_check_profile(monster.combat_visual_profile, false)
	_check_skeleton_poses(monster.combat_visual_profile, monster.portrait)
	_check_profile(MonsterCatalog.get_monster("fallen_hero").combat_visual_profile, false)
	for hero_id in HeroCatalog.list_ids():
		var other: HeroDefinition = HeroCatalog.get_hero(hero_id)
		if other.combat_visual_profile == null:
			assert(CombatVisualProfile.texture_for(other.combat_visual_profile, other.portrait) == other.portrait)
	for monster_id in MonsterCatalog.list_ids():
		var other: MonsterDefinition = MonsterCatalog.get_monster(monster_id)
		if other.combat_visual_profile == null:
			var portrait: Texture2D = other.portrait if other.portrait != null else other.icon
			assert(CombatVisualProfile.texture_for(other.combat_visual_profile, portrait) == portrait)
	assert(HeroDefinition.new().combat_visual_profile == null)
	assert(MonsterDefinition.new().combat_visual_profile == null)
	assert(CombatVisualProfile.texture_for(null, hero.portrait, &"strike") == hero.portrait)
	_check_overrides(hero.combat_visual_profile)
	_check_activity_center()
	assert(CombatVisualProfile.texture_for(CombatVisualProfile.new(), hero.portrait, &"hurt") == hero.portrait)
	quit()


func _check_profile(profile: CombatVisualProfile, faces_right: bool, embedded_slash: bool = true) -> void:
	assert(profile != null and profile.faces_right == faces_right)
	assert(not profile.should_flip(faces_right) and profile.should_flip(not faces_right))
	for state in [&"idle", &"wind_up", &"strike", &"hurt"]:
		var pose: CombatVisualPose = profile.resolve_pose(state)
		assert(pose != null)
		if pose.texture != null:
			assert(pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
			assert(pose.has_scene_layout() or (pose.fallback_pose != null and pose.fallback_pose.has_scene_layout()))
		else:
			assert(profile.idle_rig != null and not pose.rig_animation.is_empty())
		assert(pose.embedded_slash == (embedded_slash and state == &"strike"))
		var size: Vector2 = pose.rendered_size(400.0 * profile.display_scale, profile.idle_rig_canvas_size if pose.texture == null else Vector2.ZERO)
		assert(size.x > 0.0 and size.y > 0.0)
		for point in [pose.ground_anchor, pose.hit_anchor, pose.effect_anchor]:
			assert(point.x >= 0.0 and point.x <= 1.0 and point.y >= 0.0 and point.y <= 1.0)
			var normal: Vector2 = CombatVisualPose.point_offset(point, size, false)
			var mirrored: Vector2 = CombatVisualPose.point_offset(point, size, true)
			assert(is_equal_approx(normal.x + mirrored.x, size.x) and is_equal_approx(normal.y, mirrored.y))
	assert(profile.resolve_pose(&"unknown") == profile.idle)


func _check_overrides(base: CombatVisualProfile) -> void:
	var original_poses := base.ability_poses.duplicate()
	var profile: CombatVisualProfile = base.duplicate() as CombatVisualProfile
	var special := CombatVisualPoseSet.new()
	var strike := CombatVisualPose.new()
	strike.texture = profile.wind_up.texture
	special.strike = strike
	special.hurt = CombatVisualPose.new()
	profile.ability_poses = {"special": special}
	assert(profile.resolve_pose(&"strike", "special") == strike)
	assert(profile.resolve_pose(&"wind_up", "special") == profile.wind_up)
	assert(profile.resolve_pose(&"hurt", "special") == profile.hurt)
	assert(profile.resolve_pose(&"strike", "unknown") == profile.strike)
	assert(base.ability_poses == original_poses)
	var path: String = "user://combat_visual_profile_test_%d.tres" % OS.get_process_id()
	assert(ResourceSaver.save(profile, path) == OK)
	var restored: CombatVisualProfile = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CombatVisualProfile
	assert(restored != null)
	assert(restored.resolve_pose(&"strike", "special").texture == profile.wind_up.texture)
	assert(restored.resolve_pose(&"hurt", "special").texture == profile.hurt.texture)
	assert(DirAccess.remove_absolute(path) == OK)
	profile.strike = null
	assert(profile.resolve_pose(&"strike") == profile.idle)


func _check_skeleton_poses(profile: CombatVisualProfile, portrait: Texture2D) -> void:
	for ability_id in profile.ability_poses:
		for state in [&"wind_up", &"strike"]:
			var pose := profile.resolve_pose(state, ability_id)
			assert(pose == profile.ability_poses[ability_id].pose_for(state))
			if ability_id in ["skeleton_rusty_slash", "skeleton_bone_kick", "skeleton_grave_stare"]:
				assert(pose.texture != null and pose.rig_animation.is_empty())
				assert(profile.resolve_pose(state, ability_id, false) == pose)
				assert(CombatVisualProfile.texture_for(profile, portrait, state, ability_id) == pose.texture)
			else:
				assert(pose.texture == null and not pose.rig_animation.is_empty())
				assert(profile.resolve_pose(state, ability_id, false) == profile.idle)
				assert(CombatVisualProfile.texture_for(profile, portrait, state, ability_id) == profile.idle.texture)
	assert(profile.resolve_pose(&"hurt") == profile.hurt and profile.hurt.texture != null)
	assert(profile.hurt.rig_animation.is_empty())
	assert(CombatVisualProfile.texture_for(profile, portrait, &"hurt") == profile.hurt.texture)
	var disabled := profile.duplicate() as CombatVisualProfile
	disabled.idle_rig_enabled = false
	assert(disabled.resolve_pose(&"hurt") == profile.hurt)
	assert(disabled.resolve_pose(&"strike", "skeleton_bone_kick") == profile.ability_poses["skeleton_bone_kick"].strike)
	assert(disabled.resolve_pose(&"strike", "skeleton_rusty_slash") == profile.strike)


func _check_activity_center() -> void:
	var profile := CombatVisualProfile.new()
	profile.idle = CombatVisualPose.new()
	profile.idle.ground_anchor = Vector2(0.25, 0.9)
	assert(profile.activity_center_anchor().is_equal_approx(Vector2(0.5, 0.9)))
	profile.idle_rig = PackedScene.new()
	profile.idle_rig_ground_anchor = Vector2(0.8, 0.75)
	assert(profile.activity_center_anchor().is_equal_approx(Vector2(0.5, 0.75)))
	var indicator := BattleFigureLayout.ACTIVE_TURN_INDICATOR.instantiate() as ActiveTurnIndicator
	var marker := BattleFigureLayout.marker_rect_for_body_height(100.0, 0.5)
	assert(is_equal_approx(marker.size.x, 100.0 * 0.5 * indicator.width_factor))
	assert(is_equal_approx(marker.size.y, marker.size.x * indicator.depth_ratio))
	assert(is_equal_approx(marker.get_center().y, 100.0 * indicator.vertical_offset))
	indicator.free()
