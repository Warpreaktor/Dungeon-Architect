class_name DungeonRouteDifficulty
extends RefCounted

## Оценка опасности маршрута, не прогноз потери HP героя.
enum EncounterRequirement { UNKNOWN, AVOIDABLE, REQUIRED }

const RULES: DungeonRouteDifficultyRules = preload("res://data/dungeon_route_difficulty_rules.tres")
const MAX_ROUTE_VISITS := 4000000

var _map: DungeonMap
var _progression: DungeonProgression
var _keys: Dictionary = {}
var _rules: DungeonRouteDifficultyRules
var _cancellation: GenerationCancellation
var _complete := false
var _visits := 0
var _cell_costs: Dictionary = {}
var _encounters: Dictionary = {}
var _encounter_cells: Dictionary = {}
var _species_costs: Dictionary = {}
var _labels: Dictionary = {}
var _combat_free: Dictionary = {}
var _required_peak: Dictionary = {}
var _has_locked_doors := false
var _maximum_difficulty := 0


static func analyze(map_data: DungeonMap, entry_cells: Array[Vector2i] = [], initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null, rules: DungeonRouteDifficultyRules = RULES) -> DungeonRouteDifficulty:
	var result := DungeonRouteDifficulty.new()
	if map_data == null or rules == null or not rules.is_valid() or GenerationCancellation.requested(cancellation):
		return result
	result._map = map_data.copy_for_population()
	result._keys = initial_keys.duplicate(true)
	result._rules = rules.duplicate() as DungeonRouteDifficultyRules
	result._cancellation = cancellation
	result._build(entry_cells)
	result._cancellation = null
	if not result._complete:
		result._labels.clear()
		result._combat_free.clear()
		result._required_peak.clear()
		result._maximum_difficulty = 0
	return result


func is_complete() -> bool:
	return _complete


func is_reachable(cell: Vector2i) -> bool:
	return _complete and _labels.has(cell)


func reachable_cells() -> Array[Vector2i]:
	return _progression.reachable_cells() if _complete else []


func depth_at(cell: Vector2i) -> float:
	return _progression.depth_at(cell) if is_reachable(cell) else -1.0


func difficulty_at(cell: Vector2i) -> int:
	return maxi(int(_labels[cell][0]), int(_required_peak.get(cell, 0))) if is_reachable(cell) else -1


func relative_difficulty_at(cell: Vector2i) -> float:
	return float(difficulty_at(cell)) / float(maxi(1, _maximum_difficulty)) if is_reachable(cell) else -1.0


func entrances() -> Array[Vector2i]:
	return _progression.entrances() if _complete else []


func is_main_route(cell: Vector2i) -> bool:
	return _complete and _progression.is_main_route(cell)


func maximum_difficulty() -> int:
	return _maximum_difficulty


## Число встреч и длина пути с наименьшей оценкой опасности.
func route_info(cell: Vector2i) -> Dictionary:
	if not is_reachable(cell):
		return {}
	var label: Array = _labels[cell]
	return {"difficulty": difficulty_at(cell), "path_difficulty": label[0],
		"required_encounter_floor": _required_peak.get(cell, 0), "encounters": label[1], "steps": label[2],
		"distance": _progression.distance_at(cell), "depth": depth_at(cell),
		"combat_required": not _combat_free.has(cell)}


func encounter_difficulty(encounter_id: String) -> int:
	if not _complete or not _encounters.has(encounter_id):
		return -1
	return int(_encounters[encounter_id]["difficulty"])


## Проверяет возможность достигнуть цели без победы над указанной встречей,
## включая ключи в её добыче. Не подменяет оценку боевого исхода.
func encounter_requirement(target: Vector2i, encounter_id: String, cancellation: GenerationCancellation = null) -> EncounterRequirement:
	if not is_reachable(target) or not _encounters.has(encounter_id) or GenerationCancellation.requested(cancellation):
		return EncounterRequirement.UNKNOWN
	if _combat_free.has(target):
		return EncounterRequirement.AVOIDABLE
	var excluded := {_encounters[encounter_id]["cell"]: true}
	var complete := true
	for start in _progression.entrances():
		var result := DungeonReachability.reachable_avoiding(_map, start, excluded, _keys, cancellation)
		if result["complete"] and result["reachable"].has(target):
			return EncounterRequirement.AVOIDABLE
		complete = complete and bool(result["complete"])
	return EncounterRequirement.REQUIRED if complete else EncounterRequirement.UNKNOWN


