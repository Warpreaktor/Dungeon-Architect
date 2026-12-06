class_name ExpeditionGenerationWorker
extends RefCounted

var _thread: Thread
var _cancellation: GenerationCancellation
var _scope: Dictionary = {}


func is_running() -> bool:
	return _thread != null


static func scope_for(job: Dictionary, revision: int, owner_id: int, include_ready: bool = false) -> Dictionary:
	if job.get("status") != ExpeditionPreparation.PENDING and not (include_ready and job.get("status") == ExpeditionPreparation.READY):
		return {}
	return {"owner_id": owner_id, "revision": revision, "job_id": job.get("id"),
		"expedition_id": job.get("expedition_id"), "raid_number": job.get("raid_number"),
		"map_id": job.get("map_id"), "input_signature": job.get("input_hash")}


func matches_scope(scope: Dictionary) -> bool:
	return is_running() and not scope.is_empty() and _scope == scope and not _cancellation.is_cancelled()


func start(request: Dictionary, revision: int, owner_id: int = 0) -> Error:
	if _thread != null:
		return ERR_BUSY
	if not request.get("job") is Dictionary or request.job.get("status") != ExpeditionPreparation.PENDING or not ExpeditionState._json_value(request):
		return ERR_INVALID_PARAMETER
	ExpeditionPreparation.prepare_worker()
	_cancellation = GenerationCancellation.new()
	_scope = scope_for(request.job, revision, owner_id)
	_thread = Thread.new()
	var error := _thread.start(_compute_verified.bind(request.duplicate(true), _cancellation), Thread.PRIORITY_LOW)
	if error != OK:
		_clear()
	return error


func poll() -> Dictionary:
	if _thread == null or _thread.is_alive():
		return {}
	var result: Variant = _thread.wait_to_finish()
	var cancelled := _cancellation.is_cancelled()
	var completion := {"scope": _scope.duplicate(), "cancelled": cancelled, "result": {}, "verification": null}
	if not cancelled and result is Dictionary:
		completion.result = result.get("result", {})
		completion.verification = result.get("verification")
	_clear()
	return completion


class VerifiedResult extends RefCounted:
	var _hash := ""

	func matches(result: Dictionary) -> bool:
		return not _hash.is_empty() and _hash == ExpeditionPreparation._signature(result)


static func _compute_verified(request: Dictionary, cancellation: GenerationCancellation) -> Dictionary:
	var result := ExpeditionPreparation.compute(request, cancellation)
	if result.is_empty() or cancellation.is_cancelled():
		return {}
	var verification := VerifiedResult.new()
	verification._hash = ExpeditionPreparation._signature(result)
	return {"result": result, "verification": verification}


func cancel() -> void:
	if _cancellation != null:
		_cancellation.cancel()


func shutdown() -> void:
	cancel()
	if _thread != null:
		_thread.wait_to_finish()
	_clear()


func _clear() -> void:
	_thread = null
	_cancellation = null
	_scope = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _thread != null:
		_cancellation.cancel()
		_thread.wait_to_finish()
