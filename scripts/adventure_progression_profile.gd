class_name AdventureProgressionProfile
extends Resource

@export var tiers: Array[AdventureProgressionTier] = []
@export_range(1, 1000000, 1, "or_greater") var boss_interval: int = 3


func is_valid() -> bool:
	if tiers.is_empty() or boss_interval < 1 or tiers[0] == null or tiers[0].first_raid != 1:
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
