class_name ExpeditionPreparation
extends RefCounted

const PENDING := "pending"
const READY := "ready"


static func create(session: GameSession, map_ref: DungeonMap, difficulty_id: String) -> Dictionary:
	var job := {
		"id": PlaythroughIdentity.create("generation_"), "status": PENDING,
		"map_id": map_ref.map_id, "difficulty_id": difficulty_id,
		"raid_number": session.expedition.next_raid_number,
		"seed": str(session._population_run_seed), "party": session.party_state_snapshot(),
		"map_signature": _signature(map_ref.to_dict()),
		"result": {}
	}


static func restore(raw: Variant, map_ref: DungeonMap, difficulty_id: String, raid_number: int) -> Dictionary:
	if not raw is Dictionary or map_ref == null or not PlaythroughIdentity.is_valid(raw.get("id"), "generation_"):
		return {}
	if raw.get("map_id") != map_ref.map_id or raw.get("map_signature") != _signature(map_ref.to_dict()) or raw.get("difficulty_id") != difficulty_id or not ProgressSnapshotCodec._is_integer(raw.get("raid_number")) or int(raw.raid_number) != raid_number:
		return {}
	if not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or not raw.get("party") is Dictionary or not raw.get("result") is Dictionary:
		return {}
	if not ExpeditionState._json_value(raw) or not GameSession._valid_current_party_snapshot(raw.party):
		return {}
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	if not context.restore_party_state(raw.party) or context.is_party_defeated() or not context.fallen_heroes.is_empty():
		return {}
	var result: Dictionary = raw.duplicate(true)
	if raw.get("status") == PENDING:
		if not raw.result.is_empty():
			return {}
	elif raw.get("status") == READY:
		var content := decode_content(raw.result, map_ref, int(raw.seed))
		if content.is_empty():
			return {}
		result.result = encode_content(content)
	else:
		return {}
	result.raid_number = raid_number
	return result


static func compute(request: Dictionary, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation) or not request.get("map") is Dictionary:
		return {}
	var map_ref := ExpeditionState._decode_map(request.map)
	var input := restore(request.get("job"), map_ref, str(request.get("difficulty_id", "")), int(request.get("raid_number", 0)))
	if input.is_empty() or input.status != PENDING:
		return {}
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	if not context.restore_party_state(input.party):
		return {}
	context._population_run_seed = int(input.seed)
	var destination := map_ref.copy_for_play()
	if destination == null:
		return {}
	var content := context._prepare_floor_content(destination, destination.find_entity_position("player_spawn"), cancellation, 0, false)
	if content.is_empty() or GenerationCancellation.requested(cancellation):
		return {}
	return {"job_id": input.id, "input_signature": input_signature(input), "content": encode_content(content)}


static func encode_content(content: Dictionary) -> Dictionary:
	var population: Dictionary = content.population.duplicate(true)
	for field in ["cells", "reserved_ids", "next_serial"]:
		population.erase(field)
	var rewards: Dictionary = content.rewards.duplicate(true)
	rewards.erase("cells")
	return {"population": population, "rewards": rewards, "traps": content.traps.duplicate(true)}


static func decode_content(raw: Dictionary, map_ref: DungeonMap, seed_value: int) -> Dictionary:
	if not ExpeditionState._json_value(raw) or map_ref == null:
		return {}
	for field in ["population", "rewards", "traps"]:
		var layout: Variant = raw.get(field)
		if not layout is Dictionary:
			return {}
		if layout.has("seed"):
			var expected_seed := GameSession._floor_generation_seed(seed_value, map_ref.map_id, "" if field == "population" else field)
			if layout.seed != str(expected_seed):
				return {}
	var destination := map_ref.copy_for_play()
	if destination == null:
		return {}
	var population := ProgressSnapshotCodec._decode_population(raw.get("population"), destination, {}, true)
	if population.is_empty() or not population.health.is_empty() or not population.defeated_cells.is_empty():
		return {}
	var rewards := ProgressSnapshotCodec._decode_generated_rewards(raw.get("rewards"), destination, population.instances)
	if rewards.is_empty():
		return {}
	var traps := DungeonTrapSessionLayout.restore(raw.get("traps"), destination, population, rewards, true)
	if traps.is_empty():
		return {}
	var materialized := DungeonTrapSessionLayout.materialize(destination, traps)
	if materialized == null:
		return {}
	return {"map": materialized, "population": GameSession._restore_population(destination, population), "rewards": GameSession._restore_generated_rewards(rewards), "traps": traps}


static func _signature(data: Dictionary) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true).sha256_text()


static func input_signature(job: Dictionary) -> String:
	var input := job.duplicate(true)
	input.erase("status")
	input.erase("result")
	return _signature(input)
