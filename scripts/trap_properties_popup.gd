class_name TrapPropertiesPopup
extends PopupPanel

signal configuration_changed(entity_id: String, settings: Dictionary)

var _entity_id: String = ""
@onready var preferred_size: Vector2i = size
@onready var _title: Label = %Title
@onready var _trap_fields: TrapConfigurationFields = %TrapFields


func _ready() -> void:
	%CancelButton.pressed.connect(hide)
	%SaveButton.pressed.connect(_save)


func configure(entity: Dictionary) -> void:
	_entity_id = str(entity["id"])
	var definition: TrapDefinition = TrapCatalog.get_trap(DungeonMap.trap_id(entity))
	if definition == null:
		return
	_title.text = definition.display_name
	_trap_fields.configure(definition, TrapCatalog.settings(entity))


func _save() -> void:
	configuration_changed.emit(_entity_id, _trap_fields.values())
	hide()
