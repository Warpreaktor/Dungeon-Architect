extends SceneTree


func _initialize() -> void:
	for monster_id in ["skeleton", "fallen_hero"]:
		var definition := MonsterCatalog.get_monster(monster_id)
		var armament := definition.personal_armament
		assert(armament != null and armament.physical_source == PersonalArmamentDefinition.PhysicalSource.MELEE)
		for seed_value in range(48):
			var state := BattleState.begin(definition, null, seed_value)
			var actor := state.get_enemy()
			var other := state.add_support_enemy(definition)
			assert(actor.personal_armament_state().definition == armament)
			assert(other.personal_armament_state().definition == armament)
			assert(actor.personal_armament_state() != other.personal_armament_state())
			var basic := AbilityCatalog.get_ability(definition.basic_ability_id)
			assert(basic.is_personal_armament_action(actor) and basic.requirements_met(actor))
			assert(AbilityCatalog.can_prepare(actor, basic.ability_id))
			for effect in basic.effects:
				if effect.kind == AbilityEffectDefinition.Kind.DAMAGE:
					assert(AbilityExecutor.preview_damage(actor, basic, effect) == AbilityExecutor.preview_damage(other, basic, effect))
			assert(actor._equipment.durability_instances().is_empty())
			for card in AbilityCatalog.known_ability_ids(actor):
				assert(definition.personal_ability_ids.has(card))
	print("Monster personal weapons: fixed definitions, independent state and no inventory weapon draws OK")
	quit()
