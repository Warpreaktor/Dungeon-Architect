extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var env := BattleEnvironment.new()
	root.add_child(env)
	env.size = Vector2(1280, 800)
	env.set_stage_rect(Rect2(0, 0, 1280, 560))
	var config := env.profile.reactions
	assert(config != null)
	var impact := BattleImpactProfile.new()
	var hit := {"hp_damage": 2}
	var crit := {"hp_damage": 2, "critical": true}
	var point := env.normalized_to_local(Vector2(0.45, 0.45))
	var ground := env.normalized_to_local(Vector2(0.45, 0.67))
	env.begin_reaction(hit, impact)
	env._reaction_tween.pause()
	env._reaction_tween.custom_step(config.windup_seconds + 0.01)
	assert(is_equal_approx(env._reaction_dim, 1.0 - config.windup_dim))
	assert(env._light_sources[0]._reaction_dim < 1.0)
	env.contact_reaction(hit, impact, point, ground)
	assert(env._reaction_flash.enabled and env._reaction_flash.energy > 0.0)
	assert(env._reaction_flash.range_item_cull_mask == BattleEnvironment.ENVIRONMENT_LIGHT_MASK)
	assert(env._reaction_flash.global_position.is_equal_approx(point))
	assert(env._reaction_dust.emitting and env._reaction_dust.one_shot)
	assert(env._reaction_dust.global_position.is_equal_approx(ground))
	assert(env._wave_materials[0].get_shader_parameter("amplitude").length() > env._wave_amplitudes[0].length())
	assert(env._light_sources[0]._reaction_gust > 0.0)
	assert(env._fog_layers.any(func(fog: BattleEnvironmentFog) -> bool: return fog._dispersion_tween != null and fog._dispersion_tween.is_valid()))
	var ordinary := env._reaction_flash.energy
	env.contact_reaction(crit, impact, point, ground, true)
	assert(env._reaction_flash.energy > ordinary)
	assert(env._reaction_flash.color == impact.critical_color)
	env.contact_reaction({"block_absorbed": 2}, impact, point, ground)
	assert(env._reaction_flash.color == impact.block_color)
	env.set_camera_motion(Vector2(32, -10), 1.05)
	assert(env._reaction_flash.global_position.is_equal_approx(point))
	env.contact_reaction({"missed": true}, impact, point, ground)
	assert(not env._reaction_flash.enabled and env._reaction_dust == null)
	assert(env._reaction_strength < 1.0)
	env._reaction_tween.pause()
	env._reaction_tween.custom_step(config.recovery_seconds + 0.1)
	assert(is_zero_approx(env._reaction_strength) and is_equal_approx(env._reaction_dim, 1.0))
	assert(env._light_sources[0]._reaction_gust == 0.0)
	env.contact_reaction(crit, impact, point, ground)
	var old := env._reaction_tween
	env.reset_reactions()
	assert(not old.is_valid() and env._reaction_flash == null and env._reaction_dust == null)
	assert(env._wave_materials[0].get_shader_parameter("amplitude") == env._wave_amplitudes[0])
	assert(env._fog_layers.all(func(fog: BattleEnvironmentFog) -> bool: return is_zero_approx(fog._dispersion)))
	env.contact_reaction(hit, impact, point, ground)
	old = env._reaction_tween
	var alternate := BattleEnvironmentProfile.new()
	alternate.environment_id = "plain"
	alternate.background = env.profile.background
	env.set_profile(alternate)
	assert(not old.is_valid() and env._reaction_flash == null)
	env.begin_reaction(hit, impact)
	env.contact_reaction(hit, impact, point, ground)
	assert(env._reaction_tween == null)
	env.free()
	print("Arena reactions OK")
	quit()
