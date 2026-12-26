extends TrapDefinition


func valid_state(state: Dictionary) -> bool:
	return state.is_empty() or (state.size() == 1 and ProgressSnapshotCodec._is_integer(state.get("uses")) and state.uses >= 0)


func on_disarmed(session: GameSession, entity: Dictionary, _actor: HeroState) -> void:
	session.set_trap_instance_state(self, str(entity.id), {"uses": 0})


func interact_controlled(session: GameSession, entity: Dictionary) -> bool:
	var state := session.trap_instance_state(str(entity.id))
	state.uses = int(state.get("uses", 0)) + 1
	return session.set_trap_instance_state(self, str(entity.id), state)