func goal_score(cell: Vector2i) -> float:
	if not is_reachable(cell):
		return -1.0
	return depth_at(cell) * _rules.goal_depth_weight + relative_difficulty_at(cell) * _rules.goal_difficulty_weight


func goal_candidates(limit: int, minimum_depth: float = 0.0) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not _complete or limit <= 0:
		return cells
	var entrances := _progression.entrances()
	for cell in _progression.reachable_cells():
		if not entrances.has(cell) and depth_at(cell) >= minimum_depth:
			cells.append(cell)
	cells.sort_custom(_goal_before)
	if cells.size() > limit:
		cells.resize(limit)
	return cells


func _goal_before(a: Vector2i, b: Vector2i) -> bool:
	var first := goal_score(a)
	var second := goal_score(b)
	if first != second:
		return first > second
	return a.y < b.y or (a.y == b.y and a.x < b.x)


func _build(entry_cells: Array[Vector2i]) -> void:
	for entity in _map.entities:
		if GenerationCancellation.requested(_cancellation):
			return
		_collect_cost(entity)
	_progression = DungeonProgression.analyze(_map, entry_cells, _keys, _cancellation, _merge_region)
	if not _progression.is_complete():
		return
	if _encounter_cells.is_empty():
		for cell in _progression.reachable_cells():
			_combat_free[cell] = true
	else:
		for start in _progression.entrances():
			var result := DungeonReachability.reachable_avoiding(_map, start, _encounter_cells, _keys, _cancellation, _count_region)
			if not result["complete"]:
				return
			_combat_free.merge(result["reachable"])
	if _has_locked_doors and not _include_key_guard_risk():
		return
	for cell: Vector2i in _labels:
		_maximum_difficulty = maxi(_maximum_difficulty, maxi(int(_labels[cell][0]), int(_required_peak.get(cell, 0))))
	_complete = not GenerationCancellation.requested(_cancellation)


static func species_difficulties(ids: Array, rules: DungeonRouteDifficultyRules = RULES) -> Dictionary:
	var evaluator := DungeonRouteDifficulty.new()
	evaluator._rules = rules
	var result := {}
	for id: String in ids:
		var definition := MonsterCatalog.definition(id)
		if definition == null:
			continue
		var members: Array[MonsterDefinition] = [definition]
		result[id] = evaluator._party_difficulty(members)
	return result


func _collect_cost(entity: Dictionary) -> void:
	var cell := Vector2i(int(entity["x"]), int(entity["y"]))
	var cost := 0
	var kind := str(entity["type"])
	if kind == "monster":
		var definitions: Array[MonsterDefinition] = []
		for member_id in DungeonMap.monster_party_ids(entity):
			definitions.append(MonsterCatalog.get_monster(member_id))
		cost += _party_difficulty(definitions)
		_encounters[str(entity["id"])] = {"cell": cell, "difficulty": cost}
		_encounter_cells[cell] = int(_encounter_cells.get(cell, 0)) + 1
	if kind == "door":
		if DungeonMap.is_secret_door(entity):
			cost += DungeonMap.secret_difficulty(entity) * _rules.secret_weight
		if LockCatalog.required_key(entity) != LockCatalog.UNLOCKED:
			_has_locked_doors = true
			cost += _rules.lock_weight
	var trap := TrapCatalog.from_door(entity) if kind == "door" else TrapCatalog.from_entity(entity)
	if trap != null:
		var damage := trap.direct_damage
		if trap.applies_overworld_status():
			damage += trap.overworld_status_damage * trap.overworld_status_ticks
		cost += damage * _rules.trap_damage_weight
		cost += maxi(trap.avoidance_difficulty, trap.disarm_difficulty) * _rules.trap_check_weight
	if cost > 0:
		_cell_costs[cell] = int(_cell_costs.get(cell, 0)) + cost


func _party_difficulty(definitions: Array[MonsterDefinition]) -> int:
	var cost := 0
	for member in BattleState.encounter_members(definitions):
		cost += _species_difficulty(member)
	return cost


