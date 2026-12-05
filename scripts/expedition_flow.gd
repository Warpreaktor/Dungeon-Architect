class_name ExpeditionFlow
extends RefCounted


static func _command(session: GameSession, expected_revision: int, required_stage: String) -> bool:
	return session != null and session.playthrough_category() == PlaythroughCategory.ADVENTURE and session.expedition != null and session.expedition.revision == expected_revision and session.expedition.stage == required_stage


static func finish_hiring(session: GameSession, expected_revision: int) -> bool:
	if not _command(session, expected_revision, ExpeditionState.HIRE) or session.is_party_defeated() or session.map_data != null:
		return false
	return session.expedition._transition(ExpeditionState.OFFERS if session.expedition.offers().is_empty() else ExpeditionState.SELECTION)


static func publish_offers(session: GameSession, expected_revision: int, maps: Array[DungeonMap]) -> bool:
	if not _command(session, expected_revision, ExpeditionState.OFFERS) or session.adventure_profile == null or maps.size() != session.adventure_profile.offer_count:
		return false
	for map_ref in maps:
		if map_ref == null or not session.adventure_profile.size_profile.accepts_size(Vector2i(map_ref.width, map_ref.height)):
			return false
	return session.expedition._publish_offers(maps)


static func confirm_selection(session: GameSession, expected_revision: int, map_id: String, difficulty_id: String) -> bool:
	if not _command(session, expected_revision, ExpeditionState.SELECTION):
		return false
	if not session.expedition._set_selection(session.expedition.offered_map(map_id), difficulty_id):
		return false
	return session.expedition._transition(ExpeditionState.PREPARATION)


static func back(session: GameSession, expected_revision: int, target: String) -> bool:
	if session == null or session.playthrough_category() != PlaythroughCategory.ADVENTURE or session.expedition == null or session.expedition.revision != expected_revision or session.map_data != null:
		return false
	if target == ExpeditionState.HIRE and session.expedition.stage in [ExpeditionState.OFFERS, ExpeditionState.SELECTION, ExpeditionState.PREPARATION]:
		return session.expedition._transition(target)
	if target == ExpeditionState.SELECTION and session.expedition.stage == ExpeditionState.PREPARATION:
		return session.expedition._transition(target)
	return false


static func begin_exploration(session: GameSession, expected_revision: int, cancellation: GenerationCancellation = null) -> bool:
	if not _command(session, expected_revision, ExpeditionState.PREPARATION) or session.map_data != null or session.is_party_defeated():
		return false
	var selected := session.expedition.selected_map()
	if selected == null:
		return false
	var entered := session._enter_map(selected, cancellation)
	if not entered:
		return false
	return session.expedition._transition(ExpeditionState.EXPLORATION)


static func credit_exit(session: GameSession, expected_revision: int, statistics: Dictionary = {}) -> bool:
	if not _command(session, expected_revision, ExpeditionState.EXPLORATION) or session.is_party_defeated() or not session._adventure_safe_boundary() or not session.is_completed or session.map_data == null or session.map_data.map_id != session.expedition.selected_map_id:
		return false
	var exit := session.current_exit()
	if exit.is_empty() or not DungeonMap.exit_target_id(exit).is_empty():
		return false
	return session.expedition._credit(statistics)


static func next_raid(session: GameSession, expected_revision: int) -> bool:
	if not _command(session, expected_revision, ExpeditionState.CREDIT) or not session._adventure_safe_boundary() or session.is_party_defeated():
		return false
	if not session.expedition._next_raid():
		return false
	session._clear_adventure_world()
	return true
