class_name TrapConfigurationFields
extends VBoxContainer

@onready var _visible: CheckButton = %VisibleTrap
var _definition: TrapDefinition


func configure(definition: TrapDefinition, settings: Dictionary) -> void:
	_definition = definition
	visible = definition != null
	if definition != null:
		_visible.button_pressed = not bool(TrapCatalog.normalize_settings(definition, settings)["hidden"])


func values() -> Dictionary:
	return {"hidden": not _visible.button_pressed} if _definition != null else {}