func _species_difficulty(definition: MonsterDefinition) -> int:
	if _species_costs.has(definition.monster_id):
		return int(_species_costs[definition.monster_id])
	definition = MonsterVariantFactory.forecast(definition)
	var actor := BattleParticipant.from_monster(definition)
	var peak_attack := 0
	for ability_id in AbilityCatalog.known_ability_ids(actor):
		var ability := AbilityCatalog.get_ability(ability_id)
		if ability == null or ability.passive:
			continue
		var power := 0
		for effect in ability.effects:
			if effect.kind == AbilityEffectDefinition.Kind.DAMAGE and not effect.equipment_damage_only:
				power += AbilityExecutor.preview_damage(actor, ability, effect, null, 0) * effect.hit_count
		peak_attack = maxi(peak_attack, power)
	var result := (definition.max_health * _rules.health_weight + peak_attack * _rules.attack_weight
		+ actor.effective_defense() * _rules.armor_weight + actor.dodge_percent() * _rules.dodge_weight)
	_species_costs[definition.monster_id] = result
	return result


## Ключ может лежать за пределами выбранного пути. Нижняя граница
## учитывает сильнейшую встречу, без которой невозможно получить доступ к цели.
func _include_key_guard_risk() -> bool:
	var thresholds: Array[int] = []
	for encounter: Dictionary in _encounters.values():
		var cost: int = encounter["difficulty"]
		if cost > 0 and not thresholds.has(cost):
			thresholds.append(cost)
	if thresholds.is_empty():
		return true
	thresholds.sort()
	var pending: Dictionary = {}
	for cell: Vector2i in _labels:
		if not _combat_free.has(cell) and int(_labels[cell][0]) < thresholds.back():
			pending[cell] = true
	for threshold in thresholds:
		if pending.is_empty():
			break
		if GenerationCancellation.requested(_cancellation):
			return false
		var excluded: Dictionary = {}
		for encounter: Dictionary in _encounters.values():
			if int(encounter["difficulty"]) > threshold:
				excluded[encounter["cell"]] = true
		var reached: Dictionary = {}
		if not excluded.is_empty():
			for start in _progression.entrances():
				var result := DungeonReachability.reachable_avoiding(_map, start, excluded, _keys, _cancellation, _count_region)
				if not result["complete"]:
					return false
				reached.merge(result["reachable"])
		for cell: Vector2i in pending.keys():
			if excluded.is_empty() or reached.has(cell):
				if threshold > int(_labels[cell][0]):
					_required_peak[cell] = threshold
				pending.erase(cell)
	return true


func _count_region(_start: Vector2i, cells: Dictionary, _entities_by_cell: Dictionary) -> bool:
	_visits += cells.size()
	return _visits <= MAX_ROUTE_VISITS and not GenerationCancellation.requested(_cancellation)


## Каждый регион соответствует одному допустимому набору открытых дверей.
## Оценка пути внутри региона не включает вылазки за ключами.
func _merge_region(start: Vector2i, cells: Dictionary, entities_by_cell: Dictionary) -> bool:
	if not _count_region(start, cells, entities_by_cell):
		return false
	if not cells.has(start):
		return true
	var labels := {start: [0, 0, 0]}
	var heap: Array[Array] = [[start, labels[start]]]
	var processed := 0
	while not heap.is_empty():
		if processed % 256 == 0 and GenerationCancellation.requested(_cancellation):
			return false
		processed += 1
		var entry := _heap_pop(heap)
		var here: Vector2i = entry[0]
		var label: Array = entry[1]
		if label != labels[here]:
			continue
		if not _labels.has(here) or _label_before(label, _labels[here]):
			_labels[here] = label
		for target in DungeonReachability.route_neighbors(_map, here, start, entities_by_cell):
			if not cells.has(target):
				continue
			var next := [int(label[0]) + int(_cell_costs.get(target, 0)),
				int(label[1]) + int(_encounter_cells.get(target, 0)), int(label[2]) + 1]
			if not labels.has(target) or _label_before(next, labels[target]):
				labels[target] = next
				_heap_push(heap, [target, next])
	return true


static func _label_before(a: Array, b: Array) -> bool:
	for i in range(a.size()):
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


static func _heap_push(heap: Array[Array], entry: Array) -> void:
	var index := heap.size()
	heap.append(entry)
	while index > 0:
		var parent := (index - 1) >> 1
		if not _label_before(entry[1], heap[parent][1]):
			break
		heap[index] = heap[parent]
		index = parent
	heap[index] = entry


static func _heap_pop(heap: Array[Array]) -> Array:
	var first := heap[0]
	var tail: Array = heap.pop_back()
	if heap.is_empty():
		return first
	var index := 0
	while index * 2 + 1 < heap.size():
		var child := index * 2 + 1
		if child + 1 < heap.size() and _label_before(heap[child + 1][1], heap[child][1]):
			child += 1
		if not _label_before(heap[child][1], tail[1]):
			break
		heap[index] = heap[child]
		index = child
	heap[index] = tail
	return first
