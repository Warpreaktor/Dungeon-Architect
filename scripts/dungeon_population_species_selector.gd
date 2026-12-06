class_name DungeonPopulationSpeciesSelector
extends RefCounted

var _rng := RandomNumberGenerator.new()
var _definitions: Dictionary = {}
var _weights: Dictionary = {}
var _limits: Dictionary = {}
var _counts: Dictionary = {}
var _max_group_size := 1
var _relative_danger: Dictionary = {}


static func create(parameters: DungeonPopulationParameters, seed_value: int, retained_by_type: Dictionary = {}) -> DungeonPopulationSpeciesSelector:
	var result := DungeonPopulationSpeciesSelector.new()
	result._rng.seed = seed_value
	if parameters == null:
		return result
	var settings: Dictionary = parameters.to_dict().get("settings", {})
	if settings.is_empty():
		return result
	result._limits = settings["monster_limits"]
	result._counts = retained_by_type.duplicate()
	result._max_group_size = int(settings["max_group_size"]) if settings["group_probability"] > 0.0 else 1
	var weights: Dictionary = settings["monster_weights"]
	var ids := weights.keys()
	ids.sort()
	for monster_id: String in ids:
		var definition := MonsterCatalog.definition(monster_id)
		if weights[monster_id] > 0.0 and MonsterCatalog.valid_encounter([definition]):
			result._definitions[monster_id] = definition
			result._weights[monster_id] = float(weights[monster_id])
	return result


func counts() -> Dictionary:
	return _counts.duplicate()


func available_weights(cell_kind: String) -> Dictionary:
	return _eligible_weights(cell_kind, [])


func draw_encounter(cell_kind: String, requested_size: int = 1, quality: float = 1.0, danger_budget: float = -1.0, danger_costs: Dictionary = {}) -> Array[String]:
	var party: Array[String] = []
	if requested_size <= 0:
		return party
	var size := mini(requested_size, _max_group_size) if cell_kind == DungeonPopulationGeometry.ROOM else 1
	for index in range(size):
		var weights := _eligible_weights(cell_kind, party)
		if danger_budget >= 0.0:
			for id in weights.keys():
				if float(danger_costs.get(id, 0)) > danger_budget:
					weights.erase(id)
		if weights.is_empty():
			break
		var monster_id := _draw(_quality_weights(weights, quality))
		party.append(monster_id)
		if danger_budget >= 0.0:
			danger_budget -= float(danger_costs.get(monster_id, 0))
		if not DungeonPopulationCatalog.supports_group(_definitions[monster_id]):
			break
	_record(party)
	return party


func accept_encounter(cell_kind: String, party: Array[String]) -> bool:
	if not DungeonMap.valid_monster_party(party) or party.size() > _max_group_size:
		return false
	if party.size() > 1 and cell_kind != DungeonPopulationGeometry.ROOM:
		return false
	var accepted: Array[String] = []
	for monster_id in party:
		if not _eligible_weights(cell_kind, accepted).has(monster_id):
			return false
		if party.size() > 1 and not DungeonPopulationCatalog.supports_group(_definitions[monster_id]):
			return false
		accepted.append(monster_id)
	_record(accepted)
	return true


func _record(party: Array[String]) -> void:
	for monster_id in party:
		_counts[monster_id] = int(_counts.get(monster_id, 0)) + 1


func _eligible_weights(cell_kind: String, party: Array[String]) -> Dictionary:
	var weights := {}
	var definitions: Array[MonsterDefinition] = []
	for monster_id in party:
		definitions.append(_definitions[monster_id])
	for monster_id: String in _weights:
		var definition: MonsterDefinition = _definitions[monster_id]
		if not DungeonPopulationCatalog.supports_cell_kind(definition, cell_kind):
			continue
		var used := int(_counts.get(monster_id, 0)) + party.count(monster_id)
		if _limits.has(monster_id) and used >= int(_limits[monster_id]):
			continue
		if not party.is_empty():
			if not DungeonPopulationCatalog.supports_group(definition):
				continue
			var proposed := definitions.duplicate()
			proposed.append(definition)
			if not MonsterCatalog.valid_encounter(proposed):
				continue
		weights[monster_id] = _weights[monster_id]
	return weights


func _prepare_danger() -> void:
	var dangers := DungeonRouteDifficulty.species_difficulties(_definitions.keys())
	if not dangers.is_empty():
		var minimum := float(dangers.values().min())
		var maximum := float(dangers.values().max())
		for id in dangers:
			_relative_danger[id] = (float(dangers[id]) - minimum) / maxf(1.0, maximum - minimum)


func _quality_weights(weights: Dictionary, quality: float) -> Dictionary:
	if quality >= 1.0:
		return weights
	if _relative_danger.is_empty():
		_prepare_danger()
	var adjusted := {}
	for id in weights:
		var danger := float(_relative_danger.get(id, 0.0))
		var factor := lerpf(1.0, clampf(quality, 0.0, 1.0) ** 2, danger)
		if factor > 0.0:
			adjusted[id] = float(weights[id]) * factor
	return adjusted if not adjusted.is_empty() else weights


func _draw(weights: Dictionary) -> String:
	var total := 0.0
	for weight in weights.values():
		total += float(weight)
	var threshold := _rng.randf() * total
	var last_id := ""
	for monster_id: String in weights:
		last_id = monster_id
		threshold -= float(weights[monster_id])
		if threshold < 0.0:
			return monster_id
	return last_id
