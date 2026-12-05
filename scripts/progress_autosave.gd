class_name ProgressAutosave
extends RefCounted

var store: ProgressSaveStore
var maps: Dictionary
var last_error: String = ""


func _init(save_store: ProgressSaveStore, maps_by_id: Dictionary) -> void:
	store = save_store
	maps = maps_by_id.duplicate()


func checkpoint(session: GameSession) -> bool:
	if session.save_slot_id() <= 0 or not PlaythroughCategory.is_persistent(session.playthrough_category()):
		return false
	var saved := false
	if session.expedition != null and session.expedition.stage == ExpeditionState.RESULT:
		saved = store.finalize_adventure(session)
	elif session.is_party_defeated() and session.expedition == null:
		return false
	else:
		saved = store.save_game(session, maps)
	last_error = "" if saved else store.last_error
	return saved
