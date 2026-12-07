extends SceneTree

const ID := "skeleton_grave_stare"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())
	var effect := ability.effects[0]
	assert(effect.rolls_status_hit and is_equal_approx(effect.accuracy_multiplier, 0.8))
	assert(effect.effective_status_modifier() == -5 and ability.resource_cost("energy") == 0)
	var enemy := BattleParticipant.new()
	enemy.participant_id = "enemy"
	enemy.team_id = "enemies"
	enemy.health = 100
	enemy.max_health = 100
	enemy.personal_ability_ids = [ID]
	enemy.accuracy_bonus = 200
	var hero := BattleParticipant.new()
	hero.participant_id = "hero"
	hero.team_id = "heroes"
	hero.health = 100
	hero.max_health = 100
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var context := BattleContext.new({"enemy": enemy, "hero": hero}, rng)
	var before := hero.accuracy_percent()
	var outcome := AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(outcome.success and outcome.events[0].type == "status_attempt" and not outcome.events[0].dodged)
	assert(hero.accuracy_percent() == before - 5 and hero.health == 100)
	outcome = AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(outcome.success and hero.accuracy_percent() == before - 5)
	hero.remove_status(effect.status_id)
	enemy.accuracy_bonus = -1000
	outcome = AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(outcome.success and outcome.events[0].dodged and hero.accuracy_percent() == before)
	print("Grave stare: accuracy multiplier, status, refresh, miss, no damage OK")
	quit()
