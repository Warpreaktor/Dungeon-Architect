extends SceneTree

const ID := "otherworldly_wail"


func _initialize() -> void:
	call_deferred("_run")


func _fighter(id: String, team: String) -> BattleParticipant:
	var fighter := BattleParticipant.new()
	fighter.participant_id = id
	fighter.team_id = team
	fighter.max_health = 100
	fighter.health = 100
	fighter.strength = 10
	fighter.personal_ability_ids = [ID, "basic_strike", "guard"]
	return fighter


func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())
	var effect := ability.effects[0]
	assert(ability.affects_all_enemies and effect.randomizes_target and effect.duration_ticks == 2)
	var spirit := _fighter("spirit", "enemies")
	var ally := _fighter("ally", "enemies")
	var first := _fighter("hero", "heroes")
	var second := _fighter("hero_2", "heroes")
	var dead := _fighter("dead", "heroes")
	dead.health = 0
	var hidden := _fighter("hidden", "heroes")
	hidden.is_targetable = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var context := BattleContext.new({"spirit": spirit, "ally": ally, "hero": first, "hero_2": second, "dead": dead, "hidden": hidden}, rng, 1)
	spirit.accuracy_bonus = 1000
	spirit.block_armor = 5
	spirit.block_attack_bonus_percent = 25
	first.block_armor = 8
	second.block_armor = 8
	var result := AbilityExecutor.execute(context, "spirit", "hero", ID)
	assert(result.success)
	var attempts: Array = result.events.filter(func(event: Dictionary) -> bool: return event.type == "status_attempt")
	assert(attempts.size() == 2 and attempts[0].target_id == "hero" and attempts[1].target_id == "hero_2")
	for target in [first, second]:
		assert(target.statuses.has("chaos") and target.statuses.chaos.ticks == effect.duration_ticks)
		assert(target.health == target.max_health and target.block_armor == 8)
	assert(ally.statuses.is_empty() and dead.statuses.is_empty() and hidden.statuses.is_empty())
	assert(spirit.block_armor == 5 and spirit.block_attack_bonus_percent == 25)
	assert(not result.events.any(func(event: Dictionary) -> bool: return event.type in ["attack", "weapon_wear", "resource_spent"]))
	spirit.accuracy_bonus = 0
	first.base_dodge_percent = 100
	second.base_dodge_percent = 0
	first.remove_status("chaos")
	second.remove_status("chaos")
	assert(AbilityExecutor.status_dodge_chance(spirit, first, ability, effect) == 100)
	assert(AbilityExecutor.status_dodge_chance(spirit, second, ability, effect) == clampi(100 + second.dodge_percent() - (spirit.accuracy_percent() + 100) - effect.accuracy_offset_percent, 0, 100))
	var seen_misses: Dictionary = {}
	var replay_rng := RandomNumberGenerator.new()
	replay_rng.state = rng.state
	for target in [first, second]:
		var chance := AbilityExecutor.status_dodge_chance(spirit, target, ability, effect)
		var missed: bool = chance > 0 and replay_rng.randf() < float(chance) / BattleMath.PERCENT_SCALE
		seen_misses[target.participant_id] = missed
	result = AbilityExecutor.execute(context, "spirit", "hero", ID)
	attempts = result.events.filter(func(event: Dictionary) -> bool: return event.type == "status_attempt")
	assert(attempts.size() == 2 and rng.state == replay_rng.state)
	for attempt in attempts:
		assert(attempt.dodged == seen_misses[attempt.target_id])
		assert(context.get_participant(attempt.target_id).statuses.has("chaos") == (not attempt.dodged))
	spirit.accuracy_bonus = 1000
	first.apply_status(effect, 1, "spirit")
	var strike := AbilityCatalog.get_ability("basic_strike")
	var support := AbilityDefinition.new()
	support.target = AbilityDefinition.Target.FRIENDLY
	var seen: Dictionary = {}
	var seen_support: Dictionary = {}
	for seed_value in range(80):
		rng.seed = seed_value
		var chosen := context.resolve_action_target_id("hero", "spirit", strike)
		assert(chosen in ["spirit", "ally"])
		seen[chosen] = true
		chosen = context.resolve_action_target_id("hero", "hero_2", support)
		assert(chosen in ["hero", "hero_2"])
		seen_support[chosen] = true
	assert(seen.size() == 2 and seen_support.size() == 2)
	var before := rng.state
	assert(context.resolve_action_target_id("hero", "hero", AbilityCatalog.get_ability("guard")) == "hero")
	assert(context.resolve_action_target_id("hero", "spirit", ability) == "spirit")
	ally.health = 0
	assert(context.resolve_action_target_id("hero", "spirit", strike) == "spirit" and rng.state == before)
	# Refresh and expire after the target's next two turns, not at application.
	first.advance_status_clock(AbilityEffectDefinition.Clock.OWNER_PHASE, 1)
	assert(first.statuses.chaos.ticks == 2)
	first.advance_status_clock(AbilityEffectDefinition.Clock.OWNER_PHASE, 2)
	assert(first.statuses.chaos.ticks == 1)
	first.apply_status(effect, 3, "spirit")
	assert(first.statuses.chaos.ticks == 2 and first.statuses.chaos.stacks == 1)
	first.advance_status_clock(AbilityEffectDefinition.Clock.OWNER_PHASE, 4)
	assert(first.statuses.chaos.ticks == 1)
	first.advance_status_clock(AbilityEffectDefinition.Clock.OWNER_PHASE, 5)
	assert(not first.statuses.has("chaos"))
	# Actual execution: choose a different target through the seeded battle RNG once.
	ally.health = ally.max_health
	spirit.apply_status(effect, 1, "hero")
	first.base_dodge_percent = 0
	first.block_armor = 0
	second.block_armor = 0
	spirit.personal_ability_ids = ["basic_strike", ID, "guard"]
	var actual: Dictionary = {}
	for seed_value in range(80):
		rng.seed = seed_value
		first.health = first.max_health
		second.health = second.max_health
		var action := AbilityExecutor.execute(context, "spirit", "hero", "basic_strike")
		assert(action.success and action.target_id in ["hero", "hero_2"])
		var hits: Array = action.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
		assert(hits.size() == 1 and hits[0].target_id == action.target_id)
		actual[action.target_id] = true
	assert(actual.size() == 2)
	print("Otherworldly wail: area, chaos, targeting, refresh and expiry OK")
	quit()
