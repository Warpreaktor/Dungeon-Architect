@tool
class_name AdventureRouteIllustration
extends TextureRect

@export var location: AdventureLocationDefinition:
	set(value):
		if location != null and location.changed.is_connected(_refresh_illustration):
			location.changed.disconnect(_refresh_illustration)
		location = value
		if location != null and not location.changed.is_connected(_refresh_illustration):
			location.changed.connect(_refresh_illustration)
		_refresh_illustration()


func _ready() -> void:
	_refresh_illustration()


func configure_theme(theme_id: String) -> void:
	location = AdventureLocationCatalog.for_theme(theme_id)


func _refresh_illustration() -> void:
	texture = location.illustration if location != null else null
