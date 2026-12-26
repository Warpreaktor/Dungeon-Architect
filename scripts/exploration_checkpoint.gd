class_name ExplorationCheckpoint
extends RefCounted


static func encode(session: GameSession) -> Dictionary:
	var result := {}
	if session.has_pending_encounter():
		if session.active_combat == null:
			return {}
		result["encounter"] = JSON.from_native({"monster_id": session.encounter_monster_id,
			"target": session.encounter_target, "visual_cell": session.encounter_visual_cell,
			"monster_origin": session._encounter_monster_origin, "arrival": session._encounter_arrival,
			"step_elapsed": session._player_step_elapsed})
		result["battle"] = BattleCheckpoint.encode(session.active_combat)
	if session.pending_interaction != null:
		var pending := session.pending_interaction
		var actors: Array[String] = []
		for member in pending.actors:
			actors.append(member.instance_id)
		var presentation := pending.presentation.duplicate(true)
		presentation.erase("icon")
		for card in presentation.get("actors", []):
			card.erase("portrait")
		result["interaction"] = JSON.from_native({"id": pending.id, "kind": pending.kind,
			"context": pending.context, "actors": actors, "accepted": pending.accepted,
			"opener": pending.opener.instance_id if pending.opener != null else "", "presentation": presentation})
	if session.merchant_shop_open:
		result["merchant_open"] = true
	if session.has_pending_arrival():
		result["arrival"] = JSON.from_native(session._pending_arrival)
	if session._next_interaction_id > 0:
		result["next_interaction_id"] = session._next_interaction_id
	if session.is_completed:
		result["completed"] = true
		if not session._pending_return_exit.is_empty():
			result["return_exit"] = session._pending_return_exit.duplicate(true)
	return result


static func _valid_arrival(data: Variant, session: GameSession) -> bool:
	return data is Dictionary and data.get("cell") is Vector2i and session.map_data.contains(data.cell.x, data.cell.y) and data.get("accepted") is Array and data.get("door", "") is String and data.get("edge_resolved", false) is bool


static func restore(session: GameSession, raw: Variant) -> bool:
	if not raw is Dictionary or session.map_data == null:
		return false
	if raw.has("next_interaction_id"):
		if not ProgressSnapshotCodec._is_integer(raw.next_interaction_id) or int(raw.next_interaction_id) < 0:
			return false
		session._next_interaction_id = int(raw.next_interaction_id)
	if raw.has("completed"):
		if raw.completed != true:
			return false
		session.is_completed = true
		if raw.has("return_exit"):
			if not raw.return_exit is Dictionary or session._stairs_history.is_empty() or session.player_pos != session.map_data.find_entity_position("player_spawn") or raw.return_exit.get("type") != "stairs_up" or DungeonMap.exit_target_id(raw.return_exit) != str(session._stairs_history.back().from):
				return false
			session._pending_return_exit = raw.return_exit.duplicate(true)
		if session.current_exit().is_empty():
			return false
	if raw.has("arrival"):
		var arrival: Variant = JSON.to_native(raw.arrival, false)
		if not _valid_arrival(arrival, session):
			return false
		session._pending_arrival = arrival
		session._checkpoint_after_arrival = true
	if raw.has("encounter"):
		var encounter: Variant = JSON.to_native(raw.encounter, false)
		if not encounter is Dictionary or not encounter.get("monster_id") is String or not encounter.get("target") is Vector2i or not encounter.get("visual_cell") is Vector2 or not encounter.get("monster_origin") is Vector2i or not encounter.get("arrival") is Dictionary or not encounter.get("step_elapsed") is float:
			return false
		if session._monster_entity(encounter.monster_id).is_empty() or session.removed_entities.has(encounter.monster_id) or not session.map_data.contains(encounter.target.x, encounter.target.y) or encounter.step_elapsed < 0.0 or encounter.step_elapsed > GameSession.PLAYER_STEP_SECONDS or (not encounter.arrival.is_empty() and not _valid_arrival(encounter.arrival, session)) or raw.has("interaction") or raw.has("arrival") or session.is_completed:
			return false
		session.encounter_monster_id = encounter.monster_id
		session.encounter_target = encounter.target
		session.encounter_visual_cell = encounter.visual_cell
		session._encounter_monster_origin = encounter.monster_origin
		session._encounter_arrival = encounter.arrival
		session._player_step_elapsed = encounter.step_elapsed
		session.active_combat = BattleCheckpoint.restore(raw.get("battle"), session)
		if session.active_combat == null:
			return false
	elif raw.has("battle"):
		return false
	if raw.has("interaction"):
		var data: Variant = JSON.to_native(raw.interaction, false)
		if not data is Dictionary or not data.get("id") is int or data.id <= 0 or data.id > session._next_interaction_id or not data.get("kind") is int or data.kind < 0 or data.kind > PendingInteraction.Kind.MERCHANT or not data.get("context") is Dictionary or not data.get("presentation") is Dictionary or not data.get("actors") is Array or not data.get("accepted") is Array or not data.get("opener") is String or raw.has("arrival"):
			return false
		var pending := PendingInteraction.new(data.id, data.kind, data.context)
		var by_id := {}
		for member in session.party:
			by_id[member.instance_id] = member
		for id in data.actors:
			if not by_id.has(id) or pending.actors.has(by_id[id]):
				return false
			pending.actors.append(by_id[id])
		if not data.opener.is_empty():
			if not by_id.has(data.opener):
				return false
			pending.opener = by_id[data.opener]
		pending.accepted.assign(data.accepted)
		pending.presentation = data.presentation
		if pending.presentation.get("interaction_id") != pending.id or pending.context.get("entity_id") != pending.presentation.get("entity_id"):
			return false
		var cards: Array = pending.presentation.get("actors", [])
		var members := pending.actors if not pending.actors.is_empty() else session._living_party_members()
		if cards.size() > members.size():
			return false
		for index in range(cards.size()):
			if not cards[index] is Dictionary:
				return false
			cards[index]["portrait"] = members[index].definition.portrait
		if pending.kind == PendingInteraction.Kind.ENERGY_SOURCE:
			var entity := session._reachable_energy_source(str(pending.context.get("entity_id", "")))
			if entity.is_empty():
				return false
			var settings := EnergySourceCatalog.settings(entity.properties)
			var profile := EnergySourceCatalog.definition(str(settings.get("profile_id", "")))
			if profile == null:
				return false
			pending.presentation["icon"] = profile.icon
		if pending.kind == PendingInteraction.Kind.MERCHANT:
			var merchant := session._merchant_at_player()
			if merchant.is_empty() or pending.context.get("entity_id") != merchant.id or pending.context.get("cell") != session.player_pos or pending.presentation.get("choices") != {"visit_shop": "Да", "cancel": "Нет"} or not pending.actors.is_empty():
				return false
			pending.presentation["icon_type"] = "merchant"
			pending.presentation["activation"] = "merchant_choice"
		session.pending_interaction = pending
	if raw.has("merchant_open"):
		if raw.merchant_open != true or raw.has("interaction") or raw.has("arrival") or raw.has("encounter") or session._merchant_at_player().is_empty() or session._merchant_shop.is_empty():
			return false
		session.merchant_shop_open = true
	return true
