class_name ExpeditionState
extends RefCounted

const HIRE := "hire"
const OFFERS := "offers"
const SELECTION := "selection"
const PREPARATION := "preparation"
const EXPLORATION := "exploration"
const CREDIT := "credit"
const RESULT := "result"
const MAX_NAME_LENGTH := 64
const NAME_GROUPS := ["Команда", "Отряд", "Орден", "Братство", "Гильдия", "Лига", "Союз", "Артель", "Банда", "Группа"]
const NAME_PATTERNS := [
	[NAME_GROUPS,
		["расколотого", "забытого", "последнего", "проклятого", "ржавого", "дырявого", "счастливого", "непокорного", "скрипучего", "потерянного", "запасного", "золотого"],
		["щита", "фонаря", "сапога", "ключа", "котелка", "гоблина", "короля", "скелета", "сундука", "факела", "колокола", "шлема"]],
	[NAME_GROUPS,
		["треснувшей", "забытой", "золотой", "кривой", "проклятой", "счастливой", "ржавой", "дырявой", "последней", "непокорной"],
		["короны", "монеты", "кости", "кружки", "лопаты", "крысы", "бороды", "карты", "каски", "подковы"]],
	[NAME_GROUPS,
		["бесстрашных", "непутёвых", "весёлых", "подозрительных", "вечно голодных", "неутомимых", "заблудших", "отважных", "сонных", "упрямых"],
		["копателей", "бродяг", "искателей", "грибников", "героев", "проходчиков", "счастливчиков", "авантюристов", "сокровищеискателей", "выживших"]],
	[["Бесстрашные", "Лихие", "Сумрачные", "Неунывающие", "Голодные", "Подземные", "Заблудшие", "Бородатые", "Неугомонные", "Непобедимые", "Счастливые", "Подозрительные"],
		["бродяги", "копатели", "рыцари", "грибники", "авантюристы", "счастливчики", "разбойники", "проходчики", "герои", "выживальщики"]],
	[NAME_GROUPS,
		["весёлых и находчивых", "смелых и голодных", "живых и невредимых", "быстрых и лохматых", "бодрых и упорных", "вечно заблудших", "почти героев", "искателей неприятностей", "любителей сундуков", "противников лестниц"]],
]

var expedition_id: String
var _expedition_name: String = ""
var expedition_name: String:
	get:
		return _expedition_name if not _expedition_name.is_empty() else default_name(expedition_id)
var _started_at: int = 0
var started_at: int:
	get:
		return _started_at
var _stage: String = HIRE
var stage: String:
	get:
		return _stage
var _revision: int = 0
var revision: int:
	get:
		return _revision
var _offers: Array[Dictionary] = []
var _offer_request: Dictionary = {}
var _generation: Dictionary = {}
var _unlocked_traps: Array[String] = []
var _active_progression: Dictionary = {}
var _shop: Dictionary = {}
var _pending_hires: Dictionary = {}
var _departure_confirmed := false
var departure_confirmed: bool:
	get:
		return _departure_confirmed
var random := RandomNumberGenerator.new()
var _difficulty_id: String = ""
var difficulty_id: String:
	get:
		return _difficulty_id
var _legacy_difficulty: bool = false
var _selected_difficulty_id: String = ""
var selected_difficulty_id: String:
	get:
		return _selected_difficulty_id
var _selected_map: Dictionary = {}
var _retired_armament_selected_entities: Array = []
var _retired_armament_selected_signature: String = ""
var _history: Array[Dictionary] = []
var _raid_statistics: Dictionary = {}
var _statistics_context: Dictionary = AdventureExpeditionStatistics.new_context()
var history: Array[Dictionary]:
	get:
		var records := _history.duplicate(true)
		for record in records:
			record["result"] = "completed"
		return records
var completed_count: int:
	get:
		return _history.size()
var next_raid_number: int:
	get:
		return completed_count + 1
var selected_map_id: String:
	get:
		return str(_selected_map.get("id", ""))


