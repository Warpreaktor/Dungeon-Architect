class_name GenerationCancellation
extends RefCounted

var _mutex := Mutex.new()
var _cancelled := false


func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()


func is_cancelled() -> bool:
	_mutex.lock()
	var cancelled := _cancelled
	_mutex.unlock()
	return cancelled


static func requested(cancellation: GenerationCancellation) -> bool:
	return cancellation != null and cancellation.is_cancelled()
