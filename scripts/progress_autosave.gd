class_name ProgressAutosave
extends RefCounted

var store: ProgressSaveStore
var maps: Dictionary
var last_error: String = ""
var _asynchronous: bool
var _worker: Thread
var _in_flight: Dictionary = {}
var _pending: Dictionary = {}
var _last_saved: Dictionary = {}
var _last_saved_hash := ""
var _writer_path := ""
var _blocked := false
var _adventure_resources_prepared := false


func _init(save_store: ProgressSaveStore, maps_by_id: Dictionary, asynchronous: bool = false) -> void:
	store = save_store
	maps = maps_by_id.duplicate()
	_asynchronous = asynchronous


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _worker != null:
		_discard_work()


func checkpoint(session: GameSession) -> bool:
	if session.save_slot_id() <= 0 or not PlaythroughCategory.is_persistent(session.playthrough_category()):
		return false
	if session.expedition != null and session.expedition.stage == ExpeditionState.RESULT:
		_discard_work()
		return _report(store.finalize_adventure(session))
	if session.is_party_defeated() and session.expedition == null:
		_discard_work()
		return false
	if not _asynchronous:
		return _report(store.save_game(session, maps))
	var snapshot := session.progress_snapshot()
	if snapshot.is_empty():
		last_error = "Текущее прохождение нельзя сохранить."
		return false
	_pending = snapshot.duplicate(true)
	_blocked = false
	return poll(session)


func poll(session: GameSession) -> bool:
	if _blocked:
		return true
	if _worker != null:
		if _worker.is_alive():
			return true
		if not _finish_work(session):
			return false
	if _pending.is_empty():
		return true
	var snapshot := _pending
	_pending = {}
	if snapshot == _last_saved and not _last_saved_hash.is_empty():
		var path := store.slot_path(session.playthrough_category(), session.save_slot_id())
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == _last_saved_hash:
			last_error = ""
			return true
	return _start_work(session, snapshot)


func has_pending_write() -> bool:
	return not _blocked and (_worker != null or not _pending.is_empty())


func flush(session: GameSession) -> bool:
	if not _asynchronous or (session.expedition != null and session.expedition.stage == ExpeditionState.RESULT):
		return checkpoint(session)
	if session.is_party_defeated() and session.expedition == null:
		_discard_work()
		return true
	var snapshot := session.progress_snapshot()
	if snapshot.is_empty():
		last_error = "Текущее прохождение нельзя сохранить."
		return false
	_pending = snapshot.duplicate(true)
	_blocked = false
	if _worker != null and not _finish_work(session):
		return false
	if not poll(session):
		return false
	return _finish_work(session) if _worker != null else true


func _start_work(session: GameSession, snapshot: Dictionary) -> bool:
	var path := store.slot_path(session.playthrough_category(), session.save_slot_id(), ProgressSaveStore.TEMP_FILE)
	var owner := get_instance_id()
	if not ProgressSaveStore.reserve_writer(path, owner):
		_pending = snapshot
		_blocked = true
		last_error = "Сохранение уже записывается."
		return false
	_writer_path = path
	_in_flight = snapshot
	var prepared := snapshot.duplicate(true)
	store.prepare_metadata(prepared, session, session.save_slot_id())
	if session.expedition != null and not _adventure_resources_prepared and _has_dungeon_content(snapshot):
		ExpeditionPreparation.prepare_worker()
		_adventure_resources_prepared = true
	_worker = Thread.new()
	if _worker.start(ProgressAutosave._serialize.bind(prepared, path, owner)) != OK:
		_worker = null
		_release_writer()
		_in_flight = {}
		_pending = snapshot
		_blocked = true
		last_error = "Не удалось запустить сохранение."
		return false
	return true


static func _has_dungeon_content(snapshot: Dictionary) -> bool:
	var expedition: Dictionary = snapshot.get("expedition", {})
	return not snapshot.floors.is_empty() or not expedition.get("offers", []).is_empty() or not expedition.get("generation", {}).is_empty()


static func _serialize(snapshot: Dictionary, path: String, owner: int) -> Dictionary:
	var serialized := ProgressSaveStore.serialize_checked(snapshot)
	var result := {"snapshot": snapshot, "json": serialized, "path": path, "owner": owner}
	if snapshot.get("playthrough_category") == PlaythroughCategory.ADVENTURE:
		var verification := ProgressSaveStore.AdventureSaveVerification.verify(snapshot, serialized, int(snapshot.save_slot_id))
		if verification == null:
			result["error"] = "Не удалось проверить данные прохождения."
			return result
		result["verification"] = verification
	result["error"] = ProgressSaveStore.write_temporary(path, serialized)
	return result


func _finish_work(session: GameSession) -> bool:
	var prepared: Dictionary = _worker.wait_to_finish()
	_worker = null
	var saved := false
	if not str(prepared.error).is_empty():
		last_error = prepared.error
	else:
		saved = store.save_game(session, maps, 0, "", prepared)
		last_error = "" if saved else store.last_error
	_release_writer()
	if saved:
		_last_saved = _in_flight
		_last_saved_hash = str(prepared.json).sha256_text()
	elif _pending.is_empty():
		_pending = _in_flight
	_in_flight = {}
	_blocked = not saved
	return saved


func _release_writer() -> void:
	ProgressSaveStore.release_writer(_writer_path, get_instance_id())
	_writer_path = ""


func _discard_work() -> void:
	if _worker != null:
		_worker.wait_to_finish()
		_worker = null
		if FileAccess.file_exists(_writer_path):
			DirAccess.remove_absolute(_writer_path)
		_release_writer()
	_in_flight = {}
	_pending = {}


func _report(saved: bool) -> bool:
	last_error = "" if saved else store.last_error
	return saved