static func create(seed_value: Variant = null) -> ExpeditionState:
	if seed_value != null and not seed_value is int:
		return null
	var result := ExpeditionState.new()
	result.expedition_id = PlaythroughIdentity.create("expedition_")
	result._expedition_name = default_name(result.expedition_id)
	result._started_at = int(Time.get_unix_time_from_system())
	if seed_value == null:
		result.random.randomize()
	else:
		result.random.seed = seed_value
	return result


static func valid_stage(value: Variant) -> bool:
	return value is String and value in [HIRE, OFFERS, SELECTION, PREPARATION, EXPLORATION, CREDIT, RESULT]


func has_defeated_boss() -> bool:
	for record in _history:
		if int(record.statistics.get("bosses_defeated", 0)) > 0:
			return true
	return "first_boss" in _statistics_context.get("achievement_ids", [])


func needs_difficulty() -> bool:
	return _difficulty_id.is_empty()


func record_difficulty_id() -> String:
	return "" if _legacy_difficulty else _difficulty_id


static func default_name(id: String) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	var pattern: Array = NAME_PATTERNS[rng.randi_range(0, NAME_PATTERNS.size() - 1)]
	var words := PackedStringArray()
	for pool: Array in pattern:
		words.append(pool[rng.randi_range(0, pool.size() - 1)])
	return " ".join(words)


static func valid_name(value: Variant) -> bool:
	if not value is String or value.strip_edges().is_empty() or value.length() > MAX_NAME_LENGTH or value != value.strip_edges():
		return false
	for index in range(value.length()):
		var code: int = value.unicode_at(index)
		if code < 32 or (code >= 127 and code <= 159) or code in [0x2028, 0x2029]:
			return false
	return true


func _confirm_difficulty(id: String, requested_name: String = "") -> bool:
	if not needs_difficulty() or id.is_empty() or not _history.is_empty() or not _selected_map.is_empty() or _stage not in [HIRE, OFFERS, SELECTION]:
		return false
	var name := expedition_name if requested_name.is_empty() else requested_name.strip_edges()
	if not valid_name(name):
		return false
	_expedition_name = name
	_difficulty_id = id
	_revision += 1
	return true


func _difficulty_matches_history() -> bool:
	if _legacy_difficulty:
		return not _difficulty_id.is_empty()
	if not _selected_difficulty_id.is_empty() and _selected_difficulty_id != _difficulty_id:
		return false
	for record in _history:
		if record.difficulty_id != _difficulty_id:
			return false
	return not _difficulty_id.is_empty() or (_history.is_empty() and _selected_map.is_empty() and _stage in [HIRE, OFFERS, SELECTION])


func _restore_difficulty(raw: Dictionary, settings: AdventureDifficultySettings) -> bool:
	if settings == null or settings.profiles.is_empty():
		return false
	if raw.has("difficulty_id") or raw.has("legacy_difficulty"):
		if not raw.get("difficulty_id") is String or not raw.get("legacy_difficulty") is bool:
			return false
		_difficulty_id = raw.difficulty_id
		_legacy_difficulty = raw.legacy_difficulty
		return _difficulty_matches_history() and (needs_difficulty() or settings.profile(_difficulty_id) != null)
	var ids: Array[String] = []
	for record in _history:
		ids.append(record.difficulty_id)
	if not _selected_difficulty_id.is_empty():
		ids.append(_selected_difficulty_id)
	if ids.is_empty():
		return true
	for id in ids:
		if settings.profile(id) != null:
			_difficulty_id = id
	if _difficulty_id.is_empty():
		_difficulty_id = settings.profiles[0].difficulty_id
	_legacy_difficulty = ids.any(func(id: String) -> bool: return id != _difficulty_id)
	return _difficulty_matches_history()


