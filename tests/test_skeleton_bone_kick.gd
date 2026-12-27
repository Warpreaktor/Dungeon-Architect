extends SceneTree

const ID := "skeleton_bone_kick"

func _initialize() -> void:
	call_deferred("_run")

func _fighter(id: String, team: String) -> BattleParticipant:
	var actor := BattleParticipant.new()
	actor.participant_id = id
	actor.team_id = team
	actor.max_health = 100
	actor.health = 100
	actor.max_energy = 5
	actor.resource_amounts["energy"] = 3
	actor.accuracy_bonus = 100
	actor.personal_ability_ids = [ID]
	return actor

func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())
	assert(ability.effects.size() == 1 and ability.effects[0].kind == AbilityEffectDefinition.Kind.ENERGY_STRIKE)
	var loss_range := ability.effects[0].effective_base_damage_range()
	assert(loss_range.minimum > 0 and ability.resource_cost("energy") == 0)
	var enemy := _fighter("enemy", "enemies")
	var hero := _fighter("hero", "heroes")
	var other := _fighter("hero_2", "heroes")
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var context := BattleContext.new({"enemy": enemy, "hero": hero, "hero_2": other}, rng)
	var result := AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(result.success and enemy.current_energy() == 3)
	var energy_after := hero.current_energy()
	assert(hero.health == 100 and hero.statuses.is_empty() and other.current_energy() == 3)
	var hit: Dictionary = result.events[0]
	assert(hit.type == "attack" and hit.energy_loss >= loss_range.minimum and hit.energy_loss <= loss_range.maximum and hit.energy_after == energy_after and energy_after == 3 - hit.energy_loss and hit.hp_damage == 0)
	assert(not hit.has("armor_wear") and not hit.has("shield_wear"))
	assert(BattleFigureAnimator.receives_hurt(hit))
	hero.block_armor = 5
	result = AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(result.success and hero.current_energy() == energy_after and hero.block_armor == 5)
	assert(result.events[0].energy_strike_blocked and BattleImpactProfile.is_block(result.events[0]))
	hero.block_armor = 0
	enemy.accuracy_bonus = -100
	hero.base_dodge_percent = 100
	result = AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(result.success and result.events[0].dodged and hero.current_energy() == energy_after)
	enemy.accuracy_bonus = 100
	hero.base_dodge_percent = 0
	hero.change_energy(-hero.current_energy())
	result = AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(result.success and hero.current_energy() == 0 and result.events[0].energy_loss == 0)
	assert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability) == ["hero_2"])
	other.energy_enabled = false
	result = AbilityExecutor.execute(context, "enemy", "hero_2", ID)
	assert(result.success and result.events[0].energy_loss == 0 and other.health == 100)
	assert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability).is_empty())
	print("Bone kick: energy loss, block, miss, zero, AI, no HP damage or transfer OK")
	quit()
