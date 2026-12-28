class_name DungeonCombatLoad
extends RefCounted

const RULES: DungeonCombatLoadRules = preload("res://data/dungeon_combat_load_rules.tres")
const METRICS := ["rounds", "turns", "outgoing_raw_damage", "enemy_hp_damage", "incoming_raw_damage", "incoming_hp_damage", "health_spent", "health_restore_needed", "energy_spent", "energy_restore_needed", "durability_loss", "hero_casualties", "remaining_enemy_hp"]

var _map: DungeonMap
var _party: Array[HeroState] = []
var _rules: DungeonCombatLoadRules
var _seed: int
var _encounters: Dictionary = {}
var _by_cell: Dictionary = {}
var _cache: Dictionary = {}
var _key_guard_cells: Dictionary = {}
var _has_locked_doors := false


static func create(map_data: DungeonMap, party: Array[HeroState], seed: int = 0, rules: DungeonCombatLoadRules = RULES, cancellation: GenerationCancellation = null) -> DungeonCombatLoad:
	if map_data == null or party.is_empty() or party.size() > HeroPartyRules.MAX_PARTY_SIZE or rules == null or not rules.is_valid() or GenerationCancellation.requested(cancellation):
		return null
	var result := DungeonCombatLoad.new()
	result._map = map_data.copy_for_population()
	result._seed = seed
	result._rules = rules.duplicate() as DungeonCombatLoadRules
	for hero in party:
		if hero == null or hero.definition == null:
			return null
		var snapshot := _isolated_hero(hero)
		if snapshot == null:
			return null
		result._party.append(snapshot)
	for entity in result._map.entities:
		if GenerationCancellation.requested(cancellation):
			return null
		if str(entity.get("type", "")) == "door" and LockCatalog.required_key(entity) != LockCatalog.UNLOCKED:
			result._has_locked_doors = true
		if str(entity.get("type", "")) != "monster":
			continue
		var id := str(entity["id"])
		var cell := Vector2i(int(entity["x"]), int(entity["y"]))
		result._encounters[id] = entity
		if not DungeonReachability.key_rewards(entity).is_empty():
			result._key_guard_cells[cell] = true
		if not result._by_cell.has(cell):
			result._by_cell[cell] = []
		result._by_cell[cell].append(id)
	return result


func estimate_encounter(encounter_id: String, cancellation: GenerationCancellation = null) -> Dictionary:
	if not _encounters.has(encounter_id) or GenerationCancellation.requested(cancellation):
		return {}
	var ids := DungeonMap.monster_party_ids(_encounters[encounter_id])
	var key := JSON.stringify(ids)
	if not _cache.has(key):
		var definitions: Array[MonsterDefinition] = []
		for id in ids:
			definitions.append(MonsterCatalog.definition(id))
		var estimate := simulate_encounter(definitions, _party, _seed, _rules, cancellation)
		if estimate.is_empty():
			return {}
		_cache[key] = estimate
	var result: Dictionary = _cache[key].duplicate(true)
	result["encounter_id"] = encounter_id
	return result


## Для заданного маршрута каждая встреча учитывается только один раз.
func estimate_route(route: Array[Vector2i], cancellation: GenerationCancellation = null) -> Dictionary:
	return _estimate_cells(route, cancellation)


func estimate_region(cells: Array[Vector2i], cancellation: GenerationCancellation = null) -> Dictionary:
	return _estimate_cells(cells, cancellation)


