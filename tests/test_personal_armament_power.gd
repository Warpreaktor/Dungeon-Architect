extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _hero_with_armament(hero_id: String, definition: PersonalArmamentDefinition) -> HeroState:
	var hero_definition: HeroDefinition = HeroCatalog.get_hero(hero_id).duplicate() as HeroDefinition
	hero_definition.personal_armament = definition
	return HeroState.new(hero_definition)


func _effect(multiplier: float = 1.0) -> AbilityEffectDefinition:
	var effect := AbilityEffectDefinition.new()
	effect.kind = AbilityEffectDefinition.Kind.DAMAGE
	effect.damage_multiplier = multiplier
	effect.amount = 0
	return effect


func _ability(id: String, delivery: int, source: int, effect: AbilityEffectDefinition) -> AbilityDefinition:
	var ability := AbilityDefinition.new()
	ability.ability_id = id
	ability.display_name = id
	ability.damage_delivery = delivery
	ability.damage_source = source
	ability.effects = [effect]
	return ability


func _run() -> void:
	var blade := PersonalArmamentComponentDefinition.new()
	blade.component_id = "sharpening"
	blade.slot_id = "edge"
	blade.physical_damage = 3
	blade.magical_damage = 2
	var upgrade := PersonalArmamentUpgradeDefinition.new()
	upgrade.upgrade_id = "mastery"
	upgrade.display_name = "Mastery"
	for index in range(5):
		var tier := PersonalArmamentUpgradeLevelDefinition.new()
		tier.physical_damage = 2
		tier.magical_damage = 1
		upgrade.levels.append(tier)
	var armament := PersonalArmamentDefinition.new()
	armament.armament_id = "weapon_fixture"
	armament.physical_source = PersonalArmamentDefinition.PhysicalSource.MELEE
	armament.physical_damage = 5
	armament.magical_damage = 4
	armament.component_slots = PackedStringArray(["edge"])
	armament.allowed_components = [blade]
	armament.allowed_upgrades = [upgrade]

	var hero := _hero_with_armament("varg", armament)
	var base_actor := BattleParticipant.from_hero(hero)
	var physical := _ability("physical_attack_fixture", AbilityDefinition.DamageDelivery.MELEE, AbilityDefinition.DamageSource.WEAPON, _effect(1.0))
	assert(physical.is_personal_armament_action(base_actor))
	assert(physical.requirements_met(base_actor))
	var baseline: int = AbilityExecutor.preview_damage(base_actor, physical, physical.effects[0])
	var expected_baseline: int = floori(BattleMath.melee_power(5, 0, base_actor.effective_strength()))
	assert(baseline == expected_baseline)
	assert(hero.personal_armament.damage() == 5)
	assert(CharacterStats.hero_values(hero)["melee_power"] == BattleMath.melee_power(5, 0, hero.effective_strength()))
	assert(base_actor.personal_armament_damage() == 5)
	assert(hero.personal_armament.install_component("edge", "sharpening"))
	assert(hero.personal_armament.set_upgrade_level("mastery", 2))
	assert(not hero.personal_armament.set_upgrade_level("mastery", 6))
	var invalid_upgrade_snapshot: Dictionary = hero.personal_armament.to_snapshot()
	invalid_upgrade_snapshot["upgrade_levels"]["mastery"] = 6
	var rejected := PersonalArmamentState.new(armament)
	assert(not rejected.restore_snapshot(invalid_upgrade_snapshot))
	var actor := BattleParticipant.from_hero(hero)
	var combined: int = 5 + 3 + 2 * 2
	assert(actor.personal_armament_damage() == combined)
	assert(hero.personal_armament.damage() == combined)
	assert(CharacterStats.hero_values(hero)["melee_power"] == BattleMath.melee_power(combined, 0, hero.effective_strength()))
	assert(CharacterStats.participant_values(actor)["melee_power"] == BattleMath.melee_power(combined, 0, actor.effective_strength()))
	assert(actor.melee_attack_value() == CharacterStats.hero_values(hero)["melee_power"])
	assert(actor.ranged_attack_value() == CharacterStats.hero_values(hero)["ranged_power"])
	var expected: int = floori(BattleMath.melee_power(combined, 0, actor.effective_strength()))
	assert(AbilityExecutor.preview_damage(actor, physical, physical.effects[0]) == expected)
	var legacy := _ability("legacy_physical_fixture", AbilityDefinition.DamageDelivery.MELEE, AbilityDefinition.DamageSource.LEGACY, _effect())
	assert(legacy.is_personal_armament_action(actor))
	assert(AbilityExecutor.preview_damage(actor, legacy, legacy.effects[0]) == expected)
	var half := _ability("half_fixture", AbilityDefinition.DamageDelivery.MELEE, AbilityDefinition.DamageSource.WEAPON, _effect(0.5))
	assert(AbilityExecutor.preview_damage(actor, half, half.effects[0]) == floori(float(expected) * 0.5))
	assert(AbilityExecutor.preview_damage(base_actor, physical, physical.effects[0]) == baseline)
	var body := _ability("body_fixture", AbilityDefinition.DamageDelivery.MELEE, AbilityDefinition.DamageSource.UNARMED, _effect())
	assert(AbilityExecutor.preview_damage(actor, body, body.effects[0]) == floori(BattleMath.melee_power(0, 0, actor.effective_strength())))
	var ordinary: AbilityDefinition = AbilityCatalog.get_ability("varg_wolf_lunge")
	assert(ordinary != null and ordinary.damage_source == AbilityDefinition.DamageSource.WEAPON)
	assert(AbilityExecutor.preview_damage(actor, ordinary, ordinary.effects[0]) > AbilityExecutor.preview_damage(base_actor, ordinary, ordinary.effects[0]))
	var paid: AbilityDefinition = AbilityCatalog.get_ability("varg_strike_and_rebound")
	assert(paid != null)
	if paid.damage_source == AbilityDefinition.DamageSource.WEAPON:
		var effect: AbilityEffectDefinition = paid.effects[0]
		assert(AbilityExecutor.preview_damage(actor, paid, effect) >= AbilityExecutor.preview_damage(base_actor, paid, effect))

	var ranged_armament := armament.duplicate(true) as PersonalArmamentDefinition
	ranged_armament.armament_id = "ranged_fixture"
	ranged_armament.physical_source = PersonalArmamentDefinition.PhysicalSource.RANGED
	var ranged_hero := _hero_with_armament("varg", ranged_armament)
	var ranger := BattleParticipant.from_hero(ranged_hero)
	var ranged := _ability("ranged_fixture", AbilityDefinition.DamageDelivery.RANGED, AbilityDefinition.DamageSource.WEAPON, _effect())
	assert(not physical.requirements_met(ranger))
	assert(ranged.requirements_met(ranger))
	assert(AbilityExecutor.preview_damage(ranger, ranged, ranged.effects[0]) == floori(BattleMath.ranged_power(5, 0, ranger.effective_agility())))

	var luma := _hero_with_armament("luma", armament)
	assert(luma.personal_armament.install_component("edge", "sharpening"))
	assert(luma.personal_armament.set_upgrade_level("mastery", 2))
	var caster := BattleParticipant.from_hero(luma)
	var magical := _ability("magic_fixture", AbilityDefinition.DamageDelivery.MAGIC, AbilityDefinition.DamageSource.MAGIC, _effect())
	var magic_base := AbilityExecutor.preview_damage(caster, magical, magical.effects[0])
	assert(magic_base == 0)
	magical.uses_personal_magic_bonus = true
	var magic_bonus: int = 4 + 2 + 2
	assert(AbilityExecutor.preview_damage(caster, magical, magical.effects[0]) == magic_bonus)
	armament.physical_damage = 99
	assert(AbilityExecutor.preview_damage(caster, magical, magical.effects[0]) == magic_bonus)
	magical.uses_personal_magic_bonus = false
	assert(AbilityExecutor.preview_damage(caster, magical, magical.effects[0]) == magic_base)
	var real_spark: AbilityDefinition = AbilityCatalog.get_ability("luma_wandering_spark")
	assert(real_spark != null and real_spark.uses_personal_magic_bonus)
	var original_spark: int = AbilityExecutor.preview_damage(BattleParticipant.from_hero(HeroState.new(HeroCatalog.get_hero("luma"))), real_spark, real_spark.effects[0])
	var boosted_spark: int = AbilityExecutor.preview_damage(caster, real_spark, real_spark.effects[0])
	assert(boosted_spark >= original_spark)
	assert(AbilityCatalog.get_ability("luma_star_spear").uses_personal_magic_bonus)
	var saved_state := PersonalArmamentState.new(armament)
	assert(saved_state.restore_snapshot(luma.personal_armament.to_snapshot()))
	assert(saved_state.upgrade_levels == luma.personal_armament.upgrade_levels)
	assert(saved_state.installed_components == luma.personal_armament.installed_components)
	print("DA-4.27.7: physical, ranged, magical and bodily sources, upgrades and shared formula OK")
	quit()
