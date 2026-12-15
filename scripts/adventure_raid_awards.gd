class_name AdventureRaidAwards
extends Resource

@export var nominations: Array[Dictionary] = []


func evaluate(summary: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not AdventureRaidStatistics.valid_summary(summary) or summary.heroes.size() < 2:
		return result
	var ids: Array = summary.heroes.keys()
	ids.sort()
	for nomination in nominations:
		var counter := str(nomination.get("counter", ""))
		if not AdventureRaidStatistics.HERO_COUNTERS.has(counter) or str(nomination.get("title", "")).is_empty():
			continue
		var best := 0
		var winners: Array[Dictionary] = []
		for id in ids:
			var hero: Dictionary = summary.heroes[id]
			var value := int(hero[counter])
			if value <= 0 or value < best:
				continue
			if value > best:
				best = value
				winners.clear()
			winners.append({"instance_id": id, "hero_id": hero.hero_id, "fallen": hero.fallen})
		if not winners.is_empty():
			result.append({"counter": counter, "title": nomination.title, "description": str(nomination.get("description", "")), "value": best, "winners": winners})
	return result


func select_for_raid(summary: Dictionary, raid_number: int) -> Dictionary:
	var candidates := evaluate(summary)
	if candidates.is_empty():
		return {}
	var by_hero := {}
	for nomination in candidates:
		for winner in nomination.winners:
			var id: String = winner.instance_id
			if not by_hero.has(id):
				by_hero[id] = []
			var candidate := nomination.duplicate()
			candidate.winners = [winner]
			by_hero[id].append(candidate)
	var ids: Array = by_hero.keys()
	ids.sort()
	var participants: Array = summary.heroes.keys()
	participants.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = JSON.stringify([raid_number, summary.map_name, participants]).hash()
	var hero_awards: Array = by_hero[ids[rng.randi_range(0, ids.size() - 1)]]
	return hero_awards[rng.randi_range(0, hero_awards.size() - 1)]
