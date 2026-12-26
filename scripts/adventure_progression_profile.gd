class_name AdventureProgressionProfile
extends Resource

@export var tiers: Array[AdventureProgressionTier] = []
@export_range(1, 1000000, 1, "or_greater") var boss_interval: int = 3
@export_range(1, 100, 1, "or_greater") var trap_initial_types: int = 1
@export_range(1, 100, 1, "or_greater") var trap_unlock_interval: int = 1
@export var trap_reference: DungeonHeroForecastProfile


func is_valid() -> bool:
	if tiers.is_empty() or trap_initial_types < 1 or trap_unlock_interval < 1 or boss_interval < 1 or tiers[0] == null or tiers[0].first_raid != 1:
		return false
	if trap_reference != null and not trap_reference.is_valid():
		return false
	var seen := {}
	var previous := 0
	for tier in tiers:
		if tier == null or not tier.is_valid() or tier.first_raid <= previous or seen.has(tier.tier_id):
			return false
		seen[tier.tier_id] = true
		previous = tier.first_raid
	return true


func tier_for_raid(raid_number: int) -> AdventureProgressionTier:
	if raid_number < 1:
		return null
	var result: AdventureProgressionTier
	for tier in tiers:
		if tier.first_raid > raid_number:
			break
		result = tier
	return result


func boss_for_raid(raid_number: int, seed_value: int) -> String:
	if raid_number < 1 or boss_interval < 1 or raid_number % boss_interval != 0:
		return ""
	var tier := tier_for_raid(raid_number)
	if tier == null:
		return ""
	var ids := tier.boss_weights.keys()
	ids.sort()
	var total := 0.0
	for id in ids:
		total += tier.boss_weights[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var roll := rng.randf() * total
	var last := ""
	for id in ids:
		if tier.boss_weights[id] <= 0.0:
			continue
		last = id
		roll -= tier.boss_weights[id]
		if roll < 0.0:
			return id
	return last


func unlocked_trap_ids(raid_number: int, previous: Array[String] = []) -> Array[String]:
	var baseline := DungeonHeroForecast.prepare_baseline(null, trap_reference if trap_reference != null else DungeonHeroForecast.PROFILE)
	if baseline == null:
		return previous.duplicate()
	var state := DungeonHeroForecast.snapshot(baseline)
	var costs := {}
	var rules := load("res://data/dungeon_trap_budget_rules.tres") as DungeonTrapBudgetRules
	for id in DungeonTrapCatalog.eligible_trap_ids():
		var definition := TrapCatalog.definition(id)
		var estimate := DungeonTrapDanger.estimate(definition, baseline, definition.hidden_by_default)
		if estimate.is_empty():
			continue
		var cost := rules.effect_cost(estimate.crossing, state)
		for option in estimate.disarm_options:
			cost = minf(cost, rules.effect_cost(option.expected, state))
		costs[id] = cost
	var ordered := costs.keys()
	ordered.sort_custom(func(a: String, b: String) -> bool: return a < b if is_equal_approx(costs[a], costs[b]) else costs[a] < costs[b])
	var unlocked: Array[String] = []
	for id in previous:
		if costs.has(id) and id not in unlocked:
			unlocked.append(id)
	var count := mini(ordered.size(), trap_initial_types + floori(float(maxi(raid_number - 1, 0)) / trap_unlock_interval))
	for id in ordered:
		if unlocked.size() >= count:
			break
		if id not in unlocked:
			unlocked.append(id)
	return unlocked