func _set_selection(map_ref: DungeonMap, difficulty_id: String) -> bool:
	if _stage != SELECTION or needs_difficulty() or map_ref == null or difficulty_id.strip_edges().is_empty() or map_ref.map_id.is_empty():
		return false
	if difficulty_id != _difficulty_id and not (_legacy_difficulty and map_ref.map_id == selected_map_id and difficulty_id == _selected_difficulty_id):
		return false
	var data: Dictionary = {}
	for offer in _offers:
		if offer.id == map_ref.map_id:
			data = offer
			break
	if data.is_empty() or _decode_map(data) == null:
		return false
	if selected_map_id != map_ref.map_id or selected_difficulty_id != difficulty_id:
		_generation.clear()
		_retired_armament_selected_entities.clear()
		_retired_armament_selected_signature = ""
	_selected_map = data
	_selected_difficulty_id = difficulty_id
	return true


func selected_map() -> DungeonMap:
	if not _selected_map.has("width"):
		return null
	var result := _decode_map(_selected_map)
	if result != null and not _retired_armament_selected_entities.is_empty():
		result._retired_armament_previous_entities = _retired_armament_selected_entities.duplicate(true)
		result._retired_armament_current_signature = _retired_armament_selected_signature
	return result


func _clear_selection() -> void:
	_selected_map = {}
	_retired_armament_selected_entities.clear()
	_retired_armament_selected_signature = ""
	_selected_difficulty_id = ""
	_generation.clear()
	_active_progression.clear()


func active_progression() -> Dictionary:
	return _active_progression.duplicate(true)


func next_offers_seed() -> int:
	return _raid_seed("offers", next_raid_number)


func offer_request() -> Dictionary:
	return _offer_request.duplicate(true)


func last_completed_size() -> Vector2i:
	if _history.is_empty():
		return Vector2i.ZERO
	var entry := history_detail(_history.back())
	return Vector2i(int(entry.get("width", 0)), int(entry.get("height", 0)))


func _ensure_offer_request(profile: AdventureProfile) -> bool:
	if not _offer_request.is_empty():
		return _ensure_offer_variants(profile)
	if profile == null or profile.size_profile == null or profile.offer_count < 1:
		return false
	var bounds := profile.size_profile.range_after(last_completed_size())
	if bounds.is_empty():
		return false
	var lower: Vector2i = bounds.min_size
	var upper: Vector2i = bounds.max_size
	var request := {"seed": str(next_offers_seed()), "count": profile.offer_count,
		"min_size": [lower.x, lower.y], "max_size": [upper.x, upper.y], "size_policy": AdventureOfferParameters.SIZE_POLICY_BOUNDS}
	var variants := AdventureOfferParameters.choose(request, profile.offer_profile)
	if variants.is_empty():
		return false
	request["variants"] = variants
	_offer_request = request
	return true


func _ensure_offer_variants(profile: AdventureProfile) -> bool:
	if _offer_request.has("variants"):
		return true
	if profile == null:
		return false
	var variants := AdventureOfferParameters.choose(_offer_request, profile.offer_profile)
	if variants.is_empty():
		return false
	_offer_request["variants"] = variants
	return true


