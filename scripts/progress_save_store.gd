class_name ProgressSaveStore
extends RefCounted

const DEFAULT_DIRECTORY := "user://saves"
const SAVE_FILE := "progress.json"
const BACKUP_FILE := "progress.json.bak"
const TEMP_FILE := "progress.json.tmp"
const PROFILE_PATH := "res://data/playthrough_saves.tres"
const FIRST_SLOT := 1
const MAX_SAVE_ORDER := 9007199254740991

var directory: String
var campaign_library: CampaignLibrary
var last_error: String = ""
var profile: PlaythroughSaveProfile


func _init(save_directory: String = DEFAULT_DIRECTORY, campaign_directory: String = CampaignLibrary.DIRECTORY, save_profile: PlaythroughSaveProfile = null) -> void:
	directory = save_directory
	campaign_library = CampaignLibrary.new(campaign_directory)
	profile = save_profile if save_profile != null else load(PROFILE_PATH) as PlaythroughSaveProfile


func save_game(session: GameSession, maps_by_id: Dictionary, slot_id: int = 0) -> bool:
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
	if category == PlaythroughCategory.ADVENTURE and (session.expedition == null or session.expedition.stage == ExpeditionState.RESULT):
		last_error = "Экспедицию нельзя сохранить для продолжения."
		return false
	var save_path := slot_path(category, slot_id)
	var backup_path := slot_path(category, slot_id, BACKUP_FILE)
	var temp_path := slot_path(category, slot_id, TEMP_FILE)
	if bound_slot == 0 and slot_occupied(category, slot_id):
		last_error = "Слот уже занят."
		return false
	if category == PlaythroughCategory.ADVENTURE:
		for other_slot in range(FIRST_SLOT, slot_limit(category) + 1):
			for filename in [SAVE_FILE, BACKUP_FILE]:
				var existing := _read_snapshot(slot_path(category, other_slot, filename))
				if not _snapshot_matches_slot(existing, category, other_slot):
					continue
				var existing_expedition: Variant = existing.get("expedition", {})
				if not existing_expedition is Dictionary:
					continue
				var existing_id: String = str(existing_expedition.get("expedition_id", ""))
				if (other_slot != slot_id and existing_id == session.expedition.expedition_id) or (other_slot == slot_id and (existing_id != session.expedition.expedition_id or existing_expedition.get("stage") == ExpeditionState.RESULT)):
					last_error = "Экспедиция принадлежит другому сохранению."
					return false
	var campaigns: Dictionary = _load_campaigns(maps_by_id) if category == PlaythroughCategory.CAMPAIGN else {}
	if category == PlaythroughCategory.CAMPAIGN and not campaign_library.last_error.is_empty():
		last_error = campaign_library.last_error
		return false
	var snapshot: Dictionary = session.progress_snapshot()
	if snapshot.is_empty() or GameSession.from_progress_snapshot(snapshot, maps_by_id, campaigns) == null:
		last_error = "Текущее прохождение нельзя сохранить."
		return false
	snapshot["save_slot_id"] = slot_id
	snapshot["save_order"] = _next_save_order(category)
	var serialized: String = JSON.stringify(snapshot, "\t", true, true)
	if _decode_session(serialized, maps_by_id, category, slot_id) == null:
		last_error = "Не удалось проверить данные прохождения."
		return false

	var save_exists: bool = FileAccess.file_exists(save_path)
	var backup_exists: bool = FileAccess.file_exists(backup_path)
	var save_valid: bool = save_exists and _read_session(save_path, maps_by_id, category, slot_id) != null
	var backup_valid: bool = backup_exists and _read_session(backup_path, maps_by_id, category, slot_id) != null
	if (save_exists and not save_valid and _is_incompatible_save(save_path, maps_by_id, category, slot_id)) or (backup_exists and not backup_valid and _is_incompatible_save(backup_path, maps_by_id, category, slot_id)):
		last_error = "Существующее сохранение несовместимо; перезапись отменена."
		return false
	if (save_exists or backup_exists) and not save_valid and not backup_valid:
		last_error = "Существующее сохранение повреждено или несовместимо; перезапись отменена."
		return false
	if not DirAccess.dir_exists_absolute(directory):
		var mkdir_error: int = DirAccess.make_dir_recursive_absolute(directory)
		if mkdir_error != OK:
			last_error = "Не удалось создать папку сохранений: %s" % error_string(mkdir_error)
			return false

	var writer: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if writer == null:
		last_error = "Не удалось открыть временный файл: %s" % error_string(FileAccess.get_open_error())
		return false
	writer.store_string(serialized)
	writer.flush()
	var write_error: int = writer.get_error()
	writer = null
	if write_error != OK:
		last_error = "Не удалось записать прохождение: %s" % error_string(write_error)
		return false
	if _read_text(temp_path) != serialized or _read_session(temp_path, maps_by_id, category, slot_id) == null:
		last_error = "Проверка записанного файла не пройдена."
		return false

	if save_valid:
		if backup_exists:
			var remove_error: int = DirAccess.remove_absolute(backup_path)
			if remove_error != OK:
				last_error = "Не удалось обновить резервную копию: %s" % error_string(remove_error)
				return false
		var backup_error: int = DirAccess.rename_absolute(save_path, backup_path)
		if backup_error != OK:
			last_error = "Не удалось защитить предыдущее сохранение: %s" % error_string(backup_error)
			return false
	elif save_exists:
		var remove_error: int = DirAccess.remove_absolute(save_path)
		if remove_error != OK:
			last_error = "Не удалось заменить повреждённый файл: %s" % error_string(remove_error)
			return false

	var promote_error: int = DirAccess.rename_absolute(temp_path, save_path)
	if promote_error != OK:
		if save_valid and not FileAccess.file_exists(save_path):
			DirAccess.rename_absolute(backup_path, save_path)
		last_error = "Не удалось завершить сохранение: %s" % error_string(promote_error)
		return false
	session._save_slot_id = slot_id
	return true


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
	for filename in [SAVE_FILE, BACKUP_FILE, TEMP_FILE]:
		if FileAccess.file_exists(slot_path(category, slot_id, filename)):
			return true
	return false


