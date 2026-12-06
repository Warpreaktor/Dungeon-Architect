class_name AdventureLoadingScreen
extends Control

signal back_requested
signal retry_requested

@export var messages: AdventureLoadingMessages
@onready var _status: Label = %Status
@onready var _timer: Timer = %MessageTimer
@onready var _back: Button = %Back
@onready var _retry: Button = %Retry
var _message_index := 0


func _ready() -> void:
	_back.pressed.connect(func() -> void: back_requested.emit())
	_retry.pressed.connect(func() -> void: retry_requested.emit())
	_timer.timeout.connect(_next_message)
	hide_loading()


func show_loading() -> void:
	if visible and not _retry.visible:
		return
	_retry.hide()
	_message_index = 0
	_update_message()
	show()
	if messages != null and messages.messages.size() > 1:
		_timer.start(maxf(messages.interval_seconds, 0.1))
	_back.grab_focus()


func show_error(message: String) -> void:
	_timer.stop()
	_status.text = message
	_retry.show()
	_retry.grab_focus()


func hide_loading() -> void:
	_timer.stop()
	_retry.hide()
	hide()


func _next_message() -> void:
	if messages == null or messages.messages.is_empty():
		return
	_message_index = (_message_index + 1) % messages.messages.size()
	_update_message()


func _update_message() -> void:
	_status.text = messages.messages[_message_index] if messages != null and not messages.messages.is_empty() else "Подготовка подземелья…"


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