## Обязательные встречи вне пространственного маршрута учитываются отдельно.
func estimate_goal(start: Vector2i, target: Vector2i, initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> Dictionary:
	var path := DungeonReachability.shortest_spatial_route(_map, start, target, initial_keys, cancellation)
	if path.is_empty():
		return {}
	var included := path.duplicate()
	var mandatory: Array[Vector2i] = []
	var alternatives: Dictionary = {}
	if _has_locked_doors:
		var path_cells := {}
		for cell in path:
			path_cells[cell] = true
		for cell: Vector2i in _key_guard_cells:
			if path_cells.has(cell):
				continue
			if GenerationCancellation.requested(cancellation):
				return {}
			var reach := DungeonReachability.reachable_avoiding(_map, start, {cell: true}, initial_keys, cancellation)
			if not reach["complete"]:
				return {}
			if not reach["reachable"].has(target):
				mandatory.append(cell)
			else:
				alternatives[cell] = true
		included.append_array(mandatory)
	var alternative_detours := false
	if not alternatives.is_empty():
		var reach := DungeonReachability.reachable_avoiding(_map, start, alternatives, initial_keys, cancellation)
		if not reach["complete"]:
			return {}
		alternative_detours = not reach["reachable"].has(target)
	var result := _estimate_cells(included, cancellation)
	if result.is_empty():
		return {}
	result["route"] = path
	result["mandatory_key_guard_cells"] = mandatory
	result["alternative_key_detours_required"] = alternative_detours
	if alternative_detours:
		result["victory_expected"].clear()
	return result


func _estimate_cells(cells: Array[Vector2i], cancellation: GenerationCancellation) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return {}
	var seen := {}
	var result := {"encounter_ids": [], "enemy_count": 0, "minimum_damage": 0, "expected": _zero_metrics(),
		"sum_encounter_peaks": 0, "encounters_with_defeats": 0, "encounters_with_timeouts": 0,
		"encounters_without_victory": 0, "victory_expected": _zero_metrics()}
	for cell in cells:
		if GenerationCancellation.requested(cancellation):
			return {}
		for id in _by_cell.get(cell, []):
			if seen.has(id):
				continue
			seen[id] = true
			var estimate := estimate_encounter(id, cancellation)
			if estimate.is_empty():
				return {}
			result["encounter_ids"].append(id)
			for metric in ["enemy_count", "minimum_damage"]:
				result[metric] += estimate[metric]
			result["sum_encounter_peaks"] += estimate["peak_incoming_hp_damage"]
			for metric in METRICS:
				result["expected"][metric] += estimate["expected"][metric]
				if estimate["victories"] > 0:
					result["victory_expected"][metric] += estimate["victory_expected"][metric]
			result["encounters_without_victory"] += int(estimate["victories"] == 0)
			result["encounters_with_defeats"] += int(estimate["defeats"] > 0)
			result["encounters_with_timeouts"] += int(estimate["timeouts"] > 0)
	result["encounter_count"] = seen.size()
	if result["encounters_without_victory"] > 0:
		result["victory_expected"].clear()
	return result


static func simulate_encounter(monsters: Array[MonsterDefinition], party: Array[HeroState], seed: int = 0, rules: DungeonCombatLoadRules = RULES, cancellation: GenerationCancellation = null) -> Dictionary:
	if party.is_empty() or party.size() > HeroPartyRules.MAX_PARTY_SIZE or rules == null or not rules.is_valid() or GenerationCancellation.requested(cancellation):
		return {}
	var members := BattleState.encounter_members(monsters)
	if members.is_empty():
		return {}
	for hero in party:
		if hero == null or hero.definition == null:
			return {}
	var minimum_damage := 0
	for member in members:
		minimum_damage += int(MonsterVariantFactory.bounds(member).min_health)
	var result := {"enemy_count": members.size(), "minimum_damage": minimum_damage,
		"samples": rules.samples, "victories": 0, "defeats": 0, "timeouts": 0,
		"expected": _zero_metrics(), "victory_expected": {}, "peak_incoming_hp_damage": 0}
	var victory_totals := _zero_metrics()
	for index in range(rules.samples):
		if GenerationCancellation.requested(cancellation):
			return {}
		var trial := _simulate_trial(monsters, party, hash([seed, index]) & 0x7fffffff, rules.maximum_rounds, cancellation)
		if trial.is_empty():
			return {}
		var outcome: String = trial["outcome"]
		result[outcome] += 1
		for metric in METRICS:
			result["expected"][metric] += trial[metric]
			if outcome == "victories":
				victory_totals[metric] += trial[metric]
		result["peak_incoming_hp_damage"] = maxi(result["peak_incoming_hp_damage"], trial["incoming_hp_damage"])
	for metric in METRICS:
		result["expected"][metric] /= float(rules.samples)
		if result["victories"] > 0:
			result["victory_expected"][metric] = victory_totals[metric] / float(result["victories"])
	return result


static func _simulate_trial(monsters: Array[MonsterDefinition], party: Array[HeroState], seed: int, maximum_rounds: int, cancellation: GenerationCancellation) -> Dictionary:
	var copies: Array[HeroState] = []
	for hero in party:
		var snapshot := _isolated_hero(hero)
		if snapshot == null:
			return {}
		copies.append(snapshot)
	return simulate_on_snapshot(monsters, copies, seed, maximum_rounds, cancellation)


static func simulate_on_snapshot(monsters: Array[MonsterDefinition], copies: Array[HeroState], seed: int, maximum_rounds: int, cancellation: GenerationCancellation = null) -> Dictionary:
	if copies.is_empty() or copies.size() > HeroPartyRules.MAX_PARTY_SIZE or maximum_rounds < 1 or GenerationCancellation.requested(cancellation):
		return {}
	for member in copies:
		if member == null or member.definition == null:
			return {}
	var battle := CombatSession.for_encounter(monsters, copies[0], seed & 0x7fffffff, copies)
	if battle == null:
		return {}
	var state := battle.battle_state
	state.update_outcome()
	var result := _zero_metrics()
	var initial_hp: Array[int] = []
	var initial_energy: Array[int] = []
	var initial_durability: Array[int] = []
	for hero in copies:
		initial_hp.append(hero.health)
		initial_energy.append(hero.energy)
		initial_durability.append(_durability(hero))
	if not state.is_defeat and not battle.prepare_round_combat().get("success", false):
		return {}
	while not state.is_victory and not state.is_defeat:
		if GenerationCancellation.requested(cancellation):
			return {}
		var actor_id := state.prepare_next_round()
		if actor_id.is_empty() or state.round_number > maximum_rounds:
			break
		if actor_id in state.hero_ids():
			_use_prepared_potions(state, actor_id, copies)
		var choice := _choose_action(state, actor_id) if actor_id in state.hero_ids() else {}
		var turn := battle.play_round_turn(str(choice.get("target", "")), str(choice.get("ability", "")))
		if not turn.get("success", false):
			return {}
		result["rounds"] = state.round_number
		result["turns"] += 1
		if state.round_number >= maximum_rounds and turn.get("round_finished", false):
			break
	for event in state.events:
		var kind := str(event.get("type", ""))
		var target := state.get_participant(str(event.get("target_id", "")))
		var actor := state.get_participant(str(event.get("actor_id", "")))
		if kind in ["attack", "counter", "status_tick"] and target != null:
			var damage := int(event.get("hp_damage", event.get("damage", 0)))
			if target.team_id == "heroes":
				result["incoming_hp_damage"] += damage
				result["incoming_raw_damage"] += int(event.get("raw_damage", damage))
			else:
				result["enemy_hp_damage"] += damage
				if kind != "status_tick" and actor != null and actor.team_id == "heroes":
					result["outgoing_raw_damage"] += int(event.get("raw_damage", 0))
		if actor != null and actor.team_id == "heroes":
			if kind == "health_spent":
				result["health_spent"] += int(event.get("damage", 0))
			elif kind == "resource_spent" and event.get("resource_id") == "energy":
				result["energy_spent"] += int(event.get("amount", 0))
	battle.sync_hero_results()
	for index in range(copies.size()):
		var hero := copies[index]
		result["health_restore_needed"] += maxi(0, initial_hp[index] - hero.health)
		result["energy_restore_needed"] += maxi(0, initial_energy[index] - hero.energy)
		result["durability_loss"] += maxi(0, initial_durability[index] - _durability(hero))
		result["hero_casualties"] += int(initial_hp[index] > 0 and hero.health <= 0)
	for id in state.enemy_ids():
		result["remaining_enemy_hp"] += state.get_participant(id).health
	result["outcome"] = "victories" if state.is_victory else ("defeats" if state.is_defeat else "timeouts")
	return result


static func _use_prepared_potions(state: BattleState, actor_id: String, party: Array[HeroState]) -> void:
	var actor := state.get_participant(actor_id)
	if actor == null or actor._hero_snapshot == null:
		return
	for member in party:
		if member.instance_id != actor._hero_snapshot.instance_id:
			continue
		for index in range(member.potion_slot_capacity()):
			var id := member.active_prepared_potion_id(index)
			var item := ItemCatalog.get_item(id)
			if item == null:
				continue
			if item.consumable_effect in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.NONE] and actor.max_health - actor.health < item.healing_amount:
				continue
			if item.consumable_effect == ItemDefinition.ConsumableEffect.ENERGY and actor.max_energy - actor.current_energy() < item.effective_consumable_value():
				continue
			GameSession.apply_prepared_combat_item(state, member, index, id)
		break


