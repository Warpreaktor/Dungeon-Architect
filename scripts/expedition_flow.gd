class_name ExpeditionFlow
extends RefCounted


static func _command(session: GameSession, expected_revision: int, required_stage: String) -> bool:
	return session != null and session.playthrough_category() == PlaythroughCategory.ADVENTURE and session.expedition != null and session.expedition.revision == expected_revision and session.expedition.stage == required_stage and not session.expedition.needs_difficulty()


static func confirm_difficulty(session: GameSession, expected_revision: int, difficulty_id: String) -> bool:
	if session == null or session.playthrough_category() != PlaythroughCategory.ADVENTURE or session.expedition == null or session.expedition.revision != expected_revision or session.adventure_profile == null or session.adventure_profile.difficulty_settings.profile(difficulty_id) == null or session.map_data != null:
		return false
	return session.expedition._confirm_difficulty(difficulty_id)


static func can_hire(session: GameSession, expected_revision: int, hero_id: String) -> bool:
	if not _command(session, expected_revision, ExpeditionState.HIRE) or session.map_data != null:
		return false
	var profile := session.adventure_profile
	if profile == null or session.party.size() >= profile.max_party_size or not profile.is_hero_available(hero_id):
		return false
	for member in session.party:
		if member.definition.hero_id == hero_id:
			return false
	var price := profile.hire_price(hero_id)
	if price < 0 or session.gold < price:
		return false
	return true


static func hire(session: GameSession, expected_revision: int, hero_id: String) -> bool:
	if not can_hire(session, expected_revision, hero_id) or not session._append_party_member(hero_id):
		return false
	session.gold -= session.adventure_profile.hire_price(hero_id)
	return true


static func finish_hiring(session: GameSession, expected_revision: int) -> bool:
	if not _command(session, expected_revision, ExpeditionState.HIRE) or session.is_party_defeated() or session.map_data != null:
		return false
	if not session.expedition.has_offers() and not session.expedition._ensure_offer_request(session.adventure_profile):
		return false
	return session.expedition._transition(ExpeditionState.SELECTION if session.expedition.has_offers() else ExpeditionState.OFFERS)


static func offer_geometry_job(session: GameSession) -> Dictionary:
	if session == null or session.expedition == null or not _command(session, session.expedition.revision, ExpeditionState.OFFERS):
		return {}
	var state := session.expedition
	return AdventureGeometryAdapter.prepare(state.offer_request(), state.expedition_id, state.next_raid_number, state.revision)


static func publish_offer_geometry(session: GameSession, result: Dictionary) -> bool:
	if session == null or session.expedition == null or not result.get("ok", false):
		return false
	var state := session.expedition
	if result.get("expedition_id") != state.expedition_id or result.get("raid_number") != state.next_raid_number or result.get("revision") != state.revision or result.get("request") != state.offer_request():
		return false
	if not result.get("maps") is Array[DungeonMap]:
		return false
	return publish_offers(session, state.revision, result.maps, true)


static func publish_offers(session: GameSession, expected_revision: int, maps: Array[DungeonMap], require_passport: bool = false) -> bool:
	if not _command(session, expected_revision, ExpeditionState.OFFERS) or session.adventure_profile == null:
		return false
	var state := session.expedition
	var request := state.offer_request()
	if request.is_empty() or maps.size() != int(request.count):
		return false
	var variants: Array = request.get("variants", [])
	var resolved_variants := variants.duplicate(true)
	for index in range(maps.size()):
		var map_ref := maps[index]
		if not ExpeditionState._request_accepts_map(map_ref, request):
			return false
		if require_passport or map_ref.metadata.has(AdventureOfferPassport.METADATA_KEY):
			if index >= variants.size():
				return false
			var snapshot := map_ref.to_dict()
			var expected_id := AdventureOfferPassport.offer_id(state.expedition_id, state.next_raid_number, index)
			if AdventureOfferPassport.matches_variant(snapshot, variants[index], expected_id):
				continue
			var resolved := AdventureOfferParameters.resolve_materials(variants[index])
			if resolved.is_empty() or not AdventureOfferPassport.matches_variant(snapshot, resolved, expected_id):
				return false
			resolved_variants[index] = resolved
	if not state._publish_offers(maps):
		return false
	if request.has("variants"):
		state._offer_request["variants"] = resolved_variants
	return true