func _restore_offer_request(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	if raw.is_empty():
		return not _offers.any(AdventureOfferPassport.is_sealed)
	if not AdventureOfferParameters.valid_request(raw) or int(raw.seed) != _cycle_seed("offers"):
		return false
	var compact: bool = _selection_locked() and _offers.size() == 1 and _offers[0].id == selected_map_id
	if not _offers.is_empty() and _offers.size() != int(raw.count) and not compact:
		return false
	for offer in _offers:
		if offer.width < raw.min_size[0] or offer.height < raw.min_size[1] or offer.width > raw.max_size[0] or offer.height > raw.max_size[1]:
			return false
	_offer_request = raw.duplicate(true)
	_offer_request.count = int(raw.count)
	for key in ["min_size", "max_size"]:
		_offer_request[key] = [int(raw[key][0]), int(raw[key][1])]
	if raw.has("variants"):
		var frozen := not _offers.is_empty() and _offers.all(AdventureOfferPassport.is_sealed)
		var variants := AdventureOfferParameters.restore(_offer_request, raw.variants, frozen)
		if variants.is_empty():
			return false
		_offer_request["variants"] = variants
		var raid := completed_count if stage == CREDIT else next_raid_number
		for index in range(_offers.size()):
			var offer := _offers[index]
			var variant_index := index
			if compact:
				variant_index = -1
				for candidate in range(variants.size()):
					if offer.id == AdventureOfferPassport.offer_id(expedition_id, raid, candidate):
						variant_index = candidate
						break
				if variant_index < 0:
					if AdventureOfferPassport.is_sealed(offer):
						return false
					continue
			var expected_id := AdventureOfferPassport.offer_id(expedition_id, raid, variant_index)
			if AdventureOfferPassport.is_sealed(offer) or (offer.id == expected_id and variants[variant_index].has("name")):
				if not AdventureOfferPassport.matches_variant(offer, variants[variant_index], expected_id):
					return false
	elif _offers.any(AdventureOfferPassport.is_sealed):
		return false
	return true


static func _request_accepts_map(map_ref: DungeonMap, request: Dictionary) -> bool:
	return map_ref != null and map_ref.width >= request.min_size[0] and map_ref.height >= request.min_size[1] and map_ref.width <= request.max_size[0] and map_ref.height <= request.max_size[1]


func _cycle_seed(domain: String) -> int:
	var raid := completed_count if stage == CREDIT else next_raid_number
	return _raid_seed(domain, raid)


func _raid_seed(domain: String, raid: int) -> int:
	return ("%d:%s:%d" % [random.seed, domain, raid]).sha256_text().left(15).hex_to_int()


func shop_seed() -> int:
	return _cycle_seed("shop")


func shop_snapshot() -> Dictionary:
	return _shop.duplicate(true) if not _shop.is_empty() else ExpeditionShopState.empty(shop_seed())


func generation_request() -> Dictionary:
	if _generation.is_empty():
		return {}
	return ExpeditionPreparation.request(_generation)


func has_offers() -> bool:
	return not _offers.is_empty()


func offers() -> Array[Dictionary]:
	return _offers.duplicate(true)


func offer_passports() -> Array[Dictionary]:
	var passports: Array[Dictionary] = []
	for offer in _offers:
		var passport := AdventureOfferPassport.describe(offer)
		if passport.is_empty() and not AdventureOfferPassport.is_sealed(offer):
			passport = AdventureOfferPassport.describe_legacy(offer)
		if not passport.is_empty():
			passports.append(passport)
	return passports


func offered_map(map_id: String) -> DungeonMap:
	for offer in _offers:
		if offer.id == map_id:
			return _decode_map(offer)
	return null


func _transition(target: String) -> bool:
	var allowed := {
		HIRE: [OFFERS, SELECTION], OFFERS: [SELECTION],
		SELECTION: [PREPARATION], PREPARATION: [EXPLORATION],
		EXPLORATION: [CREDIT, RESULT], CREDIT: [HIRE], RESULT: []
	}
	if not target in allowed[_stage]:
		return false
	if _stage == HIRE:
		_pending_hires.clear()
	_stage = target
	if target != PREPARATION:
		_departure_confirmed = false
	_revision += 1
	return true


func _publish_offers(maps: Array[DungeonMap]) -> bool:
	if _stage != OFFERS or not _offers.is_empty() or maps.is_empty():
		return false
	var snapshots: Array[Dictionary] = []
	var seen := {}
	for record in _history:
		seen[record.map_id] = true
	for map_ref in maps:
		if map_ref == null or seen.has(map_ref.map_id):
			return false
		var data := map_ref.to_dict().duplicate(true)
		if _decode_map(data) == null or (AdventureOfferPassport.is_sealed(data) and not DungeonGenerationValidator.validate_skeleton(map_ref).ok):
			return false
		seen[map_ref.map_id] = true
		snapshots.append(data)
	_offers = snapshots
	return _transition(SELECTION)


func _retain_selected_offer() -> void:
	if not _selected_map.is_empty():
		_offers.assign([_selected_map])


func _selection_locked() -> bool:
	return stage in [EXPLORATION, CREDIT, RESULT]


func _credit(statistics: Dictionary) -> bool:
	if _stage != EXPLORATION or selected_map_id.is_empty() or not AdventureRaidStatistics.valid_summary(statistics):
		return false
	for record in _history:
		if record.map_id == selected_map_id:
			return false
	if not _transition(CREDIT):
		return false
	_history.append({"raid_number": next_raid_number, "map_id": selected_map_id, "difficulty_id": selected_difficulty_id, "result": "completed", "statistics": statistics.duplicate(true)})
	_raid_statistics.clear()
	return true


func _compact_credit() -> void:
	var record: Dictionary = _history.back()
	var statistics: Dictionary = record.statistics
	if not statistics.has("version") and _selected_map.has("width"):
		var passport := AdventureOfferPassport.describe(_selected_map)
		if passport.is_empty():
			passport = AdventureOfferPassport.describe_legacy(_selected_map)
		statistics["map_name"] = str(_selected_map.get("name", ""))
		statistics["width"] = int(_selected_map.width)
		statistics["height"] = int(_selected_map.height)
		statistics["theme_id"] = str(passport.get("theme_id", DungeonMap.DEFAULT_THEME))
		statistics["architecture_id"] = str(passport.get("architecture_id", ""))
		statistics["tier_id"] = str(_active_progression.get("tier_id", ""))
	_selected_map = {"id": record.map_id}
	_offers.clear()
	_offer_request.clear()
	_shop.clear()
	_generation.clear()
	_active_progression.clear()
	_raid_statistics.clear()


func is_compact_credit() -> bool:
	return stage == CREDIT and not _history.is_empty() and _selected_map == {"id": _history.back().map_id} and selected_difficulty_id == _history.back().difficulty_id and _offers.is_empty() and _offer_request.is_empty() and _generation.is_empty() and _shop.is_empty() and _active_progression.is_empty() and _raid_statistics.is_empty()


func raid_statistics() -> Dictionary:
	return _raid_statistics.duplicate(true)


func _next_raid() -> bool:
	if _stage != CREDIT or not _transition(HIRE):
		return false
	_offers.clear()
	_offer_request.clear()
	_shop.clear()
	_raid_statistics.clear()
	_clear_selection()
	return true


func to_snapshot() -> Dictionary:
	var result := {
		"expedition_id": expedition_id,
		"expedition_name": expedition_name,
		"started_at": started_at,
		"stage": stage,
		"revision": revision,
		"pending_hires": _pending_hires.duplicate(),
		"offers": offers(),
		"offer_request": offer_request(),
		"generation": _generation.duplicate(true),
		"unlocked_traps": _unlocked_traps.duplicate(),
		"shop": shop_snapshot(),
		"seed": str(random.seed),
		"random_state": str(random.state),
		"completed_count": completed_count,
		"next_raid_number": next_raid_number,
		"selected_map": {"id": selected_map_id} if not _selected_map.is_empty() else {},
		"selected_difficulty_id": selected_difficulty_id,
		"difficulty_id": difficulty_id,
		"legacy_difficulty": _legacy_difficulty,
		"history": history,
		"statistics_context": _statistics_context.duplicate(true)
	}
	if _departure_confirmed:
		result["departure_confirmed"] = true
	if not _raid_statistics.is_empty():
		result["raid_statistics"] = raid_statistics()
	if not _active_progression.is_empty():
		result["active_progression"] = active_progression()
	return result


static func restore_history(raw: Variant) -> Variant:
	if not raw is Array:
		return null
	var records: Array[Dictionary] = []
	var seen := {}
	for record in raw:
		if not record is Dictionary or not ProgressSnapshotCodec._is_integer(record.get("raid_number")) or record.raid_number != records.size() + 1:
			return null
		if not record.get("map_id") is String or record.map_id.is_empty() or seen.has(record.map_id) or not record.get("difficulty_id") is String or record.difficulty_id.is_empty() or record.get("result", "completed") != "completed":
			return null
		if not record.get("statistics") is Dictionary or not _json_value(record.statistics) or (record.statistics.has("version") and not AdventureRaidStatistics.valid_summary(record.statistics)):
			return null
		seen[record.map_id] = true
		records.append({"raid_number": int(record.raid_number), "map_id": record.map_id, "difficulty_id": record.difficulty_id,
			"result": "completed", "statistics": record.statistics.duplicate(true)})
	return records


static func history_detail(record: Dictionary) -> Dictionary:
	var summary: Dictionary = record.statistics
	var entry := {"raid_number": record.raid_number, "map_id": record.map_id, "result": "completed",
		"statistics_partial": not AdventureRaidStatistics.valid_summary(summary) or bool(summary.get("partial", true)) or bool(summary.get("extended_partial", true))}
	for key in ["map_name", "architecture_id", "theme_id", "tier_id"]:
		if summary.get(key) is String and not summary[key].is_empty():
			entry[key] = summary[key]
	if AdventureRaidStatistics._counter(summary.get("width")) and AdventureRaidStatistics._counter(summary.get("height")) and summary.width > 0 and summary.height > 0 and summary.width <= DungeonMap.MAX_SIZE and summary.height <= DungeonMap.MAX_SIZE:
		entry["width"] = int(summary.width)
		entry["height"] = int(summary.height)
		entry["area"] = entry.width * entry.height
	return entry


static func history_details(records: Array) -> Array[Dictionary]:
	var details: Array[Dictionary] = []
	for record in records:
		details.append(history_detail(record))
	return details


func completed_history() -> Array[Dictionary]:
	return history_details(_history)


static func from_snapshot(raw: Variant, settings: AdventureDifficultySettings = null) -> ExpeditionState:
	if not raw is Dictionary or not PlaythroughIdentity.is_valid(raw.get("expedition_id"), "expedition_") or not valid_stage(raw.get("stage")):
		return null
	if not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or not ProgressSnapshotCodec.valid_random_integer(raw.get("random_state")):
		return null
	if not raw.get("history") is Array or not raw.get("selected_map") is Dictionary or not raw.get("selected_difficulty_id") is String:
		return null
	if not ProgressSnapshotCodec._is_integer(raw.get("completed_count")) or not ProgressSnapshotCodec._is_integer(raw.get("next_raid_number")):
		return null
	if raw.completed_count != raw.history.size() or raw.next_raid_number != raw.history.size() + 1:
		return null
	var result := ExpeditionState.new()
	result.expedition_id = raw.expedition_id
	var unlocked: Variant = raw.get("unlocked_traps", [])
	if not unlocked is Array:
		return null
	for id in unlocked:
		if not id is String or not ResourceCatalog.is_valid_id(id) or id in result._unlocked_traps:
			return null
		result._unlocked_traps.append(id)
	var name: Variant = raw.get("expedition_name", default_name(result.expedition_id))
	var start: Variant = raw.get("started_at", 0)
	if not valid_name(name) or not AdventureRaidStatistics._counter(start):
		return null
	result._expedition_name = name
	result._started_at = int(start)
	result._stage = raw.stage
	var departure: Variant = raw.get("departure_confirmed", false)
	if not departure is bool or (departure and result.stage != PREPARATION):
		return null
	result._departure_confirmed = departure
	var pending: Variant = raw.get("pending_hires", {})
	if not pending is Dictionary or (result.stage != HIRE and not pending.is_empty()) or pending.size() > HeroPartyRules.MAX_PARTY_SIZE:
		return null
	for id in pending:
		if not PlaythroughIdentity.is_valid(id, "hero_") or not ProgressSnapshotCodec._is_integer(pending[id]) or int(pending[id]) < 0:
			return null
		result._pending_hires[id] = int(pending[id])
	if raw.has("statistics_context"):
		result._statistics_context = AdventureExpeditionStatistics.restore_context(raw.statistics_context)
		if result._statistics_context.is_empty():
			return null
	else:
		result._statistics_context = AdventureExpeditionStatistics.new_context(true)
	if not ProgressSnapshotCodec._is_integer(raw.get("revision")) or int(raw.revision) < 0 or not raw.get("offers") is Array or raw.offers.size() > AdventureProfile.MAX_OFFER_COUNT:
		return null
	result._revision = int(raw.revision)
	result.random.seed = int(raw.seed)
	result.random.state = int(raw.random_state)
	var restored_history: Variant = restore_history(raw.history)
	if restored_history == null:
		return null
	result._history.assign(restored_history)
	var seen_maps := {}
	for record in result._history:
		seen_maps[record.map_id] = true
	if result.stage == CREDIT and raw.offers.is_empty():
		if result._history.is_empty() or raw.selected_map != {"id": result._history.back().map_id} or raw.selected_difficulty_id != result._history.back().difficulty_id:
			return null
		if raw.get("offer_request", {}) != {} or raw.get("generation", {}) != {} or raw.has("active_progression") or raw.has("raid_statistics"):
			return null
		var shop := ExpeditionShopState.restore(raw.get("shop", ExpeditionShopState.empty(result.shop_seed())), result.shop_seed())
		if shop.is_empty() or shop.initialized:
			return null
		result._selected_map = raw.selected_map.duplicate(true)
		result._selected_difficulty_id = raw.selected_difficulty_id
		if settings == null:
			var profile := AdventureProfile.default_profile()
			if profile == null:
				return null
			settings = profile.difficulty_settings
		return result if result.is_compact_credit() and result._restore_difficulty(raw, settings) else null
	var seen_offers := {}
	for offer in raw.offers:
		if not offer is Dictionary:
			return null
		var decoded := _decode_map(offer)
		if decoded == null or seen_offers.has(offer.id) or (AdventureOfferPassport.is_sealed(offer) and not DungeonGenerationValidator.validate_skeleton(decoded).ok):
			return null
		if seen_maps.has(offer.id) and not (result.stage == CREDIT and offer.id == raw.selected_map.get("id", "")):
			return null
		var snapshot: Dictionary = offer.duplicate(true)
		seen_offers[offer.id] = snapshot
		result._offers.append(snapshot)
	if result.stage == OFFERS and not result._offers.is_empty():
		return null
	if result.stage in [SELECTION, PREPARATION, EXPLORATION, CREDIT, RESULT] and result._offers.is_empty():
		return null
	if raw.selected_map.is_empty():
		if not raw.selected_difficulty_id.is_empty() or result.stage in [PREPARATION, EXPLORATION, CREDIT, RESULT]:
			return null
	else:
		var selected_id: Variant = raw.selected_map.get("id")
		if not selected_id is String or not seen_offers.has(selected_id) or raw.selected_difficulty_id.strip_edges().is_empty():
			return null
		var selected_snapshot: Dictionary = seen_offers[selected_id]
		if raw.selected_map.size() != 1:
			var selected := _decode_map(raw.selected_map)
			var offered := _decode_map(selected_snapshot)
			if selected == null or offered == null or ExpeditionPreparation._signature(selected.to_dict()) != ExpeditionPreparation._signature(offered.to_dict()):
				return null
			if AdventureOfferPassport.is_sealed(raw.selected_map) and ExpeditionPreparation._signature(selected_snapshot) != ExpeditionPreparation._signature(raw.selected_map):
				return null
		result._selected_map = selected_snapshot
		result._selected_difficulty_id = raw.selected_difficulty_id
		if result.stage == CREDIT:
			if result._history.is_empty() or result._history.back().map_id != selected_id or result._history.back().difficulty_id != result.selected_difficulty_id:
				return null
		elif seen_maps.has(selected_id):
			return null

	if raw.has("raid_statistics"):
		if result.stage not in [EXPLORATION, RESULT]:
			return null
		result._raid_statistics = AdventureRaidStatistics.restore(raw.raid_statistics, result.selected_map_id)
		if result._raid_statistics.is_empty():
			return null

	if not result._restore_offer_request(raw.get("offer_request", {})) or (raw.has("offer_request") and result.stage == OFFERS and result._offer_request.is_empty()):
		return null
	var raw_shop: Variant = raw.get("shop", ExpeditionShopState.empty(result.shop_seed()))
	result._shop = ExpeditionShopState.restore(raw_shop, result.shop_seed())
	if result._shop.is_empty() or (result._shop.initialized and result._selected_map.is_empty()) or (result.departure_confirmed and not result._shop.initialized):
		return null
	var raw_generation: Variant = raw.get("generation", {})
	if not raw_generation is Dictionary:
		return null
	if raw.has("generation") and result.stage in [HIRE, SELECTION, PREPARATION] and not result._selected_map.is_empty() and raw_generation.is_empty():
		return null
	if not raw_generation.is_empty():
		if result.stage not in [HIRE, SELECTION, PREPARATION]:
			return null
		result._generation = ExpeditionPreparation.restore(raw_generation, result.selected_map(), result.selected_difficulty_id, result.next_raid_number, result.expedition_id)
		if result._generation.is_empty():
			return null
	if raw.has("active_progression"):
		if result.stage not in [EXPLORATION, CREDIT, RESULT] or not raw.active_progression is Dictionary:
			return null
		var progression := ExpeditionPreparation.migrate_progression(raw.active_progression)
		if not ExpeditionPreparation.valid_progression(progression):
			return null
		result._active_progression = ExpeditionPreparation.normalize_progression(progression)
	if settings == null:
		var profile := AdventureProfile.default_profile()
		if profile == null:
			return null
		settings = profile.difficulty_settings
	if not result._restore_difficulty(raw, settings):
		return null
	for index in range(result._offers.size()):
		var decoded := _decode_map(result._offers[index])
		if decoded == null:
			return null
		if decoded._retired_armament_previous_entities.is_empty() and not decoded._retired_armament_metadata_changed:
			continue
		var canonical := decoded.to_dict()
		if _decode_map(canonical) == null:
			return null
		result._offers[index] = canonical
		if decoded.map_id == result.selected_map_id:
			result._selected_map = canonical
			result._retired_armament_selected_entities = decoded._retired_armament_previous_entities.duplicate(true)
			result._retired_armament_selected_signature = decoded._retired_armament_current_signature
	if result._selection_locked():
		result._retain_selected_offer()
	return result


static func _decode_map(data: Dictionary) -> DungeonMap:
	if not data.get("id") is String or data.id.is_empty() or OfficialCampaignLibrary.is_official_id(data.id):
		return null
	if not ProgressSnapshotCodec._is_integer(data.get("width")) or not ProgressSnapshotCodec._is_integer(data.get("height")):
		return null
	var passport := AdventureOfferPassport.describe(data)
	if AdventureOfferPassport.is_sealed(data) and passport.is_empty():
		return null
	var map_ref := DungeonMap.from_dict(data.duplicate(true))
	if map_ref == null or map_ref.map_id != data.id or not DungeonMap.valid_arrival_cell(map_ref, map_ref.find_entity_position("player_spawn")):
		return null
	var has_theme: bool = not passport.is_empty() and data.metadata[AdventureOfferPassport.METADATA_KEY].has("theme_id")
	if map_ref.metadata.has(AdventureThemeZones.METADATA_KEY) and not has_theme:
		return null
	if has_theme and not AdventureOfferPassport.matches_materials(map_ref, passport):
		return null
	for entity in map_ref.entities:
		if entity.type == "merchant" or not DungeonMap.exit_target_id(entity).is_empty():
			return null
	return map_ref


static func _json_value(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for entry in value:
				if not _json_value(entry):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if not key is String or not _json_value(value[key]):
					return false
			return true
	return false
