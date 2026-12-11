extends SceneTree

const STARTER_ATTACKS := {
	"volcha": "volcha_wolf_lunge",
	"burolom": "burolom_control_pass",
	"petushan": "petushan_peck_while_hot",
	"luma": "luma_wandering_spark"
}

const PERSONAL_IDS := {
	"volcha": "varg_dual_daggers",
	"burolom": "burolom_personal_drill",
	"petushan": "greb_crimson_spur",
	"luma": "luma_midnight_heart"
}


func _initialize() -> void:
	call_deferred("_verify")


func _target() -> BattleParticipant:
	var target := BattleParticipant.from_monster(MonsterCatalog.get_monster("hunter"))
	target.health = 1000
	target.max_health = 1000
	target._base_max_health = 1000
	target.base_dodge_percent = 0
	target.agility = 0
	return target


func _verify() -> void:
	for hero_id in STARTER_ATTACKS:
		var definition: HeroDefinition = HeroCatalog.get_hero(hero_id)
		var personal: PersonalArmamentDefinition = definition.personal_armament
		var ability_id: String = STARTER_ATTACKS[hero_id]
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		assert(personal != null and personal.armament_id == PERSONAL_IDS[hero_id])
		assert(personal.icon != null and personal.combat_icon != null)
		assert(ability != null and ability.requirements.is_empty())
		assert(definition.combat_visual_profile != null)
		assert(DescriptionTemplate.unresolved_tokens(ability.get_description()).is_empty())
		for personal_id in definition.personal_ability_ids:
			var owned: AbilityDefinition = AbilityCatalog.get_ability(personal_id)
			assert(owned != null)
			assert(owned.requirements.is_empty(), personal_id)
		var hero := HeroState.new(definition)
		hero.energy = 0
		assert(hero.equipped_weapon_id.is_empty() and hero.equipped_shield_id.is_empty())
		for item_id in ["dagger", "warhammer", "burolom_drill", "shield"]:
			assert(not hero.equip_item(ItemCatalog.get_item(item_id)))
		var actor := BattleParticipant.from_hero(hero)
		assert(ability.requirements_met(actor) and AbilityCatalog.can_prepare(actor, ability_id))
		var enemy := _target()
		var energy_before: int = actor.current_energy()
		var expected: int = AbilityExecutor.preview_damage(actor, ability, ability.effects[0], enemy)
		var result: Dictionary = AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": enemy}), "hero", "enemy", ability_id)
		assert(result.success, str([hero_id, result]))
		assert(actor.current_energy() == energy_before)
		var hits: Array = result.events.filter(func(event: Dictionary) -> bool:
			return event.get("type") == "attack")
		assert(hits.size() == 1)
		assert(int(hits[0].get("raw_damage", -1)) == expected)
		assert(str(hits[0].get("personal_armament_id", "")) == personal.armament_id)
		assert(not result.events.any(func(event: Dictionary) -> bool:
			return event.get("type") == "weapon_wear"))
		assert(hero.personal_armament.definition.armament_id == personal.armament_id)
		assert(hero.equipped_weapon_id.is_empty())
		if hero_id == "luma":
			assert(ability.damage_delivery == AbilityDefinition.DamageDelivery.MAGIC)
			assert(ability.damage_source == AbilityDefinition.DamageSource.MAGIC)
			assert(ability.uses_personal_magic_bonus)
			assert(definition.combat_visual_profile.resolve_beam_visual(ability_id) != null)
			assert(definition.combat_visual_profile.resolve_beam_visual(ability_id).applies_to(ability))
			assert(ability.effects[1].status_modifier < 0 and ability.effects[1].requires_hit)
		else:
			assert(ability.is_personal_armament_action(actor))
			assert(definition.combat_visual_profile.ability_poses.has(ability_id))
			var pose: CombatVisualPoseSet = definition.combat_visual_profile.ability_poses[ability_id]
			assert(pose.wind_up != null and pose.strike != null)
			assert(definition.combat_visual_profile.resolve_pose(&"wind_up", ability_id) != null)
			assert(definition.combat_visual_profile.resolve_pose(&"strike", ability_id) != null)
		if hero_id == "volcha":
			assert(ability.effects[0].armor_pierce_fraction > 0.0)
		if hero_id == "petushan":
			assert(ability.effects[0].target_health_below_percent > 0)
			assert(ability.effects[0].vs_low_health_multiplier > 1.0)
		if hero_id == "burolom":
			assert(ability.effects[0].vs_protected_multiplier > 1.0)

	var attacker := BattleParticipant.from_monster(MonsterCatalog.get_monster("hunter"))
	var hero_target := BattleParticipant.from_hero(HeroState.new(HeroCatalog.get_hero("burolom")))
	var hp_before: int = hero_target.health
	var personal_snapshot: Dictionary = hero_target._hero_snapshot.personal_armament.to_snapshot()
	var equipment_only := AbilityEffectDefinition.new()
	equipment_only.kind = AbilityEffectDefinition.Kind.DAMAGE
	equipment_only.equipment_damage_only = true
	var event: Dictionary = AbilityExecutor.apply_damage(attacker, hero_target, 10, "hunter_shot", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false, equipment_only)
	assert(event.get("type") == "attack")
	assert(int(event.get("hp_damage", -1)) == 0)
	assert(hero_target.health == hp_before)
	assert(hero_target._hero_snapshot.personal_armament.to_snapshot() == personal_snapshot)
	print("DA-4.27.12: personal attacks, visual poses, sources, effects and equipment wear OK")
	quit()
