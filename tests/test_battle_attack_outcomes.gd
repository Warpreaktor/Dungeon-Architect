extends SceneTree

const UnlockedHeroFixture = preload("res://tests/support/unlocked_hero_fixture.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_avoided_block_metadata()
	_check_real_multi_hit()
	quit()


func _check_avoided_block_metadata() -> void:
	var attacker := BattleParticipant.new()
	var target := BattleParticipant.new()
	attacker.health = 100
	target.health = 100
	target.max_health = 100
	target.prepare_block(3)
	var blocked: Dictionary = AbilityExecutor.apply_damage(attacker, target, 2, "basic_strike")
	assert(blocked.block_absorbed > 0)
	target.base_dodge_percent = 100
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var avoided: Dictionary = AbilityExecutor.apply_damage(attacker, target, 2, "basic_strike", rng)
	assert(avoided.dodged and avoided.block_absorbed == 0 and avoided.armor_absorbed == 0 and not avoided.armor_contact)


func _check_real_multi_hit() -> void:
	var source := HeroState.new(UnlockedHeroFixture.definition("varg"))
	var battle := BattleState.begin(MonsterCatalog.get_monster("skeleton"), source)
	var actor: BattleParticipant = battle.get_hero()
	var target: BattleParticipant = battle.get_enemy()
	actor.accuracy_bonus = BattleMath.PERCENT_SCALE
	actor.resource_amounts["energy"] = actor.max_energy
	target.health = 1000
	target.max_health = 1000
	battle.rng.seed = 42
	var ability: AbilityDefinition = AbilityCatalog.get_ability("varg_broken_rhythm")
	var result: Dictionary = battle.execute_definition("hero", "enemy", ability)
	assert(result.success)
	var hits: Array[Dictionary] = []
	for event in result.events:
		if event.get("type") == "attack":
			hits.append(event)
	assert(hits.size() == ability.effects[0].hit_count)
	for i in range(hits.size()):
		assert(hits[i].hit_index == i and hits[i].hit_count == hits.size())
