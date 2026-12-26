extends TrapDefinition


func valid_state(state: Dictionary) -> bool:
	return state.is_empty() or (state.size() == 1 and ProgressSnapshotCodec._is_integer(state.get("hits")) and state.hits > 0)


func on_failure(target: HeroState, state: Dictionary) -> Array[String]:
	state["hits"] = int(state.get("hits", 0)) + 1
	target.take_damage(int(state.hits))
	return ["Истощение"]
