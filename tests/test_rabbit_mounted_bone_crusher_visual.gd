extends SceneTree


func _initialize() -> void:
	var boss: MonsterDefinition = MonsterCatalog.get_monster("rabbit_symbiont")
	assert(boss != null and boss.battle_bond != null)
	var ability_id: String = boss.battle_bond.mounted_attack_ability_id
	assert(ability_id == "rabbit_cadaver_bone_crusher")
	var mounted: CombatVisualProfile = boss.combat_visual_profile
	var solo: CombatVisualProfile = MonsterCatalog.get_monster(boss.battle_bond.companion_monster_id).combat_visual_profile
	for phase in [&"wind_up", &"strike"]:
		var mounted_pose: CombatVisualPose = mounted.resolve_pose(phase, ability_id)
		var solo_pose: CombatVisualPose = solo.resolve_pose(phase, boss.battle_bond.solo_attack_ability_id)
		assert(mounted_pose != null and mounted_pose.texture != null and mounted_pose != mounted.idle)
		assert(solo_pose != null and solo_pose.texture != null and solo_pose != solo.idle)
		assert(mounted_pose.texture != solo_pose.texture)
	print("Rabbit mounted bone crusher visuals OK")
	quit()
