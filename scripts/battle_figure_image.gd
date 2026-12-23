@tool
class_name BattleFigureImage
extends TextureRect

var preview_visual_profile: CombatVisualProfile
var preview_texture_active: bool = false


func _validate_property(property: Dictionary) -> void:
	if property.name == "texture" and preview_texture_active:
		property.usage &= ~PROPERTY_USAGE_STORAGE
