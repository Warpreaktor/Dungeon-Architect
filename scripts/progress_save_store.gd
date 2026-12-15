class_name ProgressSaveStore
extends RefCounted

const DEFAULT_DIRECTORY := "user://saves"
const SAVE_FILE := "progress.json"
const BACKUP_FILE := "progress.json.bak"
const TEMP_FILE := "progress.json.tmp"
const RESULTS_DIRECTORY := "results"
const RESULT_VERSION := 2
const PROFILE_PATH := "res://data/playthrough_saves.tres"
const FIRST_SLOT := 1
const MAX_SAVE_ORDER := 9007199254740991
const DIGEST_PREFIX := '{"storage_digest":"'
const STORAGE_ID_PREFIX := "save_"

var directory: String
var campaign_library: CampaignLibrary
var last_error: String = ""
var profile: PlaythroughSaveProfile
var _verified_adventure_files: Dictionary = {}

static var _active_writers: Dictionary = {}


func _init(save_directory: String = DEFAULT_DIRECTORY, campaign_directory: String = CampaignLibrary.DIRECTORY, save_profile: PlaythroughSaveProfile = null) -> void:
	directory = save_directory
	campaign_library = CampaignLibrary.new(campaign_directory)
	profile = save_profile if save_profile != null else load(PROFILE_PATH) as PlaythroughSaveProfile


func save_game(session: GameSession, maps_by_id: Dictionary, slot_id: int = 0, replacement_token: String = "", prepared: Dictionary = {}) -> bool:
	last_error = ""
	if session == null:
		last_error = "Нет активного прохождения."
		return false
	var category := session.playthrough_category()
	var bound_slot := session.save_slot_id()
	if slot_id == 0:
		slot_id = bound_slot if bound_slot > 0 else (first_free_slot(category) if category == PlaythroughCategory.CAMPAIGN else 0)
	if not _valid_slot(category, slot_id) or session.is_editor_test or (bound_slot > 0 and bound_slot != slot_id):
		last_error = "Недопустимый слот прохождения."
		return false
	if category == PlaythroughCategory.ADVENTURE and (session.expedition == null or session.expedition.stage == ExpeditionState.RESULT or (bound_slot == 0 and session.expedition.needs_difficulty()) or _result_blocks_resume(session.expedition.expedition_id)):
		last_error = "Экспедицию нельзя сохранить для продолжения."
		return false
	if category == PlaythroughCategory.ADVENTURE and not _pending_terminal_record(slot_id).is_empty():
		last_error = "Завершение экспедиции ещё не сохранено."
		return false
	var save_path := slot_path(category, slot_id)
	var backup_path := slot_path(category, slot_id, BACKUP_FILE)
	var temp_path := slot_path(category, slot_id, TEMP_FILE)
	var writer_owner := int(prepared.get("owner", 0))
	if _writer_owner(temp_path) != writer_owner or (writer_owner != 0 and prepared.get("path") != temp_path):
		last_error = "Сохранение уже записывается или слот изменился."
		return false
	var replacing := not replacement_token.is_empty()
	if replacing and (bound_slot != 0 or replacement_token != slot_token(category, slot_id)):
		last_error = "Содержимое слота изменилось."
		return false
	if bound_slot == 0 and slot_occupied(category, slot_id) and not replacing:
		last_error = "Слот уже занят."
		return false
	if category == PlaythroughCategory.ADVENTURE:
		for other_slot in range(FIRST_SLOT, slot_limit(category) + 1):
			var candidates := [SAVE_FILE, BACKUP_FILE] if other_slot == slot_id else [SAVE_FILE, BACKUP_FILE, TEMP_FILE]
			for filename in candidates:
				var existing := _read_snapshot(slot_path(category, other_slot, filename))
				if not _snapshot_matches_slot(existing, category, other_slot):
					continue
				var existing_expedition: Variant = existing.get("expedition", {})
				if not existing_expedition is Dictionary:
					continue
				var existing_id: String = str(existing_expedition.get("expedition_id", ""))
				if (other_slot != slot_id and existing_id == session.expedition.expedition_id) or (other_slot == slot_id and not replacing and (existing_id != session.expedition.expedition_id or existing_expedition.get("stage") == ExpeditionState.RESULT)):
					last_error = "Экспедиция принадлежит другому сохранению."
					return false
	var campaigns: Dictionary = _load_campaigns(maps_by_id) if category == PlaythroughCategory.CAMPAIGN else {}
	if category == PlaythroughCategory.CAMPAIGN and not campaign_library.last_error.is_empty():
		last_error = campaign_library.last_error
		return false
	var snapshot: Dictionary = session.progress_snapshot() if prepared.is_empty() else prepared.snapshot
	var verification: AdventureSaveVerification = prepared.get("verification") as AdventureSaveVerification
	var verified := category == PlaythroughCategory.ADVENTURE and verification != null and verification.matches(snapshot, prepared.get("json", ""), slot_id)
	if snapshot.is_empty() or (not verified and GameSession.from_progress_snapshot(snapshot, maps_by_id, campaigns) == null):
		last_error = "Текущее прохождение нельзя сохранить."
		return false
	var serialized: String = prepared.get("json", "")
	if prepared.is_empty():
		prepare_metadata(snapshot, session, slot_id)
		serialized = serialize_checked(snapshot)
	elif writer_owner == 0 or serialized.is_empty():
		last_error = "Недопустимый снимок прохождения."
		return false
	var stored := _read_checked(serialized)
	if not PlaythroughIdentity.is_valid(stored.get("storage_id"), STORAGE_ID_PREFIX) or stored.get("storage_id") != snapshot.get("storage_id") or stored.get("save_order") != snapshot.get("save_order") or (not verified and _decode_session(serialized, maps_by_id, category, slot_id) == null):
		last_error = "Не удалось проверить данные прохождения."
		return false

	var save_exists: bool = FileAccess.file_exists(save_path)
	var backup_exists: bool = FileAccess.file_exists(backup_path)
	var save_valid: bool = save_exists and _validated_save_file(save_path, maps_by_id, category, slot_id)
	var backup_valid: bool = backup_exists and _validated_save_file(backup_path, maps_by_id, category, slot_id)
	if bound_slot > 0:
		var existing_path := save_path if save_valid else backup_path if backup_valid else ""
		if not existing_path.is_empty():
			var existing := _read_snapshot(existing_path)
			if not _current_revision(session, existing, existing_path, save_valid):
				last_error = "Сохранение устарело; слот уже изменился."
				return false
		elif not save_exists and not backup_exists:
			last_error = "Слот больше не принадлежит прохождению."
			return false
	if bound_slot > 0 and not prepared.is_empty() and (int(snapshot.get("save_order", 0)) <= session._save_order or (str(snapshot.get("storage_id", "")) != session._save_storage_id and not session._save_storage_id.is_empty())):
		last_error = "Снимок относится к другому прохождению."
		return false
	if not replacing and ((save_exists and not save_valid and _is_incompatible_save(save_path, maps_by_id, category, slot_id)) or (backup_exists and not backup_valid and _is_incompatible_save(backup_path, maps_by_id, category, slot_id))):
		last_error = "Существующее сохранение несовместимо; перезапись отменена."
		return false
	if not replacing and (save_exists or backup_exists) and not save_valid and not backup_valid:
		last_error = "Существующее сохранение повреждено или несовместимо; перезапись отменена."
		return false
	if not DirAccess.dir_exists_absolute(directory):
		var mkdir_error: int = DirAccess.make_dir_recursive_absolute(directory)
		if mkdir_error != OK:
			last_error = "Не удалось создать папку сохранений: %s" % error_string(mkdir_error)
			return false

	if prepared.is_empty():
		last_error = write_temporary(temp_path, serialized)
		if not last_error.is_empty():
			return false
	if _read_text(temp_path) != serialized:
		last_error = "Проверка записанного файла не пройдена."
		return false

	if replacing:
		if backup_exists:
			var cleanup_error := _rename_file(backup_path, save_path) if backup_valid and not save_valid else DirAccess.remove_absolute(backup_path)
			if cleanup_error != OK:
				last_error = "Не удалось подготовить перезапись: %s" % error_string(cleanup_error)
				return false
		var replace_error := _rename_file(temp_path, save_path)
		if replace_error != OK:
			last_error = "Не удалось заменить сохранение: %s" % error_string(replace_error)
			return false
		_bind_saved(session, slot_id, stored, save_path)
		_remember_adventure_file(category, slot_id, save_path, serialized.sha256_text())
		return true

	if save_valid:
		var backup_error: int = _rename_file(save_path, backup_path)
		if backup_error != OK:
			last_error = "Не удалось защитить предыдущее сохранение: %s" % error_string(backup_error)
			return false
	var promote_error: int = _rename_file(temp_path, save_path)
	if promote_error != OK:
		last_error = "Не удалось завершить сохранение: %s" % error_string(promote_error)
		return false
	_bind_saved(session, slot_id, stored, save_path)
	if save_valid and category == PlaythroughCategory.ADVENTURE:
		_remember_adventure_file(category, slot_id, backup_path, str(_verified_adventure_files.get(save_path, {}).get("hash", "")))
	_remember_adventure_file(category, slot_id, save_path, serialized.sha256_text())
	return true


