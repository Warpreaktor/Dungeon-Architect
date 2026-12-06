class_name DungeonGenerationProfile
extends Resource

@export var display_name: String
@export var strategy_id: String
@export var algorithm_version: int = 1
@export_range(1, 32) var max_attempts: int = 8
@export var default_size: Vector2i
@export var small_size: Vector2i = Vector2i(16, 16)
@export var large_size: Vector2i = Vector2i(64, 64)
@export var minimum_size: int
@export var compact_minimum_size: int
@export var compact_room_min_size: int
@export var compact_corridor_min_length: int
@export var room_shape: String
@export var room_min_size: int
@export var room_max_size: int
@export var room_slot_size: int
@export_range(0.0, 1.0) var room_density: float
@export var corridor_bend_depth: int
@export var corridor_min_length: int
@export var corridor_max_length: int
@export_range(0.0, 1.0) var corridor_winding: float
@export_range(0.0, 1.0) var branch_chance: float
@export_range(0.0, 1.0) var dead_end_chance: float
@export_range(0.0, 1.0) var bypass_chance: float
@export_range(0.0, 1.0) var loop_chance: float
@export var route_detours: bool
@export_range(0.0, 1.0) var door_chance: float
@export var secret_area_count: int
@export var theme: String
@export_range(0.0, 1.0) var dense_floor_target: float = 0.5
@export_range(1, 32) var dense_run_length: int = 6


func validation_error() -> String:
	if display_name.strip_edges().is_empty() or not ResourceCatalog.is_valid_id(strategy_id) or algorithm_version < 1:
		return "invalid_profile_identity"
	if max_attempts < 1 or max_attempts > 32:
		return "invalid_attempt_limit"
	if minimum_size < 3 or minimum_size > DungeonMap.MAX_SIZE or not accepts_size(default_size):
		return "invalid_profile_size"
	if compact_minimum_size != 0 and (compact_minimum_size < 3 or compact_minimum_size >= minimum_size or compact_room_min_size < 1 or compact_room_min_size > room_min_size or compact_corridor_min_length < 1 or compact_corridor_min_length > corridor_min_length or 2 * compact_room_min_size + compact_corridor_min_length > compact_minimum_size - 2):
		return "invalid_compact_size"
	if room_shape not in ["rectangular", "irregular", "mixed"] or room_min_size < 1 or room_max_size < room_min_size or room_min_size > minimum_size - 2:
		return "invalid_room_settings"
	if room_slot_size != 0 and (room_slot_size < room_min_size or room_slot_size > DungeonMap.MAX_SIZE):
		return "invalid_room_slot_size"
	if corridor_min_length < 1 or corridor_max_length < corridor_min_length or corridor_min_length > (minimum_size - 2) * (minimum_size - 2) - 1:
		return "invalid_corridor_settings"
	if corridor_bend_depth < 0 or corridor_bend_depth > DungeonMap.MAX_SIZE or (corridor_bend_depth > 0 and corridor_min_length < 3):
		return "invalid_corridor_bend_depth"
	for chance: float in [room_density, corridor_winding, branch_chance, dead_end_chance, bypass_chance, loop_chance, door_chance]:
		if not is_finite(chance) or chance < 0.0 or chance > 1.0:
			return "invalid_probability"
	if secret_area_count < 0 or secret_area_count > (minimum_size - 2) * (minimum_size - 2) - 2:
		return "invalid_secret_count"
	if not is_finite(dense_floor_target) or dense_floor_target <= 0.0 or dense_floor_target >= 1.0 or dense_run_length < 1 or dense_run_length > 32:
		return "invalid_density_settings"
	if theme != DungeonMap.DEFAULT_THEME:
		return "invalid_theme"
	return ""


func accepts_size(size: Vector2i) -> bool:
	return size.x >= minimum_size and size.y >= minimum_size and size.x <= DungeonMap.MAX_SIZE and size.y <= DungeonMap.MAX_SIZE


func accepts_adventure_size(size: Vector2i) -> bool:
	return accepts_size(size) or (compact_minimum_size > 0 and size.x >= compact_minimum_size and size.y >= compact_minimum_size and size.x <= DungeonMap.MAX_SIZE and size.y <= DungeonMap.MAX_SIZE)


func size_presets() -> Dictionary:
	var minimum := Vector2i(minimum_size, minimum_size)
	var maximum := Vector2i(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)
	return {
		"small": small_size.clamp(minimum, default_size),
		"medium": default_size,
		"large": large_size.clamp(default_size, maximum)
	}


func settings_for(size: Vector2i, compact: bool = false) -> Dictionary:
	var interior := size - Vector2i(2, 2)
	var room_min := compact_room_min_size if compact else room_min_size
	var corridor_min := compact_corridor_min_length if compact else corridor_min_length
	return {
		"max_attempts": max_attempts,
		"room_shape": room_shape,
		"room_min_size": room_min,
		"room_max_size": mini(room_max_size, mini(interior.x, interior.y)),
		"room_slot_size": room_slot_size if room_slot_size > 0 else room_min,
		"room_density": room_density,
		"corridor_min_length": corridor_min,
		"corridor_max_length": mini(corridor_max_length, interior.x * interior.y - 1),
		"corridor_winding": corridor_winding,
		"corridor_bend_depth": corridor_bend_depth if corridor_min >= 3 else 0,
		"branch_chance": branch_chance,
		"dead_end_chance": dead_end_chance,
		"bypass_chance": bypass_chance,
		"loop_chance": loop_chance,
		"route_detours": route_detours,
		"door_chance": door_chance,
		"secret_area_count": secret_area_count,
		"theme": theme
	}
