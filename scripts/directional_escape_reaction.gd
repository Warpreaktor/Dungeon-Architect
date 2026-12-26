extends TrapEntryReaction


func can_request(_session: GameSession, _trap: TrapDefinition, _entity: Dictionary, _cell: Vector2i, _origin: Vector2i) -> bool:
	return true


func _escape_cell_available(session: GameSession, cell: Vector2i) -> bool:
	return session.can_enter(cell) and session._find_active_entity(cell, "door").is_empty() and session._find_active_entity(cell, "monster").is_empty()


func begin(session: GameSession, trap: TrapDefinition, entity: Dictionary, cell: Vector2i, origin: Vector2i, opened_door_id: String) -> void:
	var direction: Vector2i = cell - origin
	var forward: Vector2i = cell + direction
	var forward_available: bool = _escape_cell_available(session, forward)
	session._begin_interaction(PendingInteraction.Kind.TRAP_REACTION, {
		"entity_id": str(entity["id"]), "cell": cell,
		"origin": origin, "forward": forward, "forward_available": forward_available,
		"entered": session.player_pos == cell,
		"opened_door_id": opened_door_id
	})
	session.revealed_traps[str(entity["id"])] = true
	var stat_label: String = trap.avoidance_stat_label()
	session._publish_interaction({
		"activation": "trap_reaction", "entity_id": entity["id"],
		"title": "%s!" % trap.display_name, "text": trap.trigger_message,
		"prompt": "Куда броситься?", "icon_type": "trap", "icon_id": trap.trap_id,
		"choices": {"back": "Назад (%s)" % stat_label, "forward": "Вперёд (%s)" % stat_label},
		"disabled_choices": [] if forward_available else ["forward"], "select_actor": false
	})


func resolve(session: GameSession, trap: TrapDefinition, entity: Dictionary, choice: String, _actor_index: int) -> bool:
	if choice not in ["back", "forward"]:
		return false
	var pending: Dictionary = session.pending_interaction.context.duplicate()
	var cell: Vector2i = pending["cell"]
	var origin: Vector2i = pending["origin"]
	var forward: Vector2i = pending["forward"]
	if choice == "forward" and (not pending["forward_available"] or not _escape_cell_available(session, forward)):
		return false
	if session.is_trap_disarmed(entity) or session.player_pos != (cell if pending.get("entered", false) else origin):
		return false
	session._clear_trap_choice()
	session._discard_message_event("trap_reaction", str(entity["id"]))
	session.last_event_message = ""
	session._trap_result_messages.clear()
	session._party_damage_events.clear()
	session.player_pos = cell
	if not pending.get("edge_resolved", false):
		session._activate_edge_trap(origin, cell)
	trap.activate_floor(session, entity, false)
	session.record_casualties()
	if session.is_party_defeated():
		session.steps += 1
		session._refresh_visibility()
		return true
	if choice == "back":
		session.player_pos = origin
		session._advance_movement_effects()
		session.record_casualties()
	else:
		var damage: Array[Dictionary] = session._party_damage_events.duplicate(true)
		var outcome: Array[String] = session._trap_result_messages.duplicate()
		var event_message: String = session.last_event_message
		var delta: Vector2i = forward - cell
		var accepted: Array[String] = []
		var defer := session.defer_cell_arrival
		session.defer_cell_arrival = false
		var moved: bool = session._move_by(delta.x, delta.y, accepted, null)
		session.defer_cell_arrival = defer
		if not moved:
			session._advance_movement_effects()
			session.record_casualties()
			if session.is_party_defeated() and session.has_pending_trap_choice():
				var pending_id: String = str(session.pending_interaction.context["entity_id"])
				session._discard_message_event("trap_choice", pending_id)
				session._discard_message_event("trap_reaction", pending_id)
				session._clear_trap_choice()
		damage.append_array(session._party_damage_events)
		session._party_damage_events = damage
		outcome.append_array(session._trap_result_messages)
		session._trap_result_messages = outcome
		if not event_message.is_empty():
			session._append_event_message(event_message)
	var opened_door_id: String = str(pending.get("opened_door_id", ""))
	if not opened_door_id.is_empty() and not session.is_party_defeated():
		session._activate_message_at(cell, "door_open", opened_door_id)
	session._refresh_visibility()
	return session.player_pos != origin


func supports_forecast() -> bool:
	return true
