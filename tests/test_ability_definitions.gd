extends SceneTree

const FixedMonsterFixture = preload("res://tests/support/fixed_monster_fixture.gd")

## DA-4.03: проверка описаний без экрана боя и исполнения новых эффектов.
func _initialize() -> void:
	assert(AbilityCatalog.validate_catalog().is_empty())
	var strike: AbilityDefinition = AbilityCatalog.get_ability("basic_strike")
	assert(strike != null and strike.effects.size() == 1)
	assert(strike.category == AbilityDefinition.Category.ATTACK)
	assert(strike.target == AbilityDefinition.Target.ENEMY)
	assert(strike.display_name == "Удар")
	assert(AbilityCatalog.get_ability("not_registered") == null)

	var duplicate: Array[AbilityDefinition] = [strike, strike]
	assert(not AbilityCatalog.validate_definitions(duplicate).is_empty())
	var broken := AbilityDefinition.new()
	broken.ability_id = "broken"
	broken.display_name = "Пустой"
	assert(not broken.validation_error().is_empty())
	broken.effects.append(null)
	assert(not broken.validation_error().is_empty())
	var invalid: Array[AbilityDefinition] = [broken]
	assert(not AbilityCatalog.validate_definitions(invalid).is_empty())

	var wolf := HeroState.new(HeroCatalog.get_hero("varg"))
	assert(wolf.personal_armament != null)
	assert(not wolf.equip_item(ItemCatalog.get_item("dagger")))
	assert(wolf.equipped_weapon_id.is_empty())
	var rooster := HeroState.new(HeroCatalog.get_hero("petushan"))
	var hunter: MonsterDefinition = FixedMonsterFixture.definition("hunter")
	var battle: BattleState = BattleState.begin(hunter, wolf)
	var wolf_actor: BattleParticipant = battle.get_hero()
	assert(wolf_actor.personal_ability_ids.has("varg_wolf_lunge"))
	assert(not wolf_actor.personal_ability_ids.has("rooster_crush"))
	assert(AbilityCatalog.can_prepare(wolf_actor, "varg_wolf_lunge"))
	assert(not AbilityCatalog.can_prepare(wolf_actor, "rooster_crush"))
	assert(not AbilityCatalog.can_prepare(wolf_actor, "unknown"))
	assert(battle.get_enemy().personal_ability_ids.has("hunter_shot"))
	assert(AbilityCatalog.can_prepare(battle.get_enemy(), "hunter_shot"))
	var rooster_actor: BattleParticipant = BattleParticipant.from_hero(rooster)
	assert(AbilityCatalog.can_prepare(rooster_actor, "petushan_peck_while_hot"))
	assert(rooster.personal_armament != null)
	assert(not rooster.equip_item(ItemCatalog.get_item("sword")))
	assert(rooster.equipped_weapon_id.is_empty())
	rooster_actor = BattleParticipant.from_hero(rooster)
	assert(AbilityCatalog.can_prepare(rooster_actor, "petushan_peck_while_hot"))

	var base_abilities := AbilityCatalog.available_abilities(wolf_actor)
	wolf.learned_ability_ids.append("hunter_shot")
	var learned_actor: BattleParticipant = BattleParticipant.from_hero(wolf)
	assert(AbilityCatalog.can_prepare(learned_actor, "hunter_shot"))
	var available := AbilityCatalog.available_abilities(learned_actor)
	assert(available.size() == base_abilities.size() + 1)
	var learned_ids: Array[String] = []
	for ability in available:
		learned_ids.append(ability.ability_id)
	assert(learned_ids.count("hunter_shot") == 1)
	learned_actor.learned_ability_ids.append("unknown")
	learned_actor.learned_ability_ids.append("hunter_shot")
	var available_after := AbilityCatalog.available_abilities(learned_actor)
	assert(available_after.size() == learned_ids.size())
	for ability in available_after:
		assert(learned_ids.has(ability.ability_id))
	assert(not AbilityCatalog.can_prepare(learned_actor, "unknown"))
	assert(not rooster.learned_ability_ids.has("hunter_shot"))
	assert(not wolf.definition.personal_ability_ids.has("hunter_shot"))
	var other: BattleParticipant = BattleParticipant.from_hero(wolf)
	learned_actor.learned_ability_ids.clear()
	assert(other.learned_ability_ids.has("hunter_shot"))
	assert(wolf.learned_ability_ids.has("hunter_shot"))
	_test_equipment_requirements()
	quit()


