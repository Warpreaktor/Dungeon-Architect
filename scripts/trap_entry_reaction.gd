class_name TrapEntryReaction
extends Resource


func can_request(_session: GameSession, _trap: TrapDefinition, _entity: Dictionary, _cell: Vector2i, _origin: Vector2i) -> bool:
	return false


func begin(_session: GameSession, _trap: TrapDefinition, _entity: Dictionary, _cell: Vector2i, _origin: Vector2i, _opened_door_id: String) -> void:
	pass


func resolve(_session: GameSession, _trap: TrapDefinition, _entity: Dictionary, _choice: String, _actor_index: int) -> bool:
	return false


func supports_forecast() -> bool:
	return false