func first_free_slot(category: String) -> int:
	for slot_id in range(FIRST_SLOT, slot_limit(category) + 1):
		if not slot_occupied(category, slot_id):
			return slot_id
	return 0


func _read_snapshot(path: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(_read_text(path)) != OK or not json.data is Dictionary:
		return {}
	return json.data


func _order(snapshot: Dictionary, path: String) -> int:
	var order: Variant = snapshot.get("save_order")
	if _valid_save_order(order):
		return int(order)
	return FileAccess.get_modified_time(path) * 1000


func _next_save_order(category: String) -> int:
	var order := int(Time.get_unix_time_from_system() * 1000)
	for slot_id in range(FIRST_SLOT, slot_limit(category) + 1):
		for filename in [SAVE_FILE, BACKUP_FILE]:
			var path := slot_path(category, slot_id, filename)
			var snapshot := _read_snapshot(path)
			if _snapshot_matches_slot(snapshot, category, slot_id):
				order = maxi(order, _order(snapshot, path) + 1)
	return order


func _slot_entry(maps_by_id: Dictionary, category: String, slot_id: int) -> Dictionary:
	if not _valid_slot(category, slot_id):
		return {}
	for filename in [SAVE_FILE, BACKUP_FILE]:
		var path := slot_path(category, slot_id, filename)
		var snapshot := _read_snapshot(path)
		var session := _restore_snapshot(snapshot, maps_by_id, category, slot_id)
		if session == null:
			continue
		if category == PlaythroughCategory.ADVENTURE and session.expedition.stage == ExpeditionState.RESULT:
			return {}
		return {"session": session, "slot_id": slot_id, "order": _order(snapshot, path)}
	return {}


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
	var json := JSON.new()
	if json.parse(content) != OK or not json.data is Dictionary:
		return null
	return _restore_snapshot(json.data, maps_by_id, category, slot_id)


func _valid_save_order(value: Variant) -> bool:
	return ProgressSnapshotCodec._is_integer(value) and int(value) > 0 and int(value) < MAX_SAVE_ORDER


func _snapshot_matches_slot(snapshot: Dictionary, category: String, slot_id: int) -> bool:
	if snapshot.is_empty() or snapshot.get("playthrough_category", PlaythroughCategory.CAMPAIGN) != category:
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


func _load_campaigns(maps_by_id: Dictionary) -> Dictionary:
	return campaign_library.load_for_game(maps_by_id)


func _is_incompatible_save(path: String, maps_by_id: Dictionary, category: String, slot_id: int) -> bool:
	var content := _read_text(path)
	var json := JSON.new()
	return json.parse(content) == OK and json.data is Dictionary and _decode_session(content, maps_by_id, category, slot_id) == null
