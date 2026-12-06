class_name AdventureRaidStatistics
extends RefCounted

const VERSION := 1
const MAX_COUNTER := 9007199254740991
const HERO_COUNTERS := ["damage_dealt", "damage_taken", "dodges", "kills", "block_absorbed", "misses", "traps_disarmed", "potions_used"]
const RAID_COUNTERS := ["gold_found", "monsters_defeated", "steps_at_start"]
const EXTRA_COUNTERS := ["bosses_defeated", "traps_triggered", "last_stand_victories"]


static func begin(map_id: String, members: Array[HeroState], steps: int, partial: bool = false) -> Dictionary:
	var result := {"version": VERSION, "map_id": map_id, "partial": partial, "steps_at_start": steps,
		"gold_found": 0, "monsters_defeated": 0, "heroes": {}, "extended_partial": partial}
	for key in EXTRA_COUNTERS:
		result[key] = 0
	for member in members:
		if member == null:
			continue
		var entry := {"hero_id": member.definition.hero_id}
		for key in HERO_COUNTERS:
			entry[key] = 0
		result.heroes[member.instance_id] = entry
	return result


static func _counter(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= MAX_COUNTER and ProgressSnapshotCodec._is_integer(value)


static func restore(raw: Variant, map_id: String) -> Dictionary:
	if not raw is Dictionary or raw.get("version") != VERSION or raw.get("map_id") != map_id or map_id.is_empty() or not raw.get("partial") is bool or not raw.get("heroes") is Dictionary:
		return {}
	var result := {"version": VERSION, "map_id": map_id, "partial": raw.partial, "heroes": {}}
	for key in RAID_COUNTERS:
		if not _counter(raw.get(key)):
			return {}
		result[key] = int(raw[key])
	if raw.has("extended_partial") and not raw.extended_partial is bool:
		return {}
	result["extended_partial"] = bool(raw.get("extended_partial", true))
	for key in EXTRA_COUNTERS:
		if raw.has(key) and not _counter(raw[key]):
			return {}
		result[key] = int(raw.get(key, 0))
		if not raw.has(key):
			result.extended_partial = true
	for id in raw.heroes:
		var entry: Variant = raw.heroes[id]
		if not PlaythroughIdentity.is_valid(id, "hero_") or not entry is Dictionary or not entry.get("hero_id") is String or entry.hero_id.is_empty():
			return {}
		var member := {"hero_id": entry.hero_id}
		for key in HERO_COUNTERS:
			if not _counter(entry.get(key)):
				return {}
			member[key] = int(entry[key])
		result.heroes[id] = member
	return result


static func _increment(counters: Dictionary, key: String, amount: int) -> void:
	if amount > 0 and counters.has(key):
		counters[key] = int(counters[key]) + mini(amount, MAX_COUNTER - int(counters[key]))


static func add_hero(data: Dictionary, member: HeroState, key: String, amount: int = 1) -> void:
	if member != null and not data.is_empty() and data.heroes.has(member.instance_id):
		_increment(data.heroes[member.instance_id], key, amount)


static func add_gold(data: Dictionary, amount: int) -> void:
	_increment(data, "gold_found", amount)


static func record_battle(data: Dictionary, combat: CombatSession) -> void:
	if data.is_empty() or combat == null:
		return
	var events := combat.battle_state.events
	var enemy_ids := combat.battle_state.enemy_ids()
	for index in range(combat.raid_event_cursor, events.size()):
		var event: Dictionary = events[index]
		var actor_id := str(event.get("actor_id", ""))
		var target_id := str(event.get("target_id", ""))
		var actor := combat.hero_sources.get(actor_id) as HeroState
		var target := combat.hero_sources.get(target_id) as HeroState
		var enemy_target := enemy_ids.has(target_id)
		var kind := str(event.get("type", ""))
		if kind == "attack":
			var amount := maxi(int(event.get("hp_damage", 0)), 0)
			if bool(event.get("dodged", false)):
				add_hero(data, target, "dodges")
				add_hero(data, actor, "misses")
			else:
				add_hero(data, target, "block_absorbed", int(event.get("block_absorbed", 0)))
				add_hero(data, target, "damage_taken", amount)
				if enemy_target:
					add_hero(data, actor, "damage_dealt", amount)
					if amount > 0 and int(event.get("hp_after", -1)) == 0:
						_increment(data, "monsters_defeated", 1)
						add_hero(data, actor, "kills")
		elif kind == "status_tick":
			var amount := maxi(int(event.get("damage", 0)), 0)
			add_hero(data, target, "damage_taken", amount)
			if enemy_target:
				var sources: Variant = event.get("source_damage", {})
				if sources is Dictionary:
					for source_id in sources:
						add_hero(data, combat.hero_sources.get(source_id) as HeroState, "damage_dealt", int(sources[source_id]))
				if amount > 0 and int(event.get("hp_after", -1)) == 0:
					_increment(data, "monsters_defeated", 1)
					add_hero(data, combat.hero_sources.get(event.get("lethal_source_id", "")) as HeroState, "kills")
		elif kind == "miss":
			add_hero(data, actor, "misses")
			add_hero(data, target, "dodges")
		elif kind == "health_spent" and enemy_target and int(event.get("damage", 0)) > 0 and int(event.get("hp_after", -1)) == 0:
			_increment(data, "monsters_defeated", 1)
	combat.raid_event_cursor = events.size()


static func record_victory(data: Dictionary, battle: BattleState) -> void:
	if battle == null or not battle.is_victory or data.is_empty():
		return
	if _had_last_stand(battle):
		_increment(data, "last_stand_victories", 1)


static func _had_last_stand(battle: BattleState) -> bool:
	var living := battle.hero_ids()
	for event in battle.events:
		var id := str(event.get("target_id", ""))
		if not living.has(id) or not event.has("hp_after"):
			continue
		var hp := int(event.hp_after)
		if hp == 0:
			living.erase(id)
			continue
		if living.size() != 1 or hp != 1:
			continue
		match str(event.get("type", "")):
			"attack":
				if int(event.get("hp_damage", 0)) > 0:
					return true
			"status_tick", "health_spent":
				if int(event.get("damage", 0)) > 0:
					return true
			"hp_limit_changed":
				if int(event.get("hp_difference", 0)) < 0:
					return true
	return false


static func summary(data: Dictionary, map_ref: DungeonMap, floor: Dictionary, members: Array[HeroState], fallen: Array[HeroState], steps: int, tier_id: String, passport: Dictionary) -> Dictionary:
	var result := {"version": VERSION, "partial": data.partial, "map_name": map_ref.display_name,
		"width": map_ref.width, "height": map_ref.height, "tier_id": tier_id,
		"theme_id": str(passport.get("theme_id", DungeonMap.DEFAULT_THEME)), "architecture_id": str(passport.get("architecture_id", "")),
		"steps": maxi(steps - int(data.steps_at_start), 0), "gold_found": data.gold_found,
		"monsters_defeated": data.monsters_defeated, "traps_disarmed": 0,
		"heroes_lost": fallen.size(), "explored_cells": 0, "heroes": data.heroes.duplicate(true)}
	result["extended_partial"] = bool(data.get("extended_partial", true))
	for key in EXTRA_COUNTERS:
		result[key] = int(data.get(key, 0))
	for row in floor.revealed:
		for cell in row:
			if cell:
				result.explored_cells += 1
	result["fully_explored"] = _all_floor_revealed(map_ref, floor.revealed)
	for member in members + fallen:
		var record: Dictionary = result.heroes.get(member.instance_id, {})
		if not record.is_empty():
			_increment(result, "traps_disarmed", int(record.traps_disarmed))
			record["fallen"] = fallen.has(member)
			record["remaining_hp"] = member.health
	return result


static func _all_floor_revealed(map_ref: DungeonMap, mask: Array) -> bool:
	if mask.size() != map_ref.height:
		return false
	var has_floor := false
	for y in range(map_ref.height):
		if mask[y].size() != map_ref.width:
			return false
		for x in range(map_ref.width):
			var cell := Vector2i(x, y)
			if map_ref.was_possible_floor(cell) or map_ref._sliding_plates_a.get(cell) == "floor":
				if not mask[y][x]:
					return false
				has_floor = true
	return has_floor


static func valid_summary(raw: Dictionary) -> bool:
	if raw.get("version") != VERSION or not raw.get("partial") is bool or not raw.get("heroes") is Dictionary or raw.heroes.is_empty():
		return false
	for key in ["map_name", "tier_id", "theme_id", "architecture_id"]:
		if not raw.get(key) is String:
			return false
	for key in ["width", "height"]:
		if not _counter(raw.get(key)) or raw[key] < 1 or raw[key] > DungeonMap.MAX_SIZE:
			return false
	for key in ["steps", "gold_found", "monsters_defeated", "traps_disarmed", "heroes_lost", "explored_cells"]:
		if not _counter(raw.get(key)):
			return false
	for key in EXTRA_COUNTERS:
		if raw.has(key) and not _counter(raw[key]):
			return false
	for key in ["extended_partial", "maximum_size", "fully_explored"]:
		if raw.has(key) and not raw[key] is bool:
			return false
	if raw.explored_cells > raw.width * raw.height or raw.heroes_lost > raw.heroes.size():
		return false
	var fallen_count := 0
	for id in raw.heroes:
		var entry: Variant = raw.heroes[id]
		if not PlaythroughIdentity.is_valid(id, "hero_") or not entry is Dictionary or not entry.get("hero_id") is String or not entry.get("fallen") is bool or not _counter(entry.get("remaining_hp")):
			return false
		for key in HERO_COUNTERS:
			if not _counter(entry.get(key)):
				return false
		fallen_count += int(entry.fallen)
	return fallen_count == int(raw.heroes_lost)
