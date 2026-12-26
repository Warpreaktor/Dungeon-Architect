extends TrapEntryReaction


func can_request(_session: GameSession, _trap: TrapDefinition, _entity: Dictionary, _cell: Vector2i, _origin: Vector2i) -> bool:
	return true


func begin(session: GameSession, trap: TrapDefinition, entity: Dictionary, cell: Vector2i, origin: Vector2i, opened_door_id: String) -> void:
	session.revealed_traps[str(entity.id)] = true
	session._begin_interaction(PendingInteraction.Kind.TRAP_REACTION, {
		"entity_id": str(entity.id), "cell": cell, "origin": origin, "door": opened_door_id
	})
	session._publish_interaction({
		"activation": "trap_reaction", "entity_id": str(entity.id), "text": trap.display_name,
		"choices": {"reset": "Сбросить"}, "select_actor": false
	})


func resolve(session: GameSession, trap: TrapDefinition, entity: Dictionary, choice: String, _actor_index: int) -> bool:
	if choice != "reset":
		return false
	var context := session.pending_interaction.context
	session._clear_trap_choice()
	session._discard_message_event("trap_reaction", str(entity.id))
	TrapExecutor.disarm(session, trap, entity, session.hero)
	session.player_pos = context.cell
	return session._finish_cell_arrival(context.cell, context.door, [], context.origin)
