class_name AdventureRaidAwards
extends Resource

@export var nominations: Array[Dictionary] = []


func evaluate(summary: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not AdventureRaidStatistics.valid_summary(summary):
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