func _test_equipment_requirements() -> void:
	var legacy_definition := HeroCatalog.get_hero("varg").duplicate() as HeroDefinition
	legacy_definition.personal_armament = null
	var hero := HeroState.new(legacy_definition)
	if not hero.equipped_weapon_id.is_empty():
		assert(hero.unequip_item(hero.equipped_weapon_id))
	var actor := BattleParticipant.from_hero(hero)
	var enemy := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4262
	var context := BattleContext.new({"hero": actor, "enemy": enemy}, rng)
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_equipment_requirement"
	ability.display_name = "Проверка экипировки"
	ability.damage_source = AbilityDefinition.DamageSource.WEAPON
	ability.resource_costs = {"energy": 1}
	var effect := AbilityEffectDefinition.new()
	effect.amount = 2
	ability.effects = [effect]
	var requirement := AbilityRequirementDefinition.new()
	requirement.kind = AbilityRequirementDefinition.Kind.WEAPON_TAGS
	requirement.weapon_tags = ["short", "melee", "one_handed"]
	ability.requirements = [requirement]
	actor.learned_ability_ids.append(ability.ability_id)
	assert(ability.validation_error().is_empty())
	assert(actor.free_hand_count() == 2)
	assert(not ability.requirements_met(actor))
	var hp := enemy.health
	var energy := actor.current_energy()
	var rng_before := rng.state
	var rejected := AbilityExecutor.execute_definition(context, "hero", "enemy", ability)
	assert(not rejected.success and rejected.events.is_empty())
	assert(enemy.health == hp and actor.current_energy() == energy and rng.state == rng_before)
	assert(hero.equip_item(ItemCatalog.get_item("sword")))
	actor.sync_consumable_from_hero(hero)
	assert(not ability.requirements_met(actor))
	assert(hero.equip_item(ItemCatalog.get_item("dagger")))
	actor.sync_consumable_from_hero(hero)
	assert(ability.requirements_met(actor) and ability.unavailable_reason(actor).is_empty())
	assert(actor.free_hand_count() == 1)
	assert(AbilityExecutor.execute_definition(context, "hero", "enemy", ability).success)
	assert(actor.current_energy() == energy - 1)
	var physical := AbilityExecutor.preview_damage(actor, ability, effect)
	ability.damage_source = AbilityDefinition.DamageSource.UNARMED
	ability.requirements.clear()
	assert(AbilityExecutor.preview_damage(actor, ability, effect) < physical)
	assert(ability.requirements_met(actor))
	ability.damage_source = AbilityDefinition.DamageSource.MAGIC
	ability.damage_delivery = AbilityDefinition.DamageDelivery.MAGIC
	var magic_damage := AbilityExecutor.preview_damage(actor, ability, effect)
	assert(magic_damage == effect.amount)
	var free_hand := AbilityRequirementDefinition.new()
	free_hand.kind = AbilityRequirementDefinition.Kind.FREE_HANDS_OR_WEAPON_TAGS
	free_hand.weapon_tags = ["magic_focus"]
	ability.requirements = [free_hand]
	assert(ability.requirements_met(actor))
	var shield := ItemCatalog.get_item("shield")
	hero.register_shield(shield)
	assert(hero.equip_item(shield))
	actor.sync_consumable_from_hero(hero)
	assert(actor.free_hand_count() == 0 and not ability.requirements_met(actor))
	assert(hero.unequip_item(shield.item_id))
	assert(hero.equip_item(ItemCatalog.get_item("greatsword")))
	actor.sync_consumable_from_hero(hero)
	assert(actor.free_hand_count() == 0 and not ability.requirements_met(actor))
	var weapon := ItemCatalog.get_item("greatsword")
	var old_traits := weapon.weapon_traits.duplicate()
	weapon.weapon_traits.append("magic_focus")
	assert(ability.requirements_met(actor))
	assert(AbilityExecutor.preview_damage(actor, ability, effect) == magic_damage)
	weapon.weapon_traits = old_traits
	assert(not ability.requirements_met(actor))
	var instance := ItemInstance.create("test:weapon", weapon)
	actor._hero_snapshot.item_instances[instance.instance_id] = instance
	actor._hero_snapshot.equipped_instance_ids["main_hand"] = instance.instance_id
	instance.durability = 0
	assert(not actor.has_serviceable_weapon())
	assert(actor.free_hand_count() == 0)
	assert(not ability.requirements_met(actor))
	ability.damage_source = AbilityDefinition.DamageSource.WEAPON
	ability.damage_delivery = AbilityDefinition.DamageDelivery.MELEE
	requirement.weapon_tags = ["heavy_melee", "two_handed"]
	ability.requirements = [requirement]
	assert(not ability.requirements_met(actor))
	instance.durability = ItemDurabilityService.maximum(weapon, instance)
	assert(ability.requirements_met(actor))
	actor.equipped_shield_id = "shield"
	assert(not ability.requirements_met(actor))
	actor.equipped_shield_id = ""
	assert(ability.requirements_met(actor))
	free_hand.kind = AbilityRequirementDefinition.Kind.FREE_HANDS
	free_hand.minimum_free_hands = 2
	assert(not free_hand.is_met(actor))
	assert(hero.unequip_item("greatsword"))
	actor.sync_consumable_from_hero(hero)
	assert(free_hand.is_met(actor))
	assert(not ability.requirements_met(actor))
	free_hand.minimum_free_hands = 0
	assert(not free_hand.validation_error().is_empty())
	requirement.weapon_tags.clear()
	assert(not ability.validation_error().is_empty())
	print("Equipment requirements and damage sources passed")