static func confirm_selection(session: GameSession, expected_revision: int, map_id: String, requested_difficulty: Variant = null) -> bool:
	if not _command(session, expected_revision, ExpeditionState.SELECTION):
		return false
	var state := session.expedition
	if requested_difficulty != null and requested_difficulty != state.difficulty_id:
		return false
	var offered := state.offered_map(map_id)
	if offered == null:
		return false
	var job := state._generation
	var difficulty_id := state.difficulty_id
	if not job.is_empty() and state.selected_map_id == map_id:
		difficulty_id = state.selected_difficulty_id
	else:
		job = ExpeditionPreparation.create(session, offered, difficulty_id)
		if job.is_empty():
			return false
	var shop := _prepared_shop(session)
	if shop.is_empty() or not state._set_selection(offered, difficulty_id):
		return false
	state._generation = job
	state._shop = shop
	return state._transition(ExpeditionState.PREPARATION)


static func back(session: GameSession, expected_revision: int, target: String) -> bool:
	if session == null or session.playthrough_category() != PlaythroughCategory.ADVENTURE or session.expedition == null or session.expedition.revision != expected_revision or session.expedition.needs_difficulty() or session.map_data != null:
		return false
	if target == ExpeditionState.HIRE and session.expedition.stage in [ExpeditionState.OFFERS, ExpeditionState.SELECTION, ExpeditionState.PREPARATION]:
		return session.expedition._transition(target)
	if target == ExpeditionState.SELECTION and session.expedition.stage == ExpeditionState.PREPARATION:
		return session.expedition._transition(target)
	return false


static func _prepared_shop(session: GameSession) -> Dictionary:
	var state := session.expedition
	var shop := state.shop_snapshot()
	if not shop.initialized:
		shop = AdventureShopGenerator.generate(session.adventure_shop_assortment(), state.shop_seed(), session.adventure_profile.shop_profile.price_context)
		shop = ExpeditionShopState.restore(shop, state.shop_seed())
	return shop if not shop.is_empty() and _shop_disjoint(session, shop) else {}


static func ensure_shop(session: GameSession, expected_revision: int) -> bool:
	if not _command(session, expected_revision, ExpeditionState.PREPARATION) or session.expedition.selected_map_id.is_empty() or session.expedition.shop_snapshot().initialized:
		return false
	var shop := _prepared_shop(session)
	if shop.is_empty():
		return false
	session.expedition._shop = shop
	return true


static func _shop_disjoint(session: GameSession, shop: Dictionary) -> bool:
	for section in ["stock", "buyback"]:
		for entry: Dictionary in shop.get(section, []):
			for instance: Dictionary in entry.instances:
				if session.item_instance(instance.instance_id) != null:
					return false
	return true


static func publish_generation(session: GameSession, expected_revision: int, result: Dictionary) -> bool:
	if not _command(session, expected_revision, ExpeditionState.PREPARATION):
		return false
	var state := session.expedition
	var job := state._generation
	if not ExpeditionPreparation.matches_result(job, result, state.expedition_id, state.selected_map_id, state.selected_difficulty_id, state.next_raid_number):
		return false
	var content := ExpeditionPreparation.decode_job_content(job, result.content, state.selected_map())
	if content.is_empty():
		return false
	job["status"] = ExpeditionPreparation.READY
	job["result"] = ExpeditionPreparation.encode_content(content)
	return true


static func begin_exploration(session: GameSession, expected_revision: int, cancellation: GenerationCancellation = null) -> bool:
	if not _command(session, expected_revision, ExpeditionState.PREPARATION) or session.map_data != null or session.is_party_defeated() or GenerationCancellation.requested(cancellation):
		return false
	var selected := session.expedition.selected_map()
	if selected == null:
		return false
	var state := session.expedition
	var job := state._generation
	if not ExpeditionPreparation.valid_input(job, state.expedition_id, selected.map_id, state.selected_difficulty_id, state.next_raid_number):
		return false
	var prepared := {}
	if job.get("status") == ExpeditionPreparation.READY:
		prepared = ExpeditionPreparation.decode_job_content(job, job.result, selected)
	elif job.get("status") == ExpeditionPreparation.PENDING:
		var result := ExpeditionPreparation.compute(session.expedition.generation_request(), cancellation)
		if ExpeditionPreparation.matches_result(job, result, state.expedition_id, state.selected_map_id, state.selected_difficulty_id, state.next_raid_number):
			prepared = ExpeditionPreparation.decode_job_content(job, result.content, selected)
	if prepared.is_empty() or not session._enter_map(selected, cancellation, prepared):
		return false
	session.expedition._active_progression = job.get("progression", {}).duplicate(true)
	session.expedition._generation.clear()
	session.expedition._retain_selected_offer()
	return session.expedition._transition(ExpeditionState.EXPLORATION)


static func credit_exit(session: GameSession, expected_revision: int, statistics: Dictionary = {}) -> bool:
	if not _command(session, expected_revision, ExpeditionState.EXPLORATION) or session.is_party_defeated() or not session._adventure_safe_boundary() or not session.is_completed or session.map_data == null or session.map_data.map_id != session.expedition.selected_map_id:
		return false
	if not session._adventure_boss_defeated():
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
