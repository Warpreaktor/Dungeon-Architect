extends SceneTree

const PERSONAL_ATTACKS := {
	"volcha": "volcha_wolf_lunge",
	"burolom": "burolom_control_pass",
	"petushan": "petushan_peck_while_hot",
	"luma": "luma_wandering_spark"
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for hero_id in PERSONAL_ATTACKS:
		var hero := HeroState.new(HeroCatalog.get_hero(hero_id))
		var personal: PersonalArmamentState = hero.personal_armament
		assert(personal != null and personal.definition != null)
		assert(hero.equipped_weapon_id.is_empty() and hero.equipped_shield_id.is_empty())
		assert(personal.set_upgrade_level("reinforcement", 2))
		var before := personal.to_snapshot()
		var ability_id: String = PERSONAL_ATTACKS[hero_id]
		var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		var actor := BattleParticipant.from_hero(hero)
		assert(ability != null and ability.requirements_met(actor))
		assert(AbilityCatalog.can_prepare(actor, ability_id))
		var enemy := BattleParticipant.from_monster(MonsterCatalog.get_monster("hunter"))
		enemy.health = 1000
		enemy.max_health = 1000
		enemy._base_max_health = 1000
		var context := BattleContext.new({"hero": actor, "enemy": enemy})
		var result: Dictionary = AbilityExecutor.execute(context, "hero", "enemy", ability_id)
		assert(result.success, str([hero_id, result]))
		assert(hero.personal_armament.to_snapshot() == before)
		assert(actor._hero_snapshot.personal_armament.to_snapshot() == before)
		assert(hero.take_damage(1) >= 0)
		assert(hero.personal_armament.to_snapshot() == before)
		assert(hero.copy_for_battle().personal_armament.to_snapshot() == before)
		var restored := HeroState.from_snapshot(hero.to_snapshot())
		assert(restored != null)
		assert(restored.personal_armament.to_snapshot() == before)
		assert(restored.equipped_weapon_id.is_empty())
		assert(not ItemCatalog.list_ids().has(personal.definition.armament_id))
		assert(not hero.unequip_item(personal.definition.armament_id))
		actor = BattleParticipant.from_hero(restored)
		assert(ability.requirements_met(actor))
		actor.change_energy(-actor.current_energy())
		assert(not ability.unavailable_reason(actor).is_empty())
		assert(actor._hero_snapshot.personal_armament.to_snapshot() == before)

	var legacy_definition := HeroCatalog.get_hero("volcha").duplicate() as HeroDefinition
	legacy_definition.personal_armament = null
	var hero := HeroState.new(legacy_definition)
	var actor := BattleParticipant.from_hero(hero)
	var generic := AbilityDefinition.new()
	generic.ability_id = "generic_weapon_attack"
	generic.display_name = "Обычная оружейная атака"
	generic.damage_source = AbilityDefinition.DamageSource.WEAPON
	var effect := AbilityEffectDefinition.new()
	generic.effects = [effect]
	assert(not generic.requirements_met(actor))
	assert(hero.equip_item(ItemCatalog.get_item("dagger")))
	actor = BattleParticipant.from_hero(hero)
	assert(generic.requirements_met(actor))
	print("DA-4.27.4: personal armaments survive combat, damage and loading; equipment rules preserved OK")
	quit()
