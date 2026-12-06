class_name AdventureExpeditionStatistics
extends RefCounted

const CONTEXT_VERSION := 1
const CONTEXT_COUNTERS := ["peak_gold", "gold_from_sales", "repair_spent", "unique_found"]
const RAID_TOTALS := ["gold_found", "monsters_defeated", "steps", "explored_cells", "heroes_lost", "traps_disarmed", "bosses_defeated", "traps_triggered", "last_stand_victories"]
const AWARDS := preload("res://data/adventure/expedition_achievements.tres")


static func new_context(partial: bool = false) -> Dictionary:
	var context := {"version": CONTEXT_VERSION, "partial": partial, "achievement_ids": []}
	for key in CONTEXT_COUNTERS:
		context[key] = 0
	return context


static func restore_context(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.get("version") != CONTEXT_VERSION or not raw.get("partial") is bool or not raw.get("achievement_ids") is Array:
		return {}
	var result := new_context(raw.partial)
	for key in CONTEXT_COUNTERS:
		if not AdventureRaidStatistics._counter(raw.get(key)):
			return {}
		result[key] = int(raw[key])
	for id in raw.achievement_ids:
		if not id is String or not ResourceCatalog.is_valid_id(id) or result.achievement_ids.has(id):
			return {}
		result.achievement_ids.append(id)
	return result


static func observe_wallet(context: Dictionary, gold: int) -> void:
	context.peak_gold = maxi(int(context.peak_gold), clampi(gold, 0, AdventureRaidStatistics.MAX_COUNTER))


static func add_context(context: Dictionary, metric: String, amount: int) -> void:
	if CONTEXT_COUNTERS.has(metric):
		AdventureRaidStatistics._increment(context, metric, amount)


static func collect(state: ExpeditionState, active: Dictionary = {}) -> Dictionary:
	var context := state._statistics_context
	var result := {"expedition_id": state.expedition_id, "difficulty_id": state.record_difficulty_id(),
		"partial": context.partial, "completed_count": state.completed_count, "completed_area": 0,
		"largest_map": {}, "highest_tier_id": "", "heroes": {}, "themes": {}, "architectures": {},
		"pacifist_raids": 0, "max_size_raids": 0, "fully_explored_maps": 0, "last_hp_raids": 0, "solo_prefix": 0,
		"lossless_prefix": 0, "first_raid_defeat": int(state.stage == ExpeditionState.RESULT and state.completed_count == 0)}
	for key in RAID_TOTALS + AdventureRaidStatistics.HERO_COUNTERS:
		result[key] = 0
	for key in CONTEXT_COUNTERS:
		result[key] = context[key]
	var solo := true
	var lossless := true
	for record in state._history:
		var summary: Dictionary = record.statistics
		var valid := AdventureRaidStatistics.valid_summary(summary)
		_accumulate(result, summary, true)
		var detail := ExpeditionState.history_detail(record)
		if detail.has("area"):
			var area: int = detail.area
			AdventureRaidStatistics._increment(result, "completed_area", area)
			if area > int(result.largest_map.get("area", 0)):
				result.largest_map = {"map_id": detail.map_id, "name": str(detail.get("map_name", "")), "width": detail.width, "height": detail.height, "area": area}
		else:
			result.partial = true
		if valid:
			if not summary.partial and int(summary.monsters_defeated) == 0:
				result.pacifist_raids += 1
			if bool(summary.get("maximum_size", false)):
				result.max_size_raids += 1
			if summary.heroes.size() - int(summary.heroes_lost) == 1:
				for member in summary.heroes.values():
					if not member.fallen and int(member.remaining_hp) == 1:
						result.last_hp_raids += 1
			solo = solo and not summary.partial and summary.heroes.size() == 1
			lossless = lossless and not summary.partial and int(summary.heroes_lost) == 0
		else:
			solo = false
			lossless = false
		if solo:
			result.solo_prefix += 1
		if lossless:
			result.lossless_prefix += 1
	if state.stage in [ExpeditionState.EXPLORATION, ExpeditionState.RESULT]:
		_accumulate(result, active, false)
	result["achievement_ids"] = context.achievement_ids.duplicate()
	return result


static func _accumulate(result: Dictionary, summary: Dictionary, completed: bool) -> void:
	if summary.get("tier_id") is String and not summary.tier_id.is_empty():
		result.highest_tier_id = summary.tier_id
	if not AdventureRaidStatistics.valid_summary(summary):
		result.partial = true
		return
	result.partial = result.partial or summary.partial or bool(summary.get("extended_partial", true))
	if bool(summary.get("fully_explored", false)):
		AdventureRaidStatistics._increment(result, "fully_explored_maps", 1)
	for key in RAID_TOTALS:
		if summary.has(key):
			AdventureRaidStatistics._increment(result, key, int(summary[key]))
		else:
			result.partial = true
	if completed:
		for field in ["theme_id", "architecture_id"]:
			var counts: Dictionary = result.themes if field == "theme_id" else result.architectures
			var id: String = summary[field]
			if not id.is_empty():
				counts[id] = int(counts.get(id, 0)) + 1
	for id in summary.heroes:
		var source: Dictionary = summary.heroes[id]
		if not result.heroes.has(id):
			var member := {"hero_id": source.hero_id, "raids_participated": 0, "raids_completed": 0}
			for key in AdventureRaidStatistics.HERO_COUNTERS:
				member[key] = 0
			result.heroes[id] = member
		var member: Dictionary = result.heroes[id]
		if member.hero_id != source.hero_id:
			result.partial = true
			continue
		member.raids_participated += 1
		member.raids_completed += int(completed and not source.fallen)
		member["fallen"] = source.fallen
		member["remaining_hp"] = int(source.remaining_hp)
		for key in AdventureRaidStatistics.HERO_COUNTERS:
			AdventureRaidStatistics._increment(member, key, int(source[key]))
			if not RAID_TOTALS.has(key):
				AdventureRaidStatistics._increment(result, key, int(source[key]))


static func refresh_achievements(state: ExpeditionState, statistics: Dictionary) -> Array[String]:
	var catalog := AWARDS as AdventureAchievementCatalog
	var previous: Array[String] = []
	previous.assign(state._statistics_context.achievement_ids)
	if catalog != null:
		previous = catalog.earned_ids(statistics, previous)
	state._statistics_context.achievement_ids = previous
	return previous.duplicate()
