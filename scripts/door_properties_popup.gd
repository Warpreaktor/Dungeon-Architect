class_name DoorPropertiesPopup
extends PopupPanel

signal configuration_changed(door_id: String, lock_id: String, trap_message: String, remove_trap: bool, settings: Dictionary)

var _door_id: String = ""
var _trap_id: String = ""
var _remove_trap: bool = false
@onready var preferred_size: Vector2i = size
@onready var _selector: OptionButton = %LockSelector
@onready var _secret: CheckBox = %Secret
@onready var _difficulty: SpinBox = %Difficulty
@onready var _difficulty_label: Label = %DifficultyLabel
@onready var _trap_title: Label = %TrapTitle
@onready var _trap_message: TextEdit = %TrapMessage
@onready var _remove_button: Button = %RemoveTrap
@onready var _trap_fields: TrapConfigurationFields = %TrapFields


func _ready() -> void:
	for lock_id in LockCatalog.LOCK_IDS:
		var item: ItemDefinition = ItemCatalog.get_item(lock_id)
		_selector.add_icon_item(item.icon, LockCatalog.label(lock_id))
		_selector.set_item_metadata(_selector.item_count - 1, lock_id)
	_selector.add_item(LockCatalog.label(LockCatalog.UNLOCKED))
	_selector.set_item_metadata(_selector.item_count - 1, LockCatalog.UNLOCKED)
	_secret.toggled.connect(_on_secret_toggled)
	_remove_button.pressed.connect(_mark_trap_for_removal)
	%CancelButton.pressed.connect(hide)
	%SaveButton.pressed.connect(_save)


func _on_secret_toggled(enabled: bool) -> void:
	_selector.disabled = enabled
	if enabled:
		_selector.select(_selector.item_count - 1)
	_difficulty.editable = enabled
	_difficulty_label.visible = enabled
	_difficulty.visible = enabled


func configure(door_id: String, lock_id: String, trap_id: String = "", trap_message: String = "", settings: Dictionary = {}, secret: bool = false, difficulty: int = DungeonMap.DEFAULT_SECRET_DIFFICULTY, secret_allowed: bool = true) -> void:
	_door_id = door_id
	_trap_id = trap_id
	_remove_trap = false
	for index in range(_selector.item_count):
		if str(_selector.get_item_metadata(index)) == LockCatalog.normalize(lock_id):
			_selector.select(index)
			break
	_secret.disabled = not secret_allowed and not secret
	_secret.button_pressed = secret
	_secret.toggled.emit(secret)
	_difficulty.value = difficulty
	_trap_message.text = trap_message
	_trap_message.placeholder_text = TrapCatalog.get_trap(trap_id).trigger_message if not trap_id.is_empty() else ""
	_trap_fields.configure(TrapCatalog.get_trap(trap_id) if not trap_id.is_empty() else null, settings)
	_refresh_trap_fields()


func _mark_trap_for_removal() -> void:
	_remove_trap = true
	_refresh_trap_fields()


func _refresh_trap_fields() -> void:
	if _trap_id.is_empty():
		_trap_title.text = "Ловушка: нет"
	elif _remove_trap:
		_trap_title.text = "Ловушка будет снята после сохранения"
	else:
		_trap_title.text = "%s · сообщение" % TrapCatalog.get_trap(_trap_id).display_name
	_trap_message.visible = not _trap_id.is_empty() and not _remove_trap
	_remove_button.visible = not _trap_id.is_empty() and not _remove_trap
	_trap_fields.visible = _remove_button.visible


func _save() -> void:
	var settings := _trap_fields.values()
	settings["secret"] = _secret.button_pressed
	settings["secret_difficulty"] = int(_difficulty.value)
	configuration_changed.emit(_door_id, str(_selector.get_selected_metadata()), _trap_message.text, _remove_trap, settings)
	hide()