static func _choose_action(state: BattleState, actor_id: String) -> Dictionary:
	var actor := state.get_participant(actor_id)
	var context := state.create_context()
	var best := {}
	var best_score := -1.0
	for ability_id in AbilityCatalog.round_hero_ability_ids(actor):
		if not AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty():
			continue
		var ability := AbilityCatalog.get_ability(ability_id)
		for target_id in context.target_ids(actor_id, ability):
			var target := state.get_participant(target_id)
			var score := 0.0
			if target.team_id != actor.team_id:
				score = AbilityExecutor.expected_direct_damage(actor, ability, target)
				if ability.category == AbilityDefinition.Category.ATTACK:
					score = maxf(score, 0.5)
			if score > best_score:
				best_score = score
				best = {"target": target_id, "ability": ability_id}
	return best


static func _zero_metrics() -> Dictionary:
	var result := {}
	for metric in METRICS:
		result[metric] = 0
	return result


static func _isolated_hero(hero: HeroState) -> HeroState:
	var snapshot := hero.copy_for_battle()
	snapshot.item_instances = {}
	for id in hero.item_instances:
		var item := hero.item_instances[id] as ItemInstance
		if item == null:
			return null
		var clone := ItemInstance.from_dict(item.to_dict())
		if clone == null:
			return null
		snapshot.item_instances[id] = clone
	return snapshot


static func _durability(hero: HeroState) -> int:
	var total := 0
	for slot in EquipmentSlotRules.SLOT_IDS:
		var item_id := CharacterStats._slot_item_id(hero, slot)
		var item := ItemCatalog.get_item(item_id)
		if not ItemDurabilityService.tracks(item):
			continue
		var instance := CharacterStats._slot_instance(hero, slot, item_id)
		if instance != null:
			total += instance.durability
	return total