class AdventureSaveVerification extends RefCounted:
	var _hash := ""
	var _slot := 0

	static func verify(snapshot: Dictionary, serialized: String, slot_id: int) -> AdventureSaveVerification:
		if snapshot.get("playthrough_category") != PlaythroughCategory.ADVENTURE or GameSession.from_progress_snapshot(snapshot, {}) == null:
			return null
		var stored := ProgressSaveStore._read_checked(serialized)
		if not ProgressSaveStore._snapshot_matches_slot(stored, PlaythroughCategory.ADVENTURE, slot_id) or GameSession.from_progress_snapshot(stored, {}) == null:
			return null
		var result := AdventureSaveVerification.new()
		result._hash = serialized.sha256_text()
		result._slot = slot_id
		return result

	func matches(snapshot: Dictionary, serialized: String, slot_id: int) -> bool:
		return _slot == slot_id and not _hash.is_empty() and _hash == serialized.sha256_text() and ProgressSaveStore.serialize_checked(snapshot) == serialized


func _remember_adventure_file(category: String, slot_id: int, path: String, hash_value: String) -> void:
	if category == PlaythroughCategory.ADVENTURE and not hash_value.is_empty():
		_verified_adventure_files[path] = {"slot": slot_id, "hash": hash_value}


func _validated_save_file(path: String, maps_by_id: Dictionary, category: String, slot_id: int) -> bool:
	if category != PlaythroughCategory.ADVENTURE:
		return _read_session(path, maps_by_id, category, slot_id) != null
	var content := _read_text(path)
	var hash_value := content.sha256_text()
	var cached: Dictionary = _verified_adventure_files.get(path, {})
	if cached.get("slot") == slot_id and cached.get("hash") == hash_value:
		return true
	_verified_adventure_files.erase(path)
	if _decode_session(content, maps_by_id, category, slot_id) == null:
		return false
	_remember_adventure_file(category, slot_id, path, hash_value)
	return true


