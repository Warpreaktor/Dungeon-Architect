extends SceneTree

const PERSONAL_ATTACKS := {
	"varg": "varg_wolf_lunge",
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
		assert(hero.equipped_accessories.is_empty() and hero.equipped_instance_ids.is_empty())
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
		var restored := HeroState.from_snapshot(JSON.parse_string(JSON.stringify(hero.to_snapshot())))
		assert(restored != null)
		assert(restored.personal_armament.to_snapshot() == before)
		assert(restored.equipped_instance_ids.is_empty())
		assert(not ItemCatalog.list_ids().has(personal.definition.armament_id))
		assert(not hero.has_method("equip_weapon") and not hero.has_method("equip_shield"))
		assert(not hero.has_method("equip_item") and not hero.has_method("unequip_item"))
		actor = BattleParticipant.from_hero(restored)
		assert(ability.requirements_met(actor))
		actor.change_energy(-actor.current_energy())
		assert(actor._hero_snapshot.personal_armament.to_snapshot() == before)

	print("Personal armament permanence: combat, damage, snapshots and independent state OK")
	quit()
