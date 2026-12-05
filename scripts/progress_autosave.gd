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
