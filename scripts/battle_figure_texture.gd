@tool
extends TextureRect


func _validate_property(property: Dictionary) -> void:
	if not Engine.is_editor_hint() or not has_meta(&"_editor_preview"):
		return
	if property.name in [
		&"texture", &"flip_h", &"offset_left", &"offset_top", &"offset_right", &"offset_bottom",
		&"metadata/_editor_preview", &"metadata/combat_figure", &"metadata/combat_profile",
	]:
		property.usage = int(property.usage) & ~PROPERTY_USAGE_STORAGE
