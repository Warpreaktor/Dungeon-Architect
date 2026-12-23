extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _fighter(id: String, team: String) -> BattleParticipant:
	var actor := BattleParticipant.new()
	actor.participant_id = id
	actor.team_id = team
	actor.max_health = 1000
	actor.health = 1000
	return actor


func _run() -> void:
	var definition := MonsterCatalog.get_monster("lost_spirit")
	var ability := AbilityCatalog.get_ability("lost_spirit_dispersion")
	assert(ability != null and ability.validation_error().is_empty())
	assert(definition.personal_ability_ids.has(ability.ability_id))
	assert(ability.target == AbilityDefinition.Target.SELF)
	assert(ability.category == AbilityDefinition.Category.DEFENSE)
	var effect: AbilityEffectDefinition = ability.effects[0]
	assert(effect.battle_only and effect.status_clock == AbilityEffectDefinition.Clock.ROUND)
	assert(effect.duration_ticks == 3 and not effect.rolls_status_hit)
	var spirit := _fighter("enemy", "enemies")
	var hero := _fighter("hero", "heroes")
	spirit.personal_ability_ids = [ability.ability_id]
	var context := BattleContext.new({"enemy": spirit, "hero": hero}, RandomNumberGenerator.new(), 1)
	context.round_number = 1
	assert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability) == ["enemy"])
	var result := AbilityExecutor.execute(context, "enemy", "enemy", ability.ability_id)
	assert(result.success and spirit.statuses.has(effect.status_id))
	for line in BattleStatusRules.incoming_damage_description(effect.incoming_physical_damage_multiplier, effect.incoming_magic_damage_multiplier):
		assert(ability.get_mechanics_description().contains(line))
		assert(BattleStatusRules.describe(spirit.statuses[effect.status_id]).contains(line))
	assert(not ability.get_description().contains("{"))
	assert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability).is_empty())
	var expected := {AbilityDefinition.DamageDelivery.MELEE: 10, AbilityDefinition.DamageDelivery.RANGED: 10, AbilityDefinition.DamageDelivery.MAGIC: 25}
	for delivery in expected:
		var hit := AbilityExecutor.apply_damage(hero, spirit, 20, "", null, 0.0, 0, delivery, false)
		assert(int(hit.damage) == expected[delivery])
		assert(int(hit.blocked) == 0)
		assert(spirit.statuses.has(effect.status_id))
		assert(int(spirit.statuses[effect.status_id].ticks) == 3)
	spirit.block_armor = 4
	var blocked := AbilityExecutor.apply_damage(hero, spirit, 20, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	assert(blocked.damage == 6 and blocked.block_absorbed == 4)
	assert(spirit.advance_status_clock(AbilityEffectDefinition.Clock.ROUND, 1).is_empty())
	for round_number in [2, 3]:
		assert(spirit.advance_status_clock(AbilityEffectDefinition.Clock.ROUND, round_number).is_empty())
		assert(int(spirit.statuses[effect.status_id].ticks) == 4 - round_number)
	assert(spirit.advance_status_clock(AbilityEffectDefinition.Clock.ROUND, 4).has(effect.status_id))
	assert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability) == ["enemy"])
	assert(AbilityExecutor.apply_damage(hero, spirit, 20, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false).damage == 20)
	assert(is_equal_approx(BattleStatusRules.incoming_damage_multiplier({}, 999), 1.0))
	var profile: CombatVisualProfile = definition.combat_visual_profile
	var status_pose := profile.resolve_status_pose({effect.status_id: true})
	assert(status_pose != null and status_pose.rig_scene != null and status_pose.pose_shader != null)
	assert(status_pose.rig_canvas_size == profile.idle_rig_canvas_size)
	assert(profile.resolve_pose(&"wind_up", ability.ability_id).rig_scene != null)
	assert(profile.resolve_pose(&"strike", ability.ability_id).pose_shader != null)
	var rig := status_pose.rig_scene.instantiate()
	root.add_child(rig)
	assert(rig.get_node("Skeleton2D") is Skeleton2D)
	assert(rig.get_node("AnimationPlayer").has_animation(status_pose.rig_animation))
	rig.queue_free()
	await process_frame
	print("Lost Spirit dispersion passed")
	quit()