func has_saved_preparation(session: GameSession) -> bool:
	if session == null or session.playthrough_category() != PlaythroughCategory.ADVENTURE or session.expedition == null or session.expedition.stage != ExpeditionState.PREPARATION or session.expedition._generation.get("status") != ExpeditionPreparation.READY or not _valid_slot(PlaythroughCategory.ADVENTURE, session.save_slot_id()):
		return false
	var slot_id := session.save_slot_id()
	if _writer_owner(slot_path(PlaythroughCategory.ADVENTURE, slot_id, TEMP_FILE)) != 0:
		return false
	var path := slot_path(PlaythroughCategory.ADVENTURE, slot_id)
	var stored := _read_snapshot(path)
	if not stored.has("storage_digest") or not _snapshot_matches_slot(stored, PlaythroughCategory.ADVENTURE, slot_id) or not _current_revision(session, stored, path, true):
		return false
	var current := session.progress_snapshot()
	if current.is_empty() or not stored.get("party") is Dictionary:
		return false
	for key in ["save_slot_id", "save_order", "storage_id", "storage_digest"]:
		stored.erase(key)
	stored.party.erase("inventory_member_index")
	current.party.erase("inventory_member_index")
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(stored), "", true, true) == JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(current), "", true, true)


func _rename_file(source: String, destination: String) -> Error:
	return DirAccess.rename_absolute(source, destination)


func _remove_file(path: String) -> Error:
	return DirAccess.remove_absolute(path)


func prepare_metadata(snapshot: Dictionary, session: GameSession, slot_id: int) -> void:
	snapshot["save_slot_id"] = slot_id
	snapshot["save_order"] = maxi(_next_save_order(session.playthrough_category()), session._save_order + 1)
	snapshot["storage_id"] = session._save_storage_id if not session._save_storage_id.is_empty() else PlaythroughIdentity.create(STORAGE_ID_PREFIX)


func _bind_saved(session: GameSession, slot_id: int, snapshot: Dictionary, path: String) -> void:
	session._save_slot_id = slot_id
	session._save_storage_id = str(snapshot.get("storage_id", ""))
	session._save_order = _order(snapshot, path)
	session._save_digest = _snapshot_digest(snapshot, path)


func _snapshot_digest(snapshot: Dictionary, path: String) -> String:
	return str(snapshot.storage_digest) if snapshot.has("storage_digest") else FileAccess.get_sha256(path)


func _current_revision(session: GameSession, snapshot: Dictionary, path: String, primary: bool) -> bool:
	var storage_id := str(snapshot.get("storage_id", ""))
	if not storage_id.is_empty() and storage_id != session._save_storage_id:
		return false
	var order := _order(snapshot, path)
	if order > session._save_order or (primary and order != session._save_order):
		return false
	return order < session._save_order or _snapshot_digest(snapshot, path) == session._save_digest


static func serialize_checked(snapshot: Dictionary) -> String:
	var payload := JSON.stringify(snapshot, "\t", true, true)
	return DIGEST_PREFIX + payload.sha256_text() + '",' + payload.substr(1)


static func _read_checked(content: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(content) != OK or not json.data is Dictionary:
		return {}
	var snapshot: Dictionary = json.data
	if not snapshot.has("storage_digest"):
		return {} if snapshot.has("storage_id") or snapshot.has("record_version") else snapshot
	if not content.begins_with(DIGEST_PREFIX):
		return {}
	var digest := str(snapshot.storage_digest)
	var prefix := DIGEST_PREFIX + digest + '",'
	if digest.length() != 64 or not content.begins_with(prefix) or ("{" + content.substr(prefix.length())).sha256_text() != digest:
		return {}
	return snapshot


static func _writer_key(path: String) -> String:
	return ProjectSettings.globalize_path(path).simplify_path()


static func _writer_owner(path: String) -> int:
	return int(_active_writers.get(_writer_key(path), 0))


static func reserve_writer(path: String, owner: int) -> bool:
	if path.is_empty() or owner == 0 or _writer_owner(path) != 0:
		return false
	_active_writers[_writer_key(path)] = owner
	return true


static func release_writer(path: String, owner: int) -> void:
	if _writer_owner(path) == owner:
		_active_writers.erase(_writer_key(path))


static func write_temporary(path: String, serialized: String) -> String:
	var writer := FileAccess.open(path, FileAccess.WRITE)
	if writer == null:
		return "Не удалось открыть временный файл: %s" % error_string(FileAccess.get_open_error())
	var written := writer.store_string(serialized)
	writer.flush()
	var error := writer.get_error()
	writer.close()
	if not written and error == OK:
		error = ERR_FILE_CANT_WRITE
	return "" if error == OK else "Не удалось записать прохождение: %s" % error_string(error)


func supports_category(category: String) -> bool:
	return PlaythroughCategory.is_persistent(category) and slot_limit(category) > 0


func slot_limit(category: String) -> int:
	return profile.slot_limit(category) if profile != null else 0


func _valid_slot(category: String, slot_id: int) -> bool:
	return supports_category(category) and slot_id >= FIRST_SLOT and slot_id <= slot_limit(category)


func slot_path(category: String, slot_id: int, filename: String = SAVE_FILE) -> String:
	if not _valid_slot(category, slot_id) or filename not in [SAVE_FILE, BACKUP_FILE, TEMP_FILE]:
		return ""
	if category == PlaythroughCategory.CAMPAIGN and slot_id == FIRST_SLOT:
		return directory.path_join(filename)
	return directory.path_join("%s_%d_%s" % [category, slot_id, filename])


func slot_occupied(category: String, slot_id: int) -> bool:
	if not _valid_slot(category, slot_id):
		return false
	if category == PlaythroughCategory.ADVENTURE:
		_cleanup_finished_slot(slot_id)
	for filename in [SAVE_FILE, BACKUP_FILE]:
		if FileAccess.file_exists(slot_path(category, slot_id, filename)):
			return true
	var temp := slot_path(category, slot_id, TEMP_FILE)
	if _writer_owner(temp) != 0:
		return true
	if FileAccess.file_exists(temp):
		var snapshot := _read_snapshot(temp)
		if not snapshot.is_empty():
			return true
		return DirAccess.remove_absolute(temp) != OK
	return false


func adventure_result_path(expedition_id: String) -> String:
	if not PlaythroughIdentity.is_valid(expedition_id, "expedition_"):
		return ""
	return directory.path_join(RESULTS_DIRECTORY).path_join(expedition_id + ".json")


func has_adventure_result(expedition_id: String) -> bool:
	var path := adventure_result_path(expedition_id)
	if path.is_empty():
		return false
	if _valid_result(_read_snapshot(path), expedition_id):
		return true
	var temporary := path + ".tmp"
	var pending := _read_snapshot(temporary)
	return pending.has("storage_digest") and _valid_result(pending, expedition_id) and _rename_file(temporary, path) == OK and _valid_result(_read_snapshot(path), expedition_id)


func _valid_result(record: Dictionary, expedition_id: String) -> bool:
	if not PlaythroughIdentity.is_valid(expedition_id, "expedition_") or record.get("expedition_id") != expedition_id or record.get("stage") != ExpeditionState.RESULT or not record.get("history") is Array or record.get("completed_count") != record.history.size():
		return false
	record = ProgressSnapshotCodec.migrate_character_ids(record)
	var history: Variant = ExpeditionState.restore_history(record.history)
	if history == null:
		return false
	var version: Variant = record.get("record_version", 1)
	if version == 1:
		return true
	if version != RESULT_VERSION or not record.has("storage_digest") or record.get("result") != "defeat" or not ExpeditionState.valid_name(record.get("expedition_name")):
		return false
	if not AdventureRaidStatistics._counter(record.get("started_at")) or not AdventureRaidStatistics._counter(record.get("ended_at")) or not record.get("legacy_difficulty") is bool or not record.get("difficulty_id") is String or not record.get("selected_difficulty_id") is String:
		return false
	if record.legacy_difficulty:
		if not record.difficulty_id.is_empty():
			return false
	elif record.difficulty_id.is_empty() or record.selected_difficulty_id != record.difficulty_id or history.any(func(entry: Dictionary) -> bool: return entry.difficulty_id != record.difficulty_id):
		return false
	var statistics: Variant = record.get("statistics")
	if not statistics is Dictionary or statistics.get("expedition_id") != expedition_id or statistics.get("difficulty_id") != record.difficulty_id or statistics.get("completed_count") != record.completed_count or not statistics.get("partial") is bool or not statistics.get("achievement_ids") is Array or not ExpeditionState._json_value(statistics):
		return false
	var area := 0
	for entry in history:
		area += int(ExpeditionState.history_detail(entry).get("area", 0))
	if statistics.get("completed_area") != area or not AdventureRaidStatistics._counter(statistics.get("monsters_defeated")):
		return false
	var earned := {}
	for id in statistics.achievement_ids:
		if not id is String or not ResourceCatalog.is_valid_id(id) or earned.has(id):
			return false
		earned[id] = true
	return not record.has("last_raid_statistics") or (record.last_raid_statistics is Dictionary and AdventureRaidStatistics.valid_summary(record.last_raid_statistics))


func _result_difficulty(record: Dictionary, history: Array) -> String:
	if record.get("legacy_difficulty", false) or (record.has("difficulty_id") and (not record.difficulty_id is String or record.difficulty_id.is_empty())):
		return ""
	var ids: Array[String] = []
	for field in ["difficulty_id", "selected_difficulty_id"]:
		if record.has(field):
			if not record[field] is String or record[field].is_empty():
				return ""
			ids.append(record[field])
	for entry in history:
		ids.append(entry.difficulty_id)
	if ids.is_empty() or ids.any(func(id: String) -> bool: return id != ids[0]):
		return ""
	var adventure := AdventureProfile.default_profile()
	return ids[0] if adventure != null and adventure.difficulty_settings.profile(ids[0]) != null else ""


func load_adventure_result(expedition_id: String) -> Dictionary:
	var path := adventure_result_path(expedition_id)
	if path.is_empty():
		return {}
	var record := _read_snapshot(path)
	if not _valid_result(record, expedition_id):
		if not has_adventure_result(expedition_id):
			return {}
		record = _read_snapshot(path)
		if not _valid_result(record, expedition_id):
			return {}
	record = ProgressSnapshotCodec.migrate_character_ids(record)
	var history: Variant = ExpeditionState.restore_history(record.history)
	if history == null:
		return {}
	record["history"] = history
	record["difficulty_id"] = _result_difficulty(record, history)
	if not ExpeditionState.valid_name(record.get("expedition_name")):
		record["expedition_name"] = ExpeditionState.default_name(expedition_id)
	for field in ["started_at", "ended_at"]:
		if not AdventureRaidStatistics._counter(record.get(field)):
			record[field] = 0
	record["result"] = "defeat"
	if record.get("record_version", 1) == 1:
		var state := ExpeditionState.new()
		state.expedition_id = expedition_id
		state._difficulty_id = record.difficulty_id
		state._stage = ExpeditionState.RESULT
		state._history.assign(history)
		state._statistics_context = AdventureExpeditionStatistics.new_context(true)
		var active: Variant = record.get("last_raid_statistics", {})
		var derived := AdventureExpeditionStatistics.collect(state, active if active is Dictionary else {})
		var known: Variant = record.get("statistics", {})
		if known is Dictionary:
			var incomplete: bool = not known.has("completed_area") or known.get("completed_area") != derived.completed_area
			for entry in history:
				var detail := ExpeditionState.history_detail(entry)
				incomplete = incomplete or detail.statistics_partial or not detail.has("area")
			for key in known:
				if not derived.has(key) or key in ["expedition_id", "difficulty_id", "completed_count", "completed_area", "largest_map", "partial"]:
					continue
				if derived[key] is int:
					if AdventureRaidStatistics._counter(known[key]):
						derived[key] = int(known[key])
					else:
						incomplete = true
				elif typeof(known[key]) == typeof(derived[key]):
					derived[key] = known[key]
				else:
					incomplete = true
			derived.partial = incomplete or known.get("partial", true) != false
		record["statistics"] = derived
	record.statistics["difficulty_id"] = record.difficulty_id
	record.erase("storage_digest")
	return record


func list_adventure_results() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for slot_id in range(FIRST_SLOT, slot_limit(PlaythroughCategory.ADVENTURE) + 1):
		_cleanup_finished_slot(slot_id)
	var folder := directory.path_join(RESULTS_DIRECTORY)
	if not DirAccess.dir_exists_absolute(folder):
		return results
	var ids: Dictionary = {}
	for file in DirAccess.get_files_at(folder):
		var id := file.trim_suffix(".tmp").trim_suffix(".json")
		if (file == id + ".json" or file == id + ".json.tmp") and PlaythroughIdentity.is_valid(id, "expedition_"):
			ids[id] = true
	var ordered := ids.keys()
	ordered.sort()
	for id in ordered:
		var record := load_adventure_result(id)
		if record.is_empty():
			continue
		var stats: Dictionary = record.statistics
		results.append({"expedition_id": id, "expedition_name": record.expedition_name, "difficulty_id": record.difficulty_id,
			"started_at": int(record.started_at), "ended_at": int(record.ended_at), "result": record.result,
			"completed_count": record.completed_count, "completed_area": stats.completed_area,
			"monsters_defeated": int(stats.get("monsters_defeated", 0)) if AdventureRaidStatistics._counter(stats.get("monsters_defeated")) else 0,
			"highest_tier_id": str(stats.get("highest_tier_id", "")), "partial": bool(stats.get("partial", true))})
	return results


func _result_blocks_resume(expedition_id: String) -> bool:
	var path := adventure_result_path(expedition_id)
	if path.is_empty():
		return false
	if has_adventure_result(expedition_id) or FileAccess.file_exists(path):
		return true
	var pending := _read_snapshot(path + ".tmp")
	return pending.has("storage_digest") and _valid_result(pending, expedition_id)


func _expedition_id_at(path: String, slot_id: int) -> String:
	var snapshot := _read_snapshot(path)
	if not _snapshot_matches_slot(snapshot, PlaythroughCategory.ADVENTURE, slot_id):
		return ""
	var state: Variant = snapshot.get("expedition")
	return str(state.get("expedition_id", "")) if state is Dictionary else ""


func _pending_terminal_record(slot_id: int) -> Dictionary:
	var record := _read_snapshot(slot_path(PlaythroughCategory.ADVENTURE, slot_id, TEMP_FILE))
	var id := str(record.get("expedition_id", ""))
	if not record.has("storage_digest") or record.get("terminal_slot_id") != slot_id or not PlaythroughIdentity.is_valid(id, "expedition_") or not _valid_result(record, id):
		return {}
	return record


func _publish_terminal_record(slot_id: int, record: Dictionary) -> bool:
	var id: String = record.expedition_id
	if has_adventure_result(id):
		return true
	var result_path := adventure_result_path(id)
	var error := DirAccess.make_dir_recursive_absolute(result_path.get_base_dir())
	if error != OK:
		last_error = "Не удалось создать папку результатов."
		return false
	var temporary := result_path + ".tmp"
	var serialized := _read_text(slot_path(PlaythroughCategory.ADVENTURE, slot_id, TEMP_FILE))
	last_error = write_temporary(temporary, serialized)
	if not last_error.is_empty() or _read_text(temporary) != serialized or not _valid_result(_read_snapshot(temporary), id) or _rename_file(temporary, result_path) != OK or not has_adventure_result(id):
		last_error = "Не удалось подтвердить запись результата экспедиции."
		return false
	return true


func _cleanup_finished_slot(slot_id: int) -> bool:
	if _writer_owner(slot_path(PlaythroughCategory.ADVENTURE, slot_id, TEMP_FILE)) != 0:
		return false
	var finished := false
	var active := false
	var finished_paths: Array[String] = []
	var pending := _pending_terminal_record(slot_id)
	if not pending.is_empty():
		if not _publish_terminal_record(slot_id, pending):
			return false
		finished = true
		finished_paths.append(slot_path(PlaythroughCategory.ADVENTURE, slot_id, TEMP_FILE))
	for filename in [SAVE_FILE, BACKUP_FILE, TEMP_FILE]:
		var id := _expedition_id_at(slot_path(PlaythroughCategory.ADVENTURE, slot_id, filename), slot_id)
		if id.is_empty():
			continue
		if not has_adventure_result(id):
			active = true
			continue
		finished = true
		finished_paths.append(slot_path(PlaythroughCategory.ADVENTURE, slot_id, filename))
	if not finished:
		return false
	if active:
		for path in finished_paths:
			if _remove_file(path) != OK:
				return false
		return false
	for filename in [TEMP_FILE, BACKUP_FILE, SAVE_FILE]:
		var path := slot_path(PlaythroughCategory.ADVENTURE, slot_id, filename)
		if FileAccess.file_exists(path) and _remove_file(path) != OK:
			return false
	return true


func finalize_adventure(session: GameSession) -> bool:
	last_error = ""
	if session == null or session.playthrough_category() != PlaythroughCategory.ADVENTURE or session.expedition == null or session.expedition.stage != ExpeditionState.RESULT or not session.is_party_defeated() or not _valid_slot(PlaythroughCategory.ADVENTURE, session.save_slot_id()):
		last_error = "Нет завершённой экспедиции."
		return false
	var state := session.expedition
	var slot_id := session.save_slot_id()
	if _writer_owner(slot_path(PlaythroughCategory.ADVENTURE, slot_id, TEMP_FILE)) != 0:
		last_error = "Сохранение уже записывается."
		return false
	var result_path := adventure_result_path(state.expedition_id)
	if result_path.is_empty():
		last_error = "Недопустимый ID экспедиции."
		return false
	if not has_adventure_result(state.expedition_id):
		var pending := _pending_terminal_record(slot_id)
		if not pending.is_empty():
			if pending.expedition_id != state.expedition_id:
				last_error = "Слот принадлежит другому прохождению."
				return false
		else:
			var found := false
			for filename in [SAVE_FILE, BACKUP_FILE]:
				var id := _expedition_id_at(slot_path(PlaythroughCategory.ADVENTURE, slot_id, filename), slot_id)
				if not id.is_empty() and id != state.expedition_id:
					last_error = "Слот принадлежит другому прохождению."
					return false
				found = found or id == state.expedition_id
			if not found or session.progress_snapshot().is_empty():
				last_error = "Не удалось подтвердить завершённую экспедицию."
				return false
			for filename in [SAVE_FILE, BACKUP_FILE]:
				var path := slot_path(PlaythroughCategory.ADVENTURE, slot_id, filename)
				var snapshot := _read_snapshot(path)
				if _snapshot_matches_slot(snapshot, PlaythroughCategory.ADVENTURE, slot_id):
					if not _current_revision(session, snapshot, path, filename == SAVE_FILE):
						last_error = "Сохранение устарело; результат не записан."
						return false
					break
			var record := {"record_version": RESULT_VERSION, "expedition_id": state.expedition_id, "stage": ExpeditionState.RESULT,
				"expedition_name": state.expedition_name, "started_at": state.started_at, "result": "defeat",
				"seed": str(state.random.seed), "completed_count": state.completed_count, "history": state.history,
				"ended_at": int(Time.get_unix_time_from_system()), "gold": session.gold, "steps": session.steps,
				"selected_difficulty_id": state.selected_difficulty_id, "difficulty_id": state.record_difficulty_id(),
				"legacy_difficulty": state._legacy_difficulty, "terminal_slot_id": slot_id}
			record["statistics"] = session.adventure_statistics()
			var summary := session.adventure_raid_summary()
			if AdventureRaidStatistics.valid_summary(summary):
				record["last_raid_statistics"] = summary
			var intent_path := slot_path(PlaythroughCategory.ADVENTURE, slot_id, TEMP_FILE)
			var serialized := serialize_checked(record)
			last_error = write_temporary(intent_path, serialized)
			pending = _pending_terminal_record(slot_id)
			if not last_error.is_empty() or _read_text(intent_path) != serialized or pending.is_empty():
				last_error = "Не удалось сохранить завершение экспедиции."
				return false
		if not _publish_terminal_record(slot_id, pending):
			return false
	_cleanup_finished_slot(slot_id)
	return true


func slot_token(category: String, slot_id: int) -> String:
	if not slot_occupied(category, slot_id):
		return ""
	var parts: PackedStringArray = []
	for filename in [SAVE_FILE, BACKUP_FILE, TEMP_FILE]:
		var path := slot_path(category, slot_id, filename)
		parts.append(FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "-")
	return ":".join(parts).sha256_text()


func delete_slot(category: String, slot_id: int, expected_token: String) -> bool:
	last_error = ""
	if _writer_owner(slot_path(category, slot_id, TEMP_FILE)) != 0:
		last_error = "Сохранение уже записывается."
		return false
	if category == PlaythroughCategory.ADVENTURE and not _pending_terminal_record(slot_id).is_empty():
		last_error = "Завершение экспедиции ещё не сохранено."
		return false
	if expected_token.is_empty() or expected_token != slot_token(category, slot_id):
		last_error = "Содержимое слота изменилось."
		return false
	for filename in [TEMP_FILE, BACKUP_FILE, SAVE_FILE]:
		var path := slot_path(category, slot_id, filename)
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(path)
			if error != OK:
				last_error = "Не удалось удалить сохранение: %s" % error_string(error)
				return false
	return true


func list_slots(maps_by_id: Dictionary, category: String) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var campaigns: Dictionary = {}
	var campaigns_loaded := false
	for slot_id in range(FIRST_SLOT, slot_limit(category) + 1):
		var entry := _slot_entry(maps_by_id, category, slot_id)
		var token := slot_token(category, slot_id)
		var info := {"category": category, "slot_id": slot_id, "token": token, "available": false}
		if not entry.is_empty():
			var session: GameSession = entry.session
			var names: PackedStringArray = []
			var hero_ids: Array[String] = []
			for member in session.party_members():
				if member.health > 0:
					names.append(member.definition.display_name)
					hero_ids.append(member.definition.hero_id)
			var location := session.map_data
			if location == null and session.expedition != null:
				location = session.expedition.selected_map()
			var credited := session.expedition != null and session.expedition.stage == ExpeditionState.CREDIT
			var map_name := str(session.adventure_raid_summary().get("map_name", "")) if credited else (location.display_name if location != null else "")
			var campaign_name := ""
			if category == PlaythroughCategory.CAMPAIGN and not session.campaign_id.is_empty():
				if not campaigns_loaded:
					campaigns = _load_campaigns(maps_by_id)
					campaigns_loaded = true
				var campaign := campaigns.get(session.campaign_id) as CampaignDefinition
				if campaign != null:
					campaign_name = campaign.display_name
			info.merge({"available": true, "order": entry.order, "heroes": names, "hero_ids": hero_ids,
				"campaign_name": campaign_name,
				"map_name": map_name,
				"expedition_name": session.expedition.expedition_name if session.expedition != null else "",
				"stage": session.expedition.stage if session.expedition != null else "",
				"raid": (session.expedition.completed_count if credited else session.expedition.next_raid_number) if session.expedition != null else 0}, true)
		slots.append(info)
	return slots


func first_free_slot(category: String) -> int:
	for slot_id in range(FIRST_SLOT, slot_limit(category) + 1):
		if not slot_occupied(category, slot_id):
			return slot_id
	return 0


func _read_snapshot(path: String) -> Dictionary:
	return _read_checked(_read_text(path))


func _order(snapshot: Dictionary, path: String) -> int:
	var order: Variant = snapshot.get("save_order")
	if _valid_save_order(order):
		return int(order)
	return FileAccess.get_modified_time(path) * 1000


func _next_save_order(category: String) -> int:
	var order := int(Time.get_unix_time_from_system() * 1000)
	for slot_id in range(FIRST_SLOT, slot_limit(category) + 1):
		for filename in [SAVE_FILE, BACKUP_FILE, TEMP_FILE]:
			var path := slot_path(category, slot_id, filename)
			var snapshot := _read_snapshot(path)
			if _snapshot_matches_slot(snapshot, category, slot_id):
				order = maxi(order, _order(snapshot, path) + 1)
	return mini(order, MAX_SAVE_ORDER - 1)


func _slot_entry(maps_by_id: Dictionary, category: String, slot_id: int) -> Dictionary:
	if not _valid_slot(category, slot_id):
		return {}
	if category == PlaythroughCategory.ADVENTURE:
		_cleanup_finished_slot(slot_id)
		if not _pending_terminal_record(slot_id).is_empty():
			return {}
	var primary := slot_path(category, slot_id)
	var temporary := slot_path(category, slot_id, TEMP_FILE)
	var can_recover := _writer_owner(temporary) == 0
	var incompatible := false
	for filename in [SAVE_FILE, BACKUP_FILE]:
		var path := slot_path(category, slot_id, filename)
		var snapshot := _read_snapshot(path)
		var session := _restore_snapshot(snapshot, maps_by_id, category, slot_id)
		if session == null:
			if _has_external_incompatibility(snapshot, maps_by_id, category, slot_id):
				return {}
			incompatible = incompatible or not snapshot.is_empty()
			continue
		if category == PlaythroughCategory.ADVENTURE and (session.expedition.stage == ExpeditionState.RESULT or _result_blocks_resume(session.expedition.expedition_id)):
			return {}
		if can_recover and FileAccess.file_exists(temporary):
			DirAccess.remove_absolute(temporary)
		_bind_saved(session, slot_id, snapshot, path)
		return {"session": session, "slot_id": slot_id, "order": session._save_order}
	if not can_recover or incompatible:
		return {}
	var pending := _read_snapshot(temporary)
	if not pending.has("storage_digest"):
		return {}
	var session := _restore_snapshot(pending, maps_by_id, category, slot_id)
	if session == null or (category == PlaythroughCategory.ADVENTURE and (session.expedition.stage == ExpeditionState.RESULT or _result_blocks_resume(session.expedition.expedition_id))):
		return {}
	if _rename_file(temporary, primary) != OK:
		return {}
	_bind_saved(session, slot_id, pending, primary)
	return {"session": session, "slot_id": slot_id, "order": session._save_order}

func _latest_entry(maps_by_id: Dictionary, category: String) -> Dictionary:
	var latest: Dictionary = {}
	for slot_id in range(FIRST_SLOT, slot_limit(category) + 1):
		var entry := _slot_entry(maps_by_id, category, slot_id)
		if not entry.is_empty() and (latest.is_empty() or int(entry.order) > int(latest.order)):
			latest = entry
	return latest


func latest_slot_id(maps_by_id: Dictionary, category: String = PlaythroughCategory.CAMPAIGN) -> int:
	return int(_latest_entry(maps_by_id, category).get("slot_id", 0))


func load_game(maps_by_id: Dictionary, category: String = PlaythroughCategory.CAMPAIGN, slot_id: int = 0) -> GameSession:
	last_error = ""
	if not supports_category(category) or (slot_id != 0 and not _valid_slot(category, slot_id)):
		last_error = "Недопустимый слот прохождения."
		return null
	var entry := _latest_entry(maps_by_id, category) if slot_id == 0 else _slot_entry(maps_by_id, category, slot_id)
	if entry.is_empty():
		last_error = "Сохранение отсутствует, повреждено или несовместимо с картами."
		return null
	var session: GameSession = entry.session
	session._save_slot_id = int(entry.slot_id)
	return session


func has_valid_save(maps_by_id: Dictionary, category: String = PlaythroughCategory.CAMPAIGN, slot_id: int = 0) -> bool:
	if not supports_category(category):
		return false
	if slot_id != 0:
		return not _slot_entry(maps_by_id, category, slot_id).is_empty()
	for candidate in range(FIRST_SLOT, slot_limit(category) + 1):
		if not _slot_entry(maps_by_id, category, candidate).is_empty():
			return true
	return false


func _read_session(path: String, maps_by_id: Dictionary, category: String, slot_id: int) -> GameSession:
	if not FileAccess.file_exists(path):
		return null
	return _decode_session(_read_text(path), maps_by_id, category, slot_id)


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	return file.get_as_text()


func _decode_session(content: String, maps_by_id: Dictionary, category: String, slot_id: int) -> GameSession:
	if content.is_empty():
		return null
	return _restore_snapshot(_read_checked(content), maps_by_id, category, slot_id)


static func _valid_save_order(value: Variant) -> bool:
	return ProgressSnapshotCodec._is_integer(value) and int(value) > 0 and int(value) < MAX_SAVE_ORDER


static func _snapshot_matches_slot(snapshot: Dictionary, category: String, slot_id: int) -> bool:
	if snapshot.is_empty() or snapshot.get("playthrough_category", PlaythroughCategory.CAMPAIGN) != category or (snapshot.has("storage_id") != snapshot.has("storage_digest")) or (snapshot.has("storage_id") and not PlaythroughIdentity.is_valid(snapshot.storage_id, STORAGE_ID_PREFIX)):
		return false
	if not snapshot.has("save_slot_id") and not snapshot.has("save_order"):
		return category == PlaythroughCategory.CAMPAIGN and slot_id == FIRST_SLOT
	return ProgressSnapshotCodec._is_integer(snapshot.get("save_slot_id")) and int(snapshot.save_slot_id) == slot_id and _valid_save_order(snapshot.get("save_order"))


func _restore_snapshot(snapshot: Dictionary, maps_by_id: Dictionary, category: String, slot_id: int) -> GameSession:
	if not _snapshot_matches_slot(snapshot, category, slot_id):
		return null
	var campaigns: Dictionary = _load_campaigns(maps_by_id) if category == PlaythroughCategory.CAMPAIGN else {}
	if category == PlaythroughCategory.CAMPAIGN and not campaign_library.last_error.is_empty():
		return null
	return GameSession.from_progress_snapshot(snapshot, maps_by_id if category == PlaythroughCategory.CAMPAIGN else {}, campaigns)


func _has_external_incompatibility(snapshot: Dictionary, maps_by_id: Dictionary, category: String, slot_id: int) -> bool:
	if not _snapshot_matches_slot(snapshot, category, slot_id) or not ProgressSnapshotCodec._is_integer(snapshot.get("version")) or not snapshot.get("party") is Dictionary or not snapshot.get("floors") is Dictionary or not snapshot.get("current_map_id") is String:
		return false
	var version := int(snapshot.version)
	if version > ProgressSnapshotCodec.FORMAT_VERSION:
		return true
	if category != PlaythroughCategory.CAMPAIGN or not snapshot.floors.has(snapshot.current_map_id):
		return false
	for map_id in snapshot.floors:
		var floor: Variant = snapshot.floors[map_id]
		if not map_id is String or not floor is Dictionary or floor.get("map_id") != map_id:
			return false
	for map_id in snapshot.floors:
		var map_ref := maps_by_id.get(map_id) as DungeonMap
		if map_ref == null:
			return true
		var signature: Variant = snapshot.floors[map_id].get("map_signature")
		if signature is String and not ProgressSnapshotCodec.matches_map_signature(map_ref, signature, version >= ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION, version < ProgressSnapshotCodec.FORMAT_VERSION):
			return true
	var campaign_id: Variant = snapshot.get("campaign_id", "")
	if campaign_id is String and not campaign_id.is_empty():
		var campaigns := _load_campaigns(maps_by_id)
		var campaign := campaigns.get(campaign_id) as CampaignDefinition
		if campaign == null or not campaign_library.last_error.is_empty():
			return true
		for map_id in snapshot.floors:
			if not campaign.map_ids.has(map_id):
				return true
	return false


func _load_campaigns(maps_by_id: Dictionary) -> Dictionary:
	return campaign_library.load_for_game(maps_by_id)


func _is_incompatible_save(path: String, maps_by_id: Dictionary, category: String, slot_id: int) -> bool:
	var snapshot := _read_snapshot(path)
	return not snapshot.is_empty() and _restore_snapshot(snapshot, maps_by_id, category, slot_id) == null
