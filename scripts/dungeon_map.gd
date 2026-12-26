class_name DungeonMap
extends RefCounted

## Логическая модель карты. Никаких Node2D, Sprite и других графических узлов.
## Поверхность и сущности хранятся раздельно; у клетки может быть несколько сущностей.

const FORMAT_VERSION := 1
const MAX_MONSTERS_PER_ENCOUNTER: int = MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS
const MAX_SIZE := 256
const DEFAULT_THEME := "stone_dungeon"
const DEFAULT_SECRET_DIFFICULTY := 7
# Пары слов образуют названия без грамматических несоответствий.
const NAME_PLACES := [
	"Катакомбы", "Чертоги", "Лабиринт", "Руины", "Крипта", "Склеп",
	"Пещеры", "Подземелье", "Залы", "Святилище", "Хранилище", "Шахты"
]
const NAME_SECRETS := [
	"забытого короля", "пепельной короны", "семи печатей", "лунного камня",
	"чёрного пламени", "старого смотрителя", "спящего дракона", "вечного шёпота",
	"последнего стража", "проклятого рыцаря", "потерянных имён", "каменного сердца",
	"алой луны", "железных теней", "безмолвных духов", "серебряного ключа",
	"древнего пророчества", "разбитой звезды", "погасших факелов", "тайного ордена"
]
const PORTAL_COLORS := ["blue", "cyan", "green", "orange", "pink", "purple", "red", "yellow"]
const ENTITY_TYPES := ["door", "chest", "monster", "trap", "edge_trap", "stairs_down", "portal", "portal_local", "key", "potion", "gold", "trigger", "player_spawn", "message", "merchant", SlidingPlates.TRIGGER, EnergySourceCatalog.ENTITY_TYPE]
static var CHEST_REWARDS: Array = ItemCatalog.list_ids() + ItemCatalog.LEGACY_UNLISTED_EQUIPMENT_IDS

var map_id: String = ""
var display_name: String = "Безымянное подземелье"
var width: int = 16
var height: int = 16
var terrain: Array = []  # terrain[y][x] = "floor" или "wall"
var _entities: Array = []
var _entities_by_cell: Dictionary = {}
var _entities_by_kind: Dictionary = {}
var _edge_traps: Dictionary = {}
var entities: Array:
	get:
		return _entities.duplicate()
	set(value):
		_entities = DungeonTrapOrigin.without_session(value.filter(func(entity: Dictionary) -> bool: return MonsterPopulationOrigin.of(entity) != MonsterPopulationOrigin.SESSION))
		_rebuild_entity_index()
var metadata: Dictionary = {"theme": DEFAULT_THEME}
var _monster_no_wander_cells: Dictionary = {}
var _terrain_styles: Dictionary = {"floor": {}, "wall": {}}
var _sliding_wall_sources: Dictionary = {}
var _sliding_plates_a: Dictionary = {}
var _sliding_plates_b: Dictionary = {}
var _sliding_plates_shifted: bool = false
var _terrain_revision: int = 0
var _retired_armament_previous_entities: Array = []
var _retired_armament_current_signature: String = ""
var _retired_armament_metadata_changed: bool = false


## Генератор названий для новых карт и кнопки с кубиком.
## exclude гарантирует новое название при повторном броске.
static func random_display_name(exclude: String = "") -> String:
	var count: int = NAME_PLACES.size() * NAME_SECRETS.size()
	var index: int = randi_range(0, count - 1)
	if exclude == "%s %s" % [NAME_PLACES[int(index / NAME_SECRETS.size())], NAME_SECRETS[index % NAME_SECRETS.size()]]:
		index = (index + randi_range(1, count - 1)) % count
	return "%s %s" % [NAME_PLACES[int(index / NAME_SECRETS.size())], NAME_SECRETS[index % NAME_SECRETS.size()]]


static func create_blank(w: int = 16, h: int = 16) -> DungeonMap:
	var result := DungeonMap.new()
	result.width = clampi(w, 1, MAX_SIZE)
	result.height = clampi(h, 1, MAX_SIZE)
	result.map_id = "map_%s_%05d" % [Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "_"), randi_range(0, 99999)]
	result.display_name = random_display_name()
	for y in range(result.height):
		var row: Array = []
		for x in range(result.width):
			row.append("wall" if result.width > 2 and result.height > 2 and (x == 0 or y == 0 or x == result.width - 1 or y == result.height - 1) else "floor")
		result.terrain.append(row)
	return result


func random_population_configuration() -> DungeonPopulationConfiguration:
	return DungeonPopulationConfiguration.from_metadata(metadata)


func set_random_population_configuration(enabled: bool, parameters: DungeonPopulationParameters) -> bool:
	var value := DungeonPopulationConfiguration.encode(enabled, parameters)
	if value.is_empty() or metadata.get(DungeonPopulationConfiguration.METADATA_KEY) == value:
		return false
	metadata[DungeonPopulationConfiguration.METADATA_KEY] = value
	return true


func random_treasure_configuration() -> DungeonTreasureConfiguration:
	return DungeonTreasureConfiguration.from_metadata(metadata)


func set_random_treasure_configuration(enabled: bool, parameters: DungeonTreasureParameters, distribution_id: String = "progressive", source_ids: Array[String] = []) -> bool:
	var value := DungeonTreasureConfiguration.encode(enabled, parameters, distribution_id, source_ids)
	if value.is_empty() or metadata.get(DungeonTreasureConfiguration.METADATA_KEY) == value:
		return false
	metadata[DungeonTreasureConfiguration.METADATA_KEY] = value
	return true


func random_trap_configuration() -> DungeonTrapConfiguration:
	return DungeonTrapConfiguration.from_metadata(metadata)


func set_random_trap_configuration(enabled: bool, parameters: DungeonTrapParameters) -> bool:
	var value := DungeonTrapConfiguration.encode(enabled, parameters, true)
	if value.is_empty() or metadata.get(DungeonTrapConfiguration.METADATA_KEY) == value:
		return false
	metadata[DungeonTrapConfiguration.METADATA_KEY] = value
	return true


func contains(x: int, y: int) -> bool:
	return x >= 0 and x < width and y >= 0 and y < height


func is_monster_wander_forbidden(cell: Vector2i) -> bool:
	return _monster_no_wander_cells.has(cell)


func set_monster_wander_forbidden(cell: Vector2i, forbidden: bool) -> bool:
	if not contains(cell.x, cell.y) or is_monster_wander_forbidden(cell) == forbidden:
		return false
	if forbidden:
		_monster_no_wander_cells[cell] = true
	else:
		_monster_no_wander_cells.erase(cell)
	return true


func monster_no_wander_cells() -> Array:
	var cells: Array = _monster_no_wander_cells.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var serialized: Array = []
	for cell: Vector2i in cells:
		serialized.append({"x": cell.x, "y": cell.y})
	return serialized


func restore_monster_no_wander_cells(value: Variant) -> bool:
	if not value is Array:
		return false
	var cells: Dictionary = {}
	for entry in value:
		if not entry is Dictionary or not entry.has("x") or not entry.has("y"):
			return false
		var x: Variant = entry["x"]
		var y: Variant = entry["y"]
		if typeof(x) not in [TYPE_INT, TYPE_FLOAT] or typeof(y) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		if not is_finite(float(x)) or not is_finite(float(y)) or floorf(float(x)) != float(x) or floorf(float(y)) != float(y):
			return false
		if x < 0 or x >= width or y < 0 or y >= height:
			return false
		cells[Vector2i(int(x), int(y))] = true
	_monster_no_wander_cells = cells
	return true


func get_terrain(x: int, y: int) -> String:
	if not contains(x, y):
		return "wall"
	var configuration: Dictionary = _sliding_plates_b if _sliding_plates_shifted else _sliding_plates_a
	return str(configuration.get(Vector2i(x, y), terrain[y][x]))


func narrow_passage_axis(cell: Vector2i) -> Vector2i:
	if not contains(cell.x, cell.y) or get_terrain(cell.x, cell.y) != "floor":
		return Vector2i.ZERO
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var neighbor: Vector2i = cell + direction
		if not contains(neighbor.x, neighbor.y):
			return Vector2i.ZERO
	var horizontal: bool = get_terrain(cell.x - 1, cell.y) == "floor" and get_terrain(cell.x + 1, cell.y) == "floor"
	var vertical: bool = get_terrain(cell.x, cell.y - 1) == "floor" and get_terrain(cell.x, cell.y + 1) == "floor"
	if horizontal and get_terrain(cell.x, cell.y - 1) == "wall" and get_terrain(cell.x, cell.y + 1) == "wall":
		return Vector2i.RIGHT
	if vertical and get_terrain(cell.x - 1, cell.y) == "wall" and get_terrain(cell.x + 1, cell.y) == "wall":
		return Vector2i.DOWN
	return Vector2i.ZERO


func trap_placement_error(definition: TrapDefinition, cell: Vector2i) -> String:
	if not definition.accepts_position(self, cell, cell):
		return "Неподходящее место для ловушки"
	if definition.placement_constraint == "narrow_passage" and narrow_passage_axis(cell) == Vector2i.ZERO:
		return "Установите ловушку в узком проходе"
	return ""


static func edge_key(a: Vector2i, b: Vector2i) -> Vector3i:
	if absi(a.x - b.x) + absi(a.y - b.y) != 1:
		return Vector3i(-1, -1, -1)
	return Vector3i(mini(a.x, b.x), mini(a.y, b.y), 0 if a.y == b.y else 1)


static func edge_axis(key: Vector3i) -> String:
	return "x" if key.z == 0 else "y"


static func edge_direction(axis: String) -> Vector2i:
	return Vector2i.RIGHT if axis == "x" else (Vector2i.DOWN if axis == "y" else Vector2i.ZERO)


static func edge_other(entity: Dictionary) -> Vector2i:
	return Vector2i(entity.x, entity.y) + edge_direction(str(entity.get("properties", {}).get("edge_axis", "")))


func edge_traps() -> Array:
	return _entities_by_kind.get("edge_trap", []).duplicate()


func edge_trap_between(a: Vector2i, b: Vector2i) -> Dictionary:
	return _edge_traps.get(edge_key(a, b), {})


func edge_trap_error(a: Vector2i, b: Vector2i, existing_id: String = "") -> String:
	if edge_key(a, b).z < 0 or not contains(a.x, a.y) or not contains(b.x, b.y) or get_terrain(a.x, a.y) != "floor" or get_terrain(b.x, b.y) != "floor":
		return "Выберите границу двух проходимых клеток"
	for cell in [a, b]:
		if trap_reserves_cell(cell) or entities_at(cell.x, cell.y).any(func(entity: Dictionary) -> bool: return entity.type == "door"):
			return "Граница занята дверью или механизмом"
	var existing := edge_trap_between(a, b)
	if not existing.is_empty() and existing.id != existing_id:
		return "На границе уже установлена ловушка"
	return ""


func place_edge_trap(trap_id: String, a: Vector2i, b: Vector2i, options: Dictionary = {}, entity_id: String = "", origin: String = DungeonTrapOrigin.AUTHOR) -> bool:
	var definition := TrapCatalog.definition(trap_id)
	if definition == null or not definition.can_attach_to("edge") or not edge_trap_error(a, b).is_empty() or not definition.accepts_position(self, Vector2i(mini(a.x,b.x),mini(a.y,b.y)), Vector2i(maxi(a.x,b.x),maxi(a.y,b.y))) or (not entity_id.is_empty() and has_entity_id(entity_id)):
		return false
	var key := edge_key(a, b)
	var properties := DungeonTrapOrigin.properties_for(trap_id, origin)
	properties["edge_axis"] = edge_axis(key)
	properties.merge(TrapCatalog.settings_overrides(definition, options), true)
	_append_entity({"id": _allocate_entity_id() if entity_id.is_empty() else entity_id, "type": "edge_trap", "x": key.x, "y": key.y, "properties": properties})
	return true


func erase_edge_trap(a: Vector2i, b: Vector2i) -> bool:
	var entity := edge_trap_between(a, b)
	if entity.is_empty():
		return false
	_remove_entity(entity)
	return true


func _has_edge_trap_at(cell: Vector2i) -> bool:
	for direction in DungeonReachability.DIRECTIONS:
		if not edge_trap_between(cell, cell + direction).is_empty():
			return true
	return false


func terrain_style_at(kind: String, cell: Vector2i, original: bool = false) -> String:
	if not _terrain_styles.has(kind):
		return ""
	if kind == "wall" and _sliding_plates_shifted and not original:
		cell = _sliding_wall_sources.get(cell, cell)
	return _terrain_styles[kind].get(cell, TerrainStyleCatalog.default_id(kind))


func terrain_styles() -> Array:
	var result: Array = []
	for kind in ["floor", "wall"]:
		var cells: Array = _terrain_styles[kind].keys()
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		for cell: Vector2i in cells:
			result.append({"x": cell.x, "y": cell.y, "kind": kind, "style": _terrain_styles[kind][cell]})
	return result


func restore_terrain_styles(value: Variant, preserve_style_ids: bool = false) -> bool:
	if not value is Array:
		return false
	var styles: Dictionary = {"floor": {}, "wall": {}}
	var seen: Dictionary = {"floor": {}, "wall": {}}
	var resolved_ids: Dictionary = {"floor": {}, "wall": {}}
	for entry in value:
		if not entry is Dictionary or not entry.get("kind") is String or not entry.get("style") is String:
			return false
		var kind: String = entry["kind"]
		var style_id: String = entry["style"]
		if not styles.has(kind) or not ResourceCatalog.is_valid_id(style_id):
			return false
		for axis in ["x", "y"]:
			var coordinate: Variant = entry.get(axis)
			if not (coordinate is int or coordinate is float) or not is_finite(float(coordinate)) or float(coordinate) != floorf(float(coordinate)) or coordinate < 0 or coordinate >= MAX_SIZE:
				return false
		var cell := Vector2i(int(entry["x"]), int(entry["y"]))
		if not contains(cell.x, cell.y) or seen[kind].has(cell) or (kind == "wall" and terrain[cell.y][cell.x] != "wall"):
			return false
		seen[kind][cell] = true
		if not resolved_ids[kind].has(style_id):
			resolved_ids[kind][style_id] = style_id if preserve_style_ids else TerrainStyleCatalog.resolve_id(kind, style_id)
		var resolved: String = resolved_ids[kind][style_id]
		if resolved != TerrainStyleCatalog.default_id(kind):
			styles[kind][cell] = resolved
	_terrain_styles = styles
	return true


func _set_terrain_style(kind: String, cell: Vector2i, style_id: String) -> bool:
	if terrain_style_at(kind, cell, true) == style_id:
		return false
	if style_id == TerrainStyleCatalog.default_id(kind):
		_terrain_styles[kind].erase(cell)
	else:
		_terrain_styles[kind][cell] = style_id
	return true


func set_terrain(x: int, y: int, kind: String, style_id: String = "") -> bool:
	if not contains(x, y) or kind not in ["floor", "wall"]:
		return false
	var cell := Vector2i(x, y)
	if trap_reserves_cell(cell):
		return false
	if not style_id.is_empty() and TerrainStyleCatalog.resolve_id(kind, style_id) != style_id:
		return false
	var style_changed := false
	if not style_id.is_empty():
		style_changed = _set_terrain_style(kind, cell, style_id)
	if get_terrain(x, y) == kind:
		return style_changed
	terrain[y][x] = kind
	_terrain_revision += 1
	if kind == "floor":
		_terrain_styles["wall"].erase(cell)
	if kind == "wall":
		for direction in DungeonReachability.DIRECTIONS:
			erase_edge_trap(cell, cell + direction)
		for entity in entities_at(x, y):
			var trap: TrapDefinition = TrapCatalog.from_entity(entity)
			if trap != null and trap.placement_constraint == "narrow_passage":
				continue
			_remove_entity(entity)
	return true


static func other_floor_has_sliding_plates(current_id: String, maps_by_id: Dictionary, related_ids: Array[String]) -> bool:
	for map_id in related_ids:
		if map_id == current_id:
			continue
		var candidate: DungeonMap = maps_by_id.get(map_id) as DungeonMap
		if candidate != null and candidate.has_sliding_plates_trigger():
			return true
	return false


func has_sliding_plates_trigger() -> bool:
	return not _entities_by_kind.get(SlidingPlates.TRIGGER, []).is_empty()


func _sliding_plates_trigger() -> Dictionary:
	var triggers: Array = _entities_by_kind.get(SlidingPlates.TRIGGER, [])
	return {} if triggers.is_empty() else triggers[0]


func sliding_plates_marks() -> Array:
	var trigger: Dictionary = _sliding_plates_trigger()
	return trigger.get("properties", {}).get("walls", []).duplicate(true)


func terrain_revision() -> int:
	return _terrain_revision


func trap_reserved_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for definition in TrapCatalog.reserving_definitions():
		cells.append_array(definition.reserved_cells(self))
	return cells


func trap_reserves_cell(cell: Vector2i) -> bool:
	for definition in TrapCatalog.reserving_definitions():
		if definition.reserves_cell(self, cell):
			return true
	return false


func sliding_plates_reserves(cell: Vector2i) -> bool:
	var trigger: Dictionary = _sliding_plates_trigger()
	for mark in trigger.get("properties", {}).get("walls", []):
		if SlidingPlates.reserved_cells(mark).has(cell):
			return true
	return false


func sliding_plates_configuration(marks: Variant) -> Dictionary:
	if not marks is Array:
		return {"error": SlidingPlates.MARK_CELL_ERROR}
	var changes: Dictionary = {}
	var sources: Dictionary = {}
	for raw in marks:
		if not raw is Dictionary:
			return {"error": SlidingPlates.MARK_CELL_ERROR}
		for axis in ["x", "y"]:
			var coordinate: Variant = raw.get(axis)
			if not (coordinate is int or coordinate is float) or not is_finite(float(coordinate)) or float(coordinate) != floor(float(coordinate)) or float(coordinate) < 0 or float(coordinate) >= MAX_SIZE:
				return {"error": SlidingPlates.MARK_CELL_ERROR}
		var cell: Vector2i = SlidingPlates.mark_cell(raw)
		if not contains(cell.x, cell.y) or not entities_at(cell.x, cell.y).is_empty() or _has_edge_trap_at(cell):
			return {"error": SlidingPlates.MARK_CELL_ERROR}
		if sources.has(cell):
			return {"error": SlidingPlates.MARK_CONFLICT_ERROR}
		var operation: Variant = raw.get("operation")
		if not operation is String or operation not in SlidingPlates.MARK_CYCLE:
			return {"error": SlidingPlates.MARK_CELL_ERROR}
		sources[cell] = operation
	for cell: Vector2i in sources:
		var operation: String = sources[cell]
		var original: String = get_terrain(cell.x, cell.y)
		if operation == SlidingPlates.TOGGLE:
			changes[cell] = "wall" if original == "floor" else "floor"
			continue
		if original != "wall":
			return {"error": SlidingPlates.MARK_CELL_ERROR}
		var direction: Vector2i = SlidingPlates.DIRECTIONS[operation]
		var target: Vector2i = cell + direction
		if not contains(target.x, target.y) or get_terrain(target.x, target.y) != "floor" or not entities_at(target.x, target.y).is_empty() or _has_edge_trap_at(target):
			return {"error": SlidingPlates.MARK_TARGET_ERROR}
		if sources.has(target) or changes.has(target):
			return {"error": SlidingPlates.MARK_CONFLICT_ERROR}
		changes[cell] = "floor"
		changes[target] = "wall"
	return {"error": "", "changes": changes}


func copy_without_editor_population() -> DungeonMap:
	return copy_for_population(true)


func copy_for_population(replace_editor: bool = false) -> DungeonMap:
	var copy := DungeonMap.new()
	copy.map_id = map_id
	copy.display_name = display_name
	copy.width = width
	copy.height = height
	copy.terrain = terrain.duplicate(true)
	var retained := _entities.filter(func(entity: Dictionary) -> bool: return not MonsterPopulationOrigin.is_replaceable(entity)) if replace_editor else _entities
	copy.entities = retained.duplicate(true)
	copy.metadata = metadata.duplicate(true)
	copy._monster_no_wander_cells = _monster_no_wander_cells.duplicate()
	copy._terrain_styles = _terrain_styles.duplicate(true)
	copy._sliding_wall_sources = _sliding_wall_sources.duplicate()
	copy._sliding_plates_a = _sliding_plates_a.duplicate()
	copy._sliding_plates_b = _sliding_plates_b.duplicate()
	copy._sliding_plates_shifted = _sliding_plates_shifted
	return copy


func copy_for_play() -> DungeonMap:
	if not has_sliding_plates_trigger():
		return self
	var copy := DungeonMap.new()
	copy.map_id = map_id
	copy.display_name = display_name
	copy.width = width
	copy.height = height
	copy.terrain = terrain.duplicate(true)
	copy.entities = entities.duplicate(true)
	copy.metadata = metadata.duplicate(true)
	copy._monster_no_wander_cells = _monster_no_wander_cells.duplicate()
	copy._terrain_styles = _terrain_styles.duplicate(true)
	copy._sliding_wall_sources = _sliding_wall_sources.duplicate()
	var configuration: Dictionary = copy.sliding_plates_configuration(copy.sliding_plates_marks())
	if not str(configuration["error"]).is_empty():
		return null
	copy._sliding_plates_b = configuration["changes"]
	for mark in copy.sliding_plates_marks():
		var origin := SlidingPlates.mark_cell(mark)
		var direction: Vector2i = SlidingPlates.DIRECTIONS.get(mark["operation"], Vector2i.ZERO)
		if direction != Vector2i.ZERO:
			copy._sliding_wall_sources[origin + direction] = origin
	for cell: Vector2i in copy._sliding_plates_b:
		copy._sliding_plates_a[cell] = copy.get_terrain(cell.x, cell.y)
	return copy


func sliding_plates_is_shifted() -> bool:
	return _sliding_plates_shifted


func was_possible_floor(cell: Vector2i) -> bool:
	return contains(cell.x, cell.y) and (terrain[cell.y][cell.x] == "floor" or _sliding_plates_b.get(cell) == "floor")


func sliding_plates_trigger_id() -> String:
	return str(_sliding_plates_trigger().get("id", ""))


func switch_sliding_plates(occupied: Dictionary) -> Dictionary:
	if _sliding_plates_b.is_empty():
		return {}
	var current: Dictionary = _sliding_plates_b if _sliding_plates_shifted else _sliding_plates_a
	var target: Dictionary = _sliding_plates_a if _sliding_plates_shifted else _sliding_plates_b
	for cell: Vector2i in target:
		if get_terrain(cell.x, cell.y) != current[cell]:
			return {}
		if target[cell] == "wall" and occupied.has(cell):
			return {}
	_sliding_plates_shifted = not _sliding_plates_shifted
	_terrain_revision += 1
	return target.duplicate()


func cycle_sliding_plates_mark(cell: Vector2i) -> String:
	var trigger: Dictionary = _sliding_plates_trigger()
	if trigger.is_empty():
		return SlidingPlates.MARK_TRIGGER_ERROR
	if not contains(cell.x, cell.y) or not entities_at(cell.x, cell.y).is_empty():
		return SlidingPlates.MARK_CELL_ERROR
	var marks: Array = sliding_plates_marks()
	var previous: String = ""
	for index in range(marks.size()):
		if SlidingPlates.mark_cell(marks[index]) == cell:
			previous = marks[index]["operation"]
			marks.remove_at(index)
			break
	if get_terrain(cell.x, cell.y) == "floor" and not previous.is_empty():
		trigger["properties"]["walls"] = marks
		return ""
	var candidates: Array = [SlidingPlates.TOGGLE]
	if get_terrain(cell.x, cell.y) == "wall":
		candidates = SlidingPlates.MARK_CYCLE
	var error: String = SlidingPlates.MARK_TARGET_ERROR
	var start: int = candidates.find(previous) + 1
	for offset in range(candidates.size()):
		var operation: String = candidates[(start + offset) % candidates.size()]
		if operation == previous:
			break
		var proposed: Array = marks.duplicate(true)
		proposed.append({"x": cell.x, "y": cell.y, "operation": operation})
		var configuration: Dictionary = sliding_plates_configuration(proposed)
		error = configuration["error"]
		if error.is_empty():
			trigger["properties"]["walls"] = proposed
			return ""
	return error


func erase_sliding_plates_mark(cell: Vector2i) -> bool:
	var trigger: Dictionary = _sliding_plates_trigger()
	if trigger.is_empty():
		return false
	var marks: Array = sliding_plates_marks()
	for index in range(marks.size()):
		if SlidingPlates.mark_cell(marks[index]) == cell:
			marks.remove_at(index)
			trigger["properties"]["walls"] = marks
			return true
	return false


func sliding_plates_trigger_error(cell: Vector2i) -> String:
	if not contains(cell.x, cell.y) or get_terrain(cell.x, cell.y) != "floor" or not entities_at(cell.x, cell.y).is_empty() or trap_reserves_cell(cell):
		return SlidingPlates.CELL_ERROR
	if has_sliding_plates_trigger():
		return SlidingPlates.DUPLICATE_ERROR
	return ""


func _has_sliding_plates_trigger_at(cell: Vector2i) -> bool:
	for entity in entities_at(cell.x, cell.y):
		if str(entity.get("type", "")) == SlidingPlates.TRIGGER:
			return true
	return false


static func _exclusive_object_conflict(kind: String, other: String) -> bool:
	return (kind in [EnergySourceCatalog.ENTITY_TYPE, "merchant"] or other in [EnergySourceCatalog.ENTITY_TYPE, "merchant"]) and kind != "message" and other != "message"


func place_entity(kind: String, x: int, y: int, options: Dictionary = {}, entity_id: String = "") -> bool:
	if not contains(x, y) or kind not in ENTITY_TYPES:
		return false
	if kind == "edge_trap":
		return place_edge_trap(str(options.get("trap_id", "")), Vector2i(x, y), Vector2i(x, y) + edge_direction(str(options.get("edge_axis", ""))), options, entity_id)
	if kind == "door" and _has_edge_trap_at(Vector2i(x, y)):
		return false
	# Не ставим монстра или сундук внутрь стены.
	if get_terrain(x, y) == "wall" or trap_reserves_cell(Vector2i(x, y)):
		return false
	if kind == SlidingPlates.TRIGGER:
		if not sliding_plates_trigger_error(Vector2i(x, y)).is_empty():
			return false
	elif _has_sliding_plates_trigger_at(Vector2i(x, y)):
		return false
	if kind == "merchant" and not _entities_by_kind.get("merchant", []).is_empty():
		return false
	if kind == "portal_local":
		var color: String = str(options.get("color", ""))
		if color not in PORTAL_COLORS:
			return false
		var same_color_count: int = 0
		for entity in _entities_by_kind.get("portal_local", []):
			if str(entity.get("properties", {}).get("color", "")) == color:
				same_color_count += 1
		if same_color_count >= 2:
			return false
	for entity in _entities_by_cell.get(Vector2i(x, y), []):
		if is_secret_door(entity) and kind != "message":
			return false
		if _exclusive_object_conflict(kind, str(entity["type"])) or entity["type"] == kind or (kind in ["portal", "portal_local", "stairs_down"] and entity["type"] in ["portal", "portal_local", "stairs_down"]):
			return false
	if not entity_id.is_empty() and has_entity_id(entity_id):
		return false
	# На всей карте допускается единственная стартовая позиция героя.
	if kind == "player_spawn":
		var spawns: Array = _entities_by_kind.get("player_spawn", [])
		for entity in spawns.duplicate():
			_remove_entity(entity)
	var properties: Dictionary = {}
	if kind == "door":
		properties = {"lock_id": LockCatalog.normalize(str(options.get("lock_id", "key")))}
		if bool(options.get("secret", false)):
			if not can_place_secret_door(Vector2i(x, y)):
				return false
			properties["secret"] = true
			properties["secret_difficulty"] = maxi(0, int(options.get("secret_difficulty", DEFAULT_SECRET_DIFFICULTY)))
			properties["lock_id"] = LockCatalog.UNLOCKED
	elif kind == "chest":
		# Обычные сундуки и стилизованные контейнеры используют общую механику добычи.
		var variant: String = chest_variant({"type": "chest", "properties": {"variant": str(options.get("variant", "chest"))}})
		properties = {"contents": [], "loot_mode": "random"}
		if variant != "chest":
			properties["variant"] = variant
	elif kind == EnergySourceCatalog.ENTITY_TYPE:
		properties = EnergySourceCatalog.overrides(options)
		if properties.is_empty():
			return false
	elif kind in ["stairs_down", "portal"]:
		properties = {"target_map_id": ""}
	elif kind == "portal_local":
		properties = {"color": str(options["color"])}
	elif kind == "monster":
		var monster_id: String = str(options.get("monster_id", MonsterCatalog.DEFAULT_MONSTER_ID))
		if not MonsterCatalog.has(monster_id):
			monster_id = MonsterCatalog.DEFAULT_MONSTER_ID
		if MonsterCatalog.is_bond_companion(monster_id):
			return false
		properties = monster_spawn_properties([monster_id])
	elif kind == "trap":
		var trap_id: String = str(options.get("trap_id", TrapCatalog.DEFAULT_TRAP_ID))
		if not TrapCatalog.has(trap_id):
			return false
		var trap_definition: TrapDefinition = TrapCatalog.get_trap(trap_id)
		if trap_definition.dedicated_tool or not trap_definition.can_attach_to("floor") or not trap_placement_error(trap_definition, Vector2i(x, y)).is_empty():
			return false
		properties = {"trap_id": trap_id}
		properties.merge(TrapCatalog.settings_overrides(trap_definition, options), true)
	elif kind == SlidingPlates.TRIGGER:
		properties = {"walls": []}
	elif kind == "trigger":
		properties = {"event_id": ""}
	elif kind == "message":
		properties = {"text": "", "activation": "enter", "target_entity_id": ""}
	_append_entity({
		"id": _allocate_entity_id() if entity_id.is_empty() else entity_id,
		"type": kind,
		"x": x,
		"y": y,
		"properties": properties
	})
	return true


func has_entity_id(entity_id: String) -> bool:
	for entity in _entities:
		if str(entity["id"]) == entity_id:
			return true
	return false


func _allocate_entity_id() -> String:
	var serial := randi()
	var entity_id := "ent_%08x" % serial
	while has_entity_id(entity_id):
		serial = (serial + 1) & 0xffffffff
		entity_id = "ent_%08x" % serial
	return entity_id


static func monster_spawn_properties(party: Array[String], origin: String = MonsterPopulationOrigin.AUTHOR) -> Dictionary:
	if party.is_empty():
		return {}
	var properties := {"monster_id": party[0], "loot_contents": [], "loot_mode": "random"}
	if party.size() > 1:
		properties["monster_ids"] = party.slice(1)
	if origin in [MonsterPopulationOrigin.EDITOR, MonsterPopulationOrigin.SESSION]:
		properties[MonsterPopulationOrigin.KEY] = origin
	return properties


func can_place_population_monster_at(cell: Vector2i) -> bool:
	if get_terrain(cell.x, cell.y) != "floor" or trap_reserves_cell(cell):
		return false
	for entity in entities_at(cell.x, cell.y):
		if not DungeonRewardSourceCatalog.can_share_with_monster(entity):
			return false
	return true


func place_population_monster(party: Array[String], cell: Vector2i, entity_id: String = "") -> bool:
	if not can_place_population_monster_at(cell) or not valid_monster_party(party):
		return false
	if not place_entity("monster", cell.x, cell.y, {"monster_id": party[0]}, entity_id):
		return false
	_entities.back()["properties"] = monster_spawn_properties(party, MonsterPopulationOrigin.EDITOR)
	return true


static func is_entity_hidden(entity: Dictionary) -> bool:
	var kind := str(entity.get("type", ""))
	if kind == "door":
		return is_secret_door(entity)
	if kind not in ["monster", "chest"] and not TrapCatalog.is_standalone_entity(entity):
		return false
	if TrapCatalog.is_standalone_entity(entity):
		return bool(TrapCatalog.settings(entity).get("hidden", true))
	return bool(entity.get("properties", {}).get("hidden", false))


func can_place_secret_door(cell: Vector2i, existing_id: String = "") -> bool:
	if narrow_passage_axis(cell) == Vector2i.ZERO:
		return false
	for entity in entities_at(cell.x, cell.y):
		if entity["id"] != existing_id and entity["type"] != "message":
			return false
	return true


func secret_doors() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entity in _entities_by_kind.get("door", []):
		if is_secret_door(entity):
			result.append(entity)
	return result


static func is_secret_door(entity: Dictionary) -> bool:
	return entity.get("type") == "door" and bool(entity.get("properties", {}).get("secret", false))


static func secret_difficulty(entity: Dictionary) -> int:
	return maxi(0, int(entity.get("properties", {}).get("secret_difficulty", DEFAULT_SECRET_DIFFICULTY)))


func set_door_secret(door_id: String, enabled: bool, difficulty: int = DEFAULT_SECRET_DIFFICULTY) -> bool:
	for entity in _entities_by_kind.get("door", []):
		if entity["id"] != door_id:
			continue
		if enabled and not can_place_secret_door(Vector2i(entity["x"], entity["y"]), door_id):
			return false
		var properties: Dictionary = entity["properties"].duplicate(true)
		if enabled:
			properties["secret"] = true
			properties["secret_difficulty"] = maxi(0, difficulty)
			properties["lock_id"] = LockCatalog.UNLOCKED
		else:
			properties.erase("secret")
			properties.erase("secret_difficulty")
		if properties == entity["properties"]:
			return false
		entity["properties"] = properties
		return true
	return false


static func trap_id(entity: Dictionary) -> String:
	if entity.get("type") == SlidingPlates.TRIGGER:
		return SlidingPlates.TRIGGER
	var properties: Dictionary = entity.get("properties", {})
	return str(properties.get("trap_id", TrapCatalog.DEFAULT_TRAP_ID))


static func door_trap_id(door: Dictionary) -> String:
	if str(door.get("type", "")) != "door":
		return ""
	var attachment: Variant = door.get("properties", {}).get("trap", {})
	if typeof(attachment) != TYPE_DICTIONARY:
		return ""
	var trap_id: String = str(attachment.get("trap_id", ""))
	if not TrapCatalog.has(trap_id):
		return ""
	return trap_id if TrapCatalog.get_trap(trap_id).can_attach_to("door") else ""


static func door_trap_message(door: Dictionary) -> String:
	var trap_id: String = door_trap_id(door)
	if trap_id.is_empty():
		return ""
	var attachment: Dictionary = door.get("properties", {}).get("trap", {})
	return str(attachment.get("message", TrapCatalog.get_trap(trap_id).trigger_message))


func place_generated_floor_trap(trap_id: String, cell: Vector2i, entity_id: String, axis: String = "") -> bool:
	var definition := TrapCatalog.definition(trap_id)
	if DungeonTrapCatalog.supports_definition(definition) and definition.placement == "edge":
		return not entity_id.is_empty() and place_edge_trap(trap_id, cell, cell + edge_direction(axis), {}, entity_id, DungeonTrapOrigin.EDITOR)
	if not DungeonTrapCatalog.supports_definition(definition) or not definition.can_attach_to("floor") or entity_id.is_empty() or not entities_at(cell.x, cell.y).is_empty():
		return false
	if not place_entity("trap", cell.x, cell.y, {"trap_id": trap_id}, entity_id):
		return false
	_entities.back()["properties"] = DungeonTrapOrigin.properties_for(trap_id, DungeonTrapOrigin.EDITOR)
	return true


func attach_door_trap(door_id: String, trap_id: String, origin: String = DungeonTrapOrigin.AUTHOR) -> bool:
	if origin not in [DungeonTrapOrigin.AUTHOR, DungeonTrapOrigin.EDITOR]:
		return false
	if origin == DungeonTrapOrigin.EDITOR and not DungeonTrapCatalog.is_eligible(trap_id):
		return false
	if not TrapCatalog.has(trap_id) or not TrapCatalog.get_trap(trap_id).can_attach_to("door"):
		return false
	for entity in _entities:
		if str(entity.get("id", "")) != door_id or str(entity.get("type", "")) != "door":
			continue
		var properties: Dictionary = entity.get("properties", {})
		if properties.has("trap") or (origin == DungeonTrapOrigin.EDITOR and is_secret_door(entity)) or not trap_placement_error(TrapCatalog.definition(trap_id), Vector2i(entity.x, entity.y)).is_empty():
			return false
		var updated: Dictionary = properties.duplicate(true)
		updated["trap"] = DungeonTrapOrigin.properties_for(trap_id, origin)
		entity["properties"] = updated
		return true
	return false


func set_trap_configuration(entity_id: String, settings: Dictionary) -> bool:
	for entity in _entities:
		if str(entity.get("id", "")) != entity_id:
			continue
		var kind: String = str(entity.get("type", ""))
		if kind not in ["door", "trap", "edge_trap"]:
			return false
		var door: bool = kind == "door"
		var properties: Dictionary = entity.get("properties", {}).duplicate(true)
		var definition: TrapDefinition = TrapCatalog.from_door(entity) if door else TrapCatalog.from_entity(entity)
		if definition == null:
			return false
		var target: Dictionary = properties["trap"] if door else properties
		var values: Dictionary = TrapCatalog.settings(entity)
		values.merge(settings, true)
		TrapCatalog.remove_legacy_overrides(target)
		target.erase("hidden")
		target.merge(TrapCatalog.settings_overrides(definition, values), true)
		if properties == entity.get("properties", {}):
			return false
		if door:
			properties["trap"] = target
		entity["properties"] = properties
		DungeonTrapOrigin.protect(entity)
		return true
	return false


func set_door_trap_message(door_id: String, message: String) -> bool:
	for entity in _entities:
		if str(entity.get("id", "")) != door_id or str(entity.get("type", "")) != "door":
			continue
		if door_trap_id(entity).is_empty():
			return false
		var properties: Dictionary = entity.get("properties", {}).duplicate(true)
		var attachment: Dictionary = properties["trap"].duplicate(true)
		var clean_message: String = message.strip_edges()
		if clean_message.is_empty():
			if not attachment.has("message"):
				return false
			attachment.erase("message")
		elif str(attachment.get("message", "")) == clean_message:
			return false
		else:
			attachment["message"] = clean_message
		properties["trap"] = attachment
		entity["properties"] = properties
		DungeonTrapOrigin.protect(entity)
		return true
	return false


func remove_door_trap(door_id: String) -> bool:
	for entity in _entities:
		if str(entity.get("id", "")) != door_id or str(entity.get("type", "")) != "door":
			continue
		var properties: Dictionary = entity.get("properties", {})
		if not properties.has("trap"):
			return false
		var updated: Dictionary = properties.duplicate(true)
		updated.erase("trap")
		entity["properties"] = updated
		return true
	return false


func remove_editor_traps() -> Dictionary:
	var floor_ids: Array[String] = []
	var door_ids: Array[String] = []
	var retained: Array = []
	for entity: Dictionary in _entities:
		if DungeonTrapOrigin.is_replaceable(entity):
			if entity.get("type") in ["trap", "edge_trap"]:
				floor_ids.append(entity.id)
				continue
			if entity.get("type") == "door":
				door_ids.append(entity.id)
				var properties: Dictionary = entity.properties.duplicate(true)
				properties.erase("trap")
				entity["properties"] = properties
		retained.append(entity)
	if not floor_ids.is_empty():
		_entities = retained
		_rebuild_entity_index()
	floor_ids.sort()
	door_ids.sort()
	return {"floor_ids": floor_ids, "door_ids": door_ids}


## Описание добычи принадлежит карте; старая форма reward продолжает читаться.
static func chest_contents(chest: Dictionary) -> Array[String]:
	var properties: Dictionary = chest.get("properties", {})
	var contents: Array[String] = []
	if str(properties.get("loot_mode", "")) == "random":
		return contents
	if properties.has("contents"):
		var raw: Variant = properties["contents"]
		if raw is Array:
			for item in raw:
				var kind: String = "key" if str(item) == "key_yellow" else str(item)
				if kind in CHEST_REWARDS and kind not in contents:
					contents.append(kind)
	elif properties.has("reward"):
		var legacy: String = "key" if str(properties["reward"]) == "key_yellow" else str(properties["reward"])
		if legacy in CHEST_REWARDS:
			contents.append(legacy)
	return contents


## Сумма золота задаётся для каждого сундука. Карты старого формата получают 5 монет.
static func chest_gold_amount(chest: Dictionary) -> int:
	var properties: Dictionary = chest.get("properties", {})
	return clampi(int(properties.get("gold_amount", 5)), 1, 999999)


## Набор количеств конкретных предметов. Карты до таблицы количеств
## получают штатное число единиц, а золото — legacy gold_amount.
static func chest_item_quantities(chest: Dictionary) -> Dictionary:
	return _reward_quantities(chest_contents(chest), chest.get("properties", {}), "item_quantities", "gold_amount")


static func monster_item_quantities(monster: Dictionary) -> Dictionary:
	return _reward_quantities(monster_loot_contents(monster), monster.get("properties", {}), "loot_item_quantities", "loot_gold_amount")


static func _reward_quantities(contents: Array[String], properties: Dictionary, field: String, legacy_gold_field: String) -> Dictionary:
	var raw: Variant = properties.get(field, {})
	var stored: Dictionary = raw if raw is Dictionary else {}
	var result: Dictionary = {}
	for item_id in contents:
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		if definition == null:
			continue
		var fallback: int = clampi(int(properties.get(legacy_gold_field, 5)), 1, 999999) if item_id == "gold" else definition.default_quantity
		# Старое имя жёлтого ключа всё ещё может встретиться в данных карты.
		var raw_value: Variant = stored.get(item_id, stored.get("key_yellow", fallback) if item_id == "key" else fallback)
		result[item_id] = clampi(int(raw_value), 1, 999999 if item_id == "gold" else 9999)
	return result


static func _normalize_reward_quantities(contents: Array[String], supplied: Dictionary, properties: Dictionary, field: String, gold_field: String, fallback_gold: int) -> Dictionary:
	var existing: Dictionary = _reward_quantities(contents, properties, field, gold_field)
	var normalized: Dictionary = {}
	for item_id in contents:
		var item: ItemDefinition = ItemCatalog.get_item(item_id)
		if item == null:
			continue
		var fallback: int = fallback_gold if item_id == "gold" else int(existing.get(item_id, item.default_quantity))
		var count: int = int(supplied.get(item_id, supplied.get("key_yellow", fallback) if item_id == "key" else fallback))
		normalized[item_id] = clampi(count, 1, 999999 if item_id == "gold" else 9999)
	return normalized


static func _reward_mode(random_mode: bool, contents: Array[String]) -> String:
	if not random_mode:
		return "fixed"
	return "random" if contents.is_empty() else "mixed"


static func chest_is_random(chest: Dictionary) -> bool:
	var properties: Dictionary = chest.get("properties", {})
	if properties.has("loot_mode"):
		return str(properties["loot_mode"]) in ["random", "mixed"]
	if str(chest.get("type", "")) == "stairs_down":
		return false
	var raw: Variant = properties.get("contents", [])
	if raw is Array and not raw.is_empty():
		return false
	return str(properties.get("reward", "")).is_empty()


static func chest_variant(entity: Dictionary) -> String:
	var source := DungeonRewardSourceCatalog.for_entity(entity)
	return source.source_id if source != null and source.entity_type == "chest" else DungeonRewardSourceCatalog.DEFAULT_CONTAINER_ID


static func chest_variant_name(variant: String) -> String:
	return _container_definition(variant).display_name


static func chest_profile_id(entity: Dictionary) -> String:
	return chest_variant_profile_id(chest_variant(entity))


static func chest_variant_profile_id(variant: String) -> String:
	return _container_definition(variant).loot_profile_id


static func _container_definition(variant: String) -> DungeonRewardSourceDefinition:
	var source := DungeonRewardSourceCatalog.definition(variant)
	if source != null and source.entity_type == "chest":
		return source
	return DungeonRewardSourceCatalog.definition(DungeonRewardSourceCatalog.DEFAULT_CONTAINER_ID)


static func loot_level(entity: Dictionary) -> int:
	var raw: Variant = entity.get("properties", {}).get("loot_level", 1)
	if typeof(raw) not in [TYPE_INT, TYPE_FLOAT]:
		return 1
	return LootProfile.normalize_level(int(raw))


func set_loot_level(entity_id: String, level: int) -> bool:
	if level != LootProfile.normalize_level(level):
		return false
	for entity in _entities:
		if str(entity.get("id", "")) != entity_id or str(entity.get("type", "")) not in ["chest", "monster", "stairs_down"]:
			continue
		if loot_level(entity) == level:
			return false
		var properties: Dictionary = entity.get("properties", {}).duplicate(true)
		if level == 1:
			properties.erase("loot_level")
		else:
			properties["loot_level"] = level
		entity["properties"] = properties
		MonsterPopulationOrigin.protect(entity)
		DungeonRewardSourceOrigin.protect(entity)
		return true
	return false


func set_loot_profile(entity_id: String, profile_id: String) -> bool:
	if not profile_id.is_empty() and LootProfileCatalog.get_profile(profile_id) == null:
		return false
	for entity in _entities:
		if str(entity.get("id", "")) != entity_id or str(entity.get("type", "")) not in ["chest", "monster", "stairs_down"]:
			continue
		var properties: Dictionary = entity.get("properties", {}).duplicate(true)
		if str(properties.get("loot_profile_id", "")) == profile_id:
			return false
		if profile_id.is_empty():
			properties.erase("loot_profile_id")
		else:
			properties["loot_profile_id"] = profile_id
		entity["properties"] = properties
		MonsterPopulationOrigin.protect(entity)
		DungeonRewardSourceOrigin.protect(entity)
		return true
	return false


func set_chest_contents(chest_id: String, new_contents: Array[String], gold_amount: int = 5, random_mode: bool = false, hidden: bool = false, quantities: Dictionary = {}) -> bool:
	var normalized: Array[String] = []
	for item in new_contents:
		var item_id: String = "key" if item == "key_yellow" else item
		if item_id in CHEST_REWARDS and item_id not in normalized:
			normalized.append(item_id)
	var amount: int = clampi(gold_amount, 1, 999999)
	for entity in _entities:
		if str(entity.get("id", "")) != chest_id or str(entity.get("type", "")) not in ["chest", "stairs_down"]:
			continue
		var current: Dictionary = entity.get("properties", {})
		var item_amounts: Dictionary = _normalize_reward_quantities(normalized, quantities, current, "item_quantities", "gold_amount", amount)
		if chest_contents(entity) == normalized and chest_is_random(entity) == random_mode and chest_item_quantities(entity) == item_amounts and bool(current.get("hidden", false)) == hidden:
			return false
		var properties: Dictionary = current.duplicate(true)
		var stored: Dictionary = properties.get(DungeonRewardPayload.INSTANCES_KEY, {})
		for id in stored.keys():
			if not item_amounts.has(id) or int(item_amounts[id]) != stored[id].size():
				stored.erase(id)
		if stored.is_empty():
			properties.erase(DungeonRewardPayload.INSTANCES_KEY)
		properties["item_quantities"] = item_amounts
		properties["contents"] = normalized.duplicate()
		properties["loot_mode"] = _reward_mode(random_mode, normalized)
		properties["hidden"] = hidden
		if "gold" in normalized:
			properties["gold_amount"] = int(item_amounts["gold"])
		else:
			properties.erase("gold_amount")
		entity["properties"] = properties
		DungeonRewardSourceOrigin.protect(entity)
		return true
	return false


## Настраиваемая награда монстра — отдельные свойства его сущности в JSON.
## Для совместимости старых карт отсутствие loot_contents означает отсутствие награды.
static func monster_party_ids(monster: Dictionary) -> Array[String]:
	var properties: Dictionary = monster.get("properties", {})
	var primary: String = MonsterCatalog.resolve_id(str(properties.get("monster_id", MonsterCatalog.DEFAULT_MONSTER_ID)))
	var definitions: Array[MonsterDefinition] = [MonsterCatalog.get_monster(primary)]
	var raw: Variant = properties.get("monster_ids", [])
	if raw is Array:
		for item in raw:
			var member_id: String = str(item)
			if MonsterCatalog.has(member_id):
				definitions.append(MonsterCatalog.get_monster(member_id))
	var party: Array[String] = []
	for definition in MonsterCatalog.normalize_legacy_encounter(definitions):
		if party.size() >= MAX_MONSTERS_PER_ENCOUNTER:
			break
		party.append(definition.monster_id)
	return party


static func monster_party_slots(monster: Dictionary) -> Array[String]:
	var party := monster_party_ids(monster)
	var fallback := PartyFormation.positions(party)
	var stored: Variant = monster.get("properties", {}).get("formation_slots", [])
	if not stored is Array or stored.size() != MAX_MONSTERS_PER_ENCOUNTER:
		return fallback
	var slots: Array[String] = []
	for id in stored:
		if not id is String:
			return fallback
		slots.append(id)
	return slots if PartyFormation.members(slots) == party else fallback


static func valid_monster_party(party: Array[String]) -> bool:
	if party.is_empty() or party.size() > MAX_MONSTERS_PER_ENCOUNTER:
		return false
	var definitions: Array[MonsterDefinition] = []
	for member_id in party:
		if not MonsterCatalog.has(member_id):
			return false
		definitions.append(MonsterCatalog.get_monster(member_id))
	return MonsterCatalog.valid_encounter(definitions)


func set_monster_party(entity_id: String, party: Array[String]) -> bool:
	if party.size() > MAX_MONSTERS_PER_ENCOUNTER:
		return false
	var slots := PartyFormation.positions(party)
	var members := PartyFormation.members(slots)
	if not valid_monster_party(members):
		return false
	for entity in _entities:
		if str(entity.get("id", "")) != entity_id or str(entity.get("type", "")) != "monster":
			continue
		if monster_party_ids(entity) == members and monster_party_slots(entity) == slots:
			return false
		var properties: Dictionary = entity.get("properties", {}).duplicate(true)
		properties["monster_id"] = members[0]
		if members.size() > 1:
			properties["monster_ids"] = members.slice(1)
		else:
			properties.erase("monster_ids")
		properties["formation_slots"] = slots
		entity["properties"] = properties
		MonsterPopulationOrigin.protect(entity)
		return true
	return false


static func monster_loot_contents(monster: Dictionary) -> Array[String]:
	var properties: Dictionary = monster.get("properties", {})
	var items: Array[String] = []
	if str(properties.get("loot_mode", "")) == "random":
		return items
	var raw: Variant = properties.get("loot_contents", [])
	if raw is Array:
		for entry in raw:
			var item_id: String = "key" if str(entry) == "key_yellow" else str(entry)
			if item_id in CHEST_REWARDS and item_id not in items:
				items.append(item_id)
	return items


static func monster_gold_amount(monster: Dictionary) -> int:
	var properties: Dictionary = monster.get("properties", {})
	return clampi(int(properties.get("loot_gold_amount", 5)), 1, 999999)


static func monster_loot_is_random(monster: Dictionary) -> bool:
	var properties: Dictionary = monster.get("properties", {})
	if properties.has("loot_mode"):
		return str(properties["loot_mode"]) in ["random", "mixed"]
	var raw: Variant = properties.get("loot_contents", [])
	return not (raw is Array and not raw.is_empty())


func set_monster_loot(monster_id: String, contents: Array[String], gold_amount: int = 5, random_mode: bool = false, hidden: bool = false, quantities: Dictionary = {}) -> bool:
	var normalized: Array[String] = []
	for item_id in contents:
		var canonical_id: String = "key" if item_id == "key_yellow" else item_id
		if canonical_id in CHEST_REWARDS and canonical_id not in normalized:
			normalized.append(canonical_id)
	var amount: int = clampi(gold_amount, 1, 999999)
	for entity in _entities:
		if str(entity.get("id", "")) != monster_id or str(entity.get("type", "")) != "monster":
			continue
		var current: Dictionary = entity.get("properties", {})
		var item_amounts: Dictionary = _normalize_reward_quantities(normalized, quantities, current, "loot_item_quantities", "loot_gold_amount", amount)
		if monster_loot_contents(entity) == normalized and monster_loot_is_random(entity) == random_mode and monster_item_quantities(entity) == item_amounts and bool(current.get("hidden", false)) == hidden:
			return false
		var properties: Dictionary = current.duplicate(true)
		properties["loot_item_quantities"] = item_amounts
		properties["loot_contents"] = normalized.duplicate()
		properties["loot_mode"] = _reward_mode(random_mode, normalized)
		properties["hidden"] = hidden
		properties.erase("loot_gold_amount")
		if "gold" in normalized:
			properties["loot_gold_amount"] = int(item_amounts["gold"])
		entity["properties"] = properties
		MonsterPopulationOrigin.protect(entity)
		return true
	return false


## Смена вида монстра не затрагивает прочие объекты и сохраняется в JSON карты.
func set_monster_type(entity_id: String, monster_id: String) -> bool:
	if not MonsterCatalog.has(monster_id):
		return false
	for entity in _entities:
		if str(entity.get("id", "")) != entity_id or str(entity.get("type", "")) != "monster":
			continue
		var slots := monster_party_slots(entity)
		var first := slots.find(monster_party_ids(entity)[0])
		slots[first] = monster_id
		return set_monster_party(entity_id, slots)
	return false


## Тип замка является свойством двери в JSON, а не состоянием прохождения.
func set_door_lock(door_id: String, lock_id: String) -> bool:
	var normalized: String = LockCatalog.normalize(lock_id)
	for entity in _entities:
		if str(entity.get("id", "")) != door_id or str(entity.get("type", "")) != "door":
			continue
		if is_secret_door(entity) and normalized != LockCatalog.UNLOCKED:
			return false
		if LockCatalog.required_key(entity) == normalized:
			return false
		var properties: Dictionary = entity.get("properties", {}).duplicate(true)
		properties["lock_id"] = normalized
		entity["properties"] = properties
		return true
	return false


func local_portal_destination(portal_id: String) -> Vector2i:
	var source: Dictionary = {}
	for entity in _entities_by_kind.get("portal_local", []):
		if str(entity.get("id", "")) == portal_id and str(entity.get("type", "")) == "portal_local":
			source = entity
			break
	if source.is_empty():
		return Vector2i(-1, -1)
	var color: String = str(source.get("properties", {}).get("color", ""))
	if color not in PORTAL_COLORS:
		return Vector2i(-1, -1)
	var paired: Array[Dictionary] = []
	for entity in _entities_by_kind.get("portal_local", []):
		if str(entity.get("type", "")) == "portal_local" and str(entity.get("properties", {}).get("color", "")) == color:
			paired.append(entity)
	if paired.size() != 2:
		return Vector2i(-1, -1)
	var target: Dictionary = paired[1] if str(paired[0].get("id", "")) == portal_id else paired[0]
	return Vector2i(int(target["x"]), int(target["y"]))


static func is_exit(entity: Dictionary) -> bool:
	return str(entity.get("type", "")) in ["stairs_down", "stairs_up", "portal"]


static func exit_target_id(entity: Dictionary) -> String:
	return str(entity.get("properties", {}).get("target_map_id", "")).strip_edges() if is_exit(entity) else ""


static func valid_arrival_cell(destination: DungeonMap, cell: Vector2i) -> bool:
	if destination == null or destination.get_terrain(cell.x, cell.y) != "floor":
		return false
	for entity in destination.entities_at(cell.x, cell.y):
		if str(entity.get("type", "")) in ["door", "monster"]:
			return false
	return true


static func exit_target_cell(entity: Dictionary, destination: DungeonMap) -> Vector2i:
	if not is_exit(entity) or destination == null:
		return Vector2i(-1, -1)
	return destination.find_entity_position("player_spawn")


func set_exit_target(entity_id: String, target_map_id: String) -> bool:
	var normalized: String = target_map_id.strip_edges()
	for entity in _entities:
		if str(entity.get("id", "")) != entity_id or not is_exit(entity):
			continue
		var properties: Dictionary = entity.get("properties", {}).duplicate(true)
		if str(properties.get("target_map_id", "")).strip_edges() == normalized and not properties.has("target_position_enabled") and not properties.has("target_x") and not properties.has("target_y"):
			return false
		properties["target_map_id"] = normalized
		properties.erase("target_position_enabled")
		properties.erase("target_x")
		properties.erase("target_y")
		entity["properties"] = properties
		return true
	return false


static func stairs_target_id(stairs: Dictionary) -> String:
	return exit_target_id(stairs)


func set_stairs_target(stairs_id: String, target_map_id: String) -> bool:
	return set_exit_target(stairs_id, target_map_id)


func set_energy_source_configuration(entity_id: String, settings: Dictionary) -> bool:
	var properties := EnergySourceCatalog.overrides(settings)
	if properties.is_empty():
		return false
	for entity in _entities_by_kind.get(EnergySourceCatalog.ENTITY_TYPE, []):
		if str(entity["id"]) == entity_id:
			if entity["properties"] == properties:
				return false
			entity["properties"] = properties
			return true
	return false


## Идентификатор игрового события хранится на самой карте, не в сессии.
func set_trigger_event_id(trigger_id: String, event_id: String) -> bool:
	var normalized := event_id.strip_edges()
	for entity in _entities:
		if str(entity.get("id", "")) != trigger_id or str(entity.get("type", "")) != "trigger":
			continue
		var properties: Dictionary = entity.get("properties", {})
		if str(properties.get("event_id", "")) == normalized:
			return false
		var updated: Dictionary = properties.duplicate(true)
		updated["event_id"] = normalized
		entity["properties"] = updated
		return true
	return false


## Сообщение существует отдельно от объектов клетки, но может быть связано с дверью.
func message_at(x: int, y: int) -> Dictionary:
	for entity in entities_at(x, y):
		if str(entity.get("type", "")) == "message":
			return entity
	return {}


func set_message_at(x: int, y: int, text: String) -> bool:
	if not contains(x, y) or get_terrain(x, y) == "wall":
		return false
	var existing := message_at(x, y)
	var clean_text := text.strip_edges()
	if clean_text.is_empty():
		if existing.is_empty():
			return false
		_remove_entity(existing)
		return true
	# Послание прикрепляется к событию клетки, а не заменяет объект.
	# Монстр имеет приоритет: игрок должен прочитать реплику до боя.
	var activation := "enter"
	var target_id := ""
	var target_entity: Dictionary = {}
	for kind in ["monster", "door", "chest"]:
		for entity in entities_at(x, y):
			if str(entity.get("type", "")) == kind:
				activation = {"monster": "monster_encounter", "door": "door_open", "chest": "chest_open"}[kind]
				target_id = str(entity.get("id", ""))
				target_entity = entity
				break
		if not target_id.is_empty():
			break
	var data := {"text": clean_text, "activation": activation, "target_entity_id": target_id}
	if not existing.is_empty():
		if existing.get("properties", {}) == data:
			return false
		existing["properties"] = data
		MonsterPopulationOrigin.protect(target_entity)
		DungeonRewardSourceOrigin.protect(target_entity)
		return true
	if not place_entity("message", x, y):
		return false
	message_at(x, y)["properties"] = data
	MonsterPopulationOrigin.protect(target_entity)
	DungeonRewardSourceOrigin.protect(target_entity)
	return true


## Атомарный перенос: проверяем цель до изменения исходной клетки.
## kind == "wall" переносит стену; остальные kind — существующую сущность.
func move_existing(kind: String, entity_id: String, source: Vector2i, target: Vector2i) -> bool:
	if source == target or not contains(source.x, source.y) or not contains(target.x, target.y):
		return false
	if trap_reserves_cell(target) or (kind in ["wall", "door"] and _has_edge_trap_at(target)):
		return false
	if kind == "wall":
		if trap_reserves_cell(source):
			return false
		if get_terrain(source.x, source.y) != "wall" or get_terrain(target.x, target.y) != "floor":
			return false
		if not entities_at(target.x, target.y).is_empty():
			return false
		var style_id := terrain_style_at("wall", source, true)
		terrain[source.y][source.x] = "floor"
		terrain[target.y][target.x] = "wall"
		_terrain_styles["wall"].erase(source)
		_set_terrain_style("wall", target, style_id)
		return true
	if get_terrain(target.x, target.y) == "wall":
		return false
	var moving: Dictionary = {}
	for entry in _entities_by_cell.get(source, []):
		if str(entry["id"]) == entity_id and str(entry["type"]) == kind and int(entry["x"]) == source.x and int(entry["y"]) == source.y:
			moving = entry
			break
	if moving.is_empty():
		return false
	if is_secret_door(moving) and not can_place_secret_door(target):
		return false
	if _has_sliding_plates_trigger_at(target) or (kind == SlidingPlates.TRIGGER and not entities_at(target.x, target.y).is_empty()):
		return false
	var trap: TrapDefinition = TrapCatalog.from_entity(moving)
	if trap != null and not trap_placement_error(trap, target).is_empty():
		return false
	for entry in entities_at(target.x, target.y):
		if is_secret_door(entry) and kind != "message":
			return false
		if _exclusive_object_conflict(kind, str(entry["type"])) or str(entry["type"]) == kind or (kind in ["portal", "portal_local", "stairs_down"] and str(entry["type"]) in ["portal", "portal_local", "stairs_down"]):
			return false
	# Послание, привязанное к двери, монстру или сундуку, перемещается вместе с объектом.
	var bound_message: Dictionary = {}
	if kind in ["door", "monster", "chest"]:
		var source_message := message_at(source.x, source.y)
		if not source_message.is_empty():
			var message_properties: Dictionary = source_message.get("properties", {})
			var assigned_id := str(message_properties.get("target_entity_id", ""))
			var legacy_message := assigned_id.is_empty() and str(message_properties.get("activation", "enter")) == "enter" and kind in ["monster", "chest"]
			if assigned_id == entity_id or legacy_message:
				if not message_at(target.x, target.y).is_empty():
					return false
				bound_message = source_message
	moving["x"] = target.x
	moving["y"] = target.y
	MonsterPopulationOrigin.protect(moving)
	DungeonRewardSourceOrigin.protect(moving)
	DungeonTrapOrigin.protect(moving)
	if not bound_message.is_empty():
		bound_message["x"] = target.x
		bound_message["y"] = target.y
	_entities_by_cell.erase(source)
	_entities_by_cell.erase(target)
	for entity in _entities:
		var cell := Vector2i(int(entity["x"]), int(entity["y"]))
		if entity.type == "edge_trap" or (cell != source and cell != target):
			continue
		if not _entities_by_cell.has(cell):
			_entities_by_cell[cell] = []
		_entities_by_cell[cell].append(entity)
	return true


func erase_at(x: int, y: int) -> bool:
	if not contains(x, y):
		return false
	if erase_sliding_plates_mark(Vector2i(x, y)):
		return true
	var here: Array = _entities_by_cell.get(Vector2i(x, y), [])
	if not here.is_empty():
		_remove_entity(here.back())
		return true
	return set_terrain(x, y, "floor")


func _append_entity(entity: Dictionary) -> void:
	_entities.append(entity)
	_index_entity(entity)


func _index_entity(entity: Dictionary) -> void:
	var cell := Vector2i(int(entity["x"]), int(entity["y"]))
	var kind := str(entity["type"])
	if kind == "edge_trap":
		_edge_traps[edge_key(cell, edge_other(entity))] = entity
	else:
		if not _entities_by_cell.has(cell):
			_entities_by_cell[cell] = []
		_entities_by_cell[cell].append(entity)
	if not _entities_by_kind.has(kind):
		_entities_by_kind[kind] = []
	_entities_by_kind[kind].append(entity)


func _remove_entity(entity: Dictionary) -> void:
	_entities.erase(entity)
	var cell := Vector2i(int(entity["x"]), int(entity["y"]))
	var kind := str(entity["type"])
	if kind == "edge_trap":
		_edge_traps.erase(edge_key(cell, edge_other(entity)))
	else:
		var cell_entries: Array = _entities_by_cell[cell]
		cell_entries.erase(entity)
		if cell_entries.is_empty():
			_entities_by_cell.erase(cell)
	var kind_entries: Array = _entities_by_kind[kind]
	kind_entries.erase(entity)
	if kind_entries.is_empty():
		_entities_by_kind.erase(kind)


func _rebuild_entity_index() -> void:
	_entities_by_cell.clear()
	_entities_by_kind.clear()
	_edge_traps.clear()
	for entity in _entities:
		_index_entity(entity)


func entities_at(x: int, y: int) -> Array:
	var here: Array = _entities_by_cell.get(Vector2i(x, y), [])
	return here.duplicate()


func find_entity_position(kind: String) -> Vector2i:
	var matches: Array = _entities_by_kind.get(kind, [])
	if matches.is_empty():
		return Vector2i(-1, -1)
	var entity: Dictionary = matches.front()
	return Vector2i(int(entity["x"]), int(entity["y"]))


func to_dict() -> Dictionary:
	var result := {
		"schema_version": FORMAT_VERSION,
		"id": map_id,
		"name": display_name,
		"width": width,
		"height": height,
		"terrain": terrain,
		"entities": DungeonTrapOrigin.without_session(entities),
		"metadata": metadata.duplicate(true),
		"connections": [] # Зарезервировано для объединения карт в подземелье.
	}
	if not _monster_no_wander_cells.is_empty():
		result["monster_no_wander_cells"] = monster_no_wander_cells()
	var styles := terrain_styles()
	if not styles.is_empty():
		result["terrain_styles"] = styles
	return result


static func from_dict(value: Variant) -> DungeonMap:
	if typeof(value) != TYPE_DICTIONARY:
		return null
	if int(value.get("schema_version", -1)) != FORMAT_VERSION:
		return null
	var w := int(value.get("width", 0))
	var h := int(value.get("height", 0))
	if w < 1 or w > MAX_SIZE or h < 1 or h > MAX_SIZE:
		return null
	var raw_terrain: Variant = value.get("terrain", null)
	var raw_entities: Variant = value.get("entities", [])
	if typeof(raw_terrain) != TYPE_ARRAY or raw_terrain.size() != h or typeof(raw_entities) != TYPE_ARRAY:
		return null
	var result := DungeonMap.new()
	result.width = w
	result.height = h
	if not result.restore_monster_no_wander_cells(value.get("monster_no_wander_cells", [])):
		return null
	var raw_id: String = str(value.get("id", "")).strip_edges()
	if raw_id.is_empty():
		raw_id = "legacy_" + JSON.stringify({"width": w, "height": h, "terrain": raw_terrain, "entities": raw_entities}).sha256_text().substr(0, 16)
	result.map_id = raw_id.validate_filename()
	if result.map_id.is_empty():
		return null
	result.display_name = str(value.get("name", "Безымянное подземелье"))
	for row in raw_terrain:
		if typeof(row) != TYPE_ARRAY or row.size() != w:
			return null
		var new_row: Array = []
		for tile in row:
			if tile not in ["floor", "wall"]:
				return null
			new_row.append(tile)
		result.terrain.append(new_row)
	var preserve_style_ids: bool = AdventureOfferPassport.is_sealed(value) and value.metadata[AdventureOfferPassport.METADATA_KEY] is Dictionary
	if not result.restore_terrain_styles(value.get("terrain_styles", []), preserve_style_ids):
		return null
	var seen_ids: Dictionary = {}
	var previous_reward_properties := {}
	for index in range(raw_entities.size()):
		var entry: Variant = raw_entities[index]
		if typeof(entry) != TYPE_DICTIONARY:
			return null
		var x := int(entry.get("x", -1))
		var y := int(entry.get("y", -1))
		var kind := str(entry.get("type", ""))
		if not result.contains(x, y) or kind not in ENTITY_TYPES:
			return null
		var props: Variant = entry.get("properties", {})
		if typeof(props) != TYPE_DICTIONARY:
			return null
		var entity_id: String = str(entry.get("id", "")).strip_edges()
		if entity_id.is_empty():
			entity_id = "legacy_ent_%05d" % index
		if seen_ids.has(entity_id):
			return null
		seen_ids[entity_id] = true
		var properties: Dictionary = props.duplicate(true)
		if kind in ["chest", "monster", "stairs_down"]:
			DungeonRewardPayload.remove_retired_armament(properties)
			if properties != props:
				var changed := {}
				for key in props:
					if not properties.has(key) or properties[key] != props[key]:
						changed[key] = props[key]
				for key in properties:
					if not props.has(key):
						changed[key] = null
				previous_reward_properties[entity_id] = changed
		if kind == "door" and properties.has("secret") and not properties["secret"] is bool:
			return null
		if kind == "door" and bool(properties.get("secret", false)):
			var difficulty: Variant = properties.get("secret_difficulty", DEFAULT_SECRET_DIFFICULTY)
			if not (difficulty is int or difficulty is float) or not is_finite(float(difficulty)) or float(difficulty) < 0 or float(difficulty) != float(int(difficulty)) or result.get_terrain(x, y) != "floor":
				return null
			properties["secret_difficulty"] = int(difficulty)
			properties["lock_id"] = LockCatalog.UNLOCKED
		if kind == "merchant" and (not properties.is_empty() or result.get_terrain(x, y) != "floor" or not result._entities_by_kind.get("merchant", []).is_empty()):
			return null
		if kind == EnergySourceCatalog.ENTITY_TYPE:
			properties = EnergySourceCatalog.overrides(properties)
			if properties.is_empty() or result.get_terrain(x, y) != "floor":
				return null
		for existing in result.entities_at(x, y):
			if _exclusive_object_conflict(kind, str(existing["type"])) or (is_secret_door(existing) and kind != "message") or (kind == "door" and bool(properties.get("secret", false)) and existing["type"] != "message"):
				return null
		if kind == "edge_trap":
			var axis: String = str(properties.get("edge_axis", ""))
			var other := Vector2i(x, y) + edge_direction(axis)
			var definition := TrapCatalog.definition(str(properties.get("trap_id", "")))
			if axis not in ["x", "y"] or not result.contains(other.x, other.y) or definition == null or not definition.can_attach_to("edge") or not result.edge_trap_between(Vector2i(x, y), other).is_empty():
				return null
			TrapCatalog.remove_legacy_overrides(properties)
		elif kind == "trap":
			var floor_definition := TrapCatalog.definition(str(properties.get("trap_id", TrapCatalog.DEFAULT_TRAP_ID)))
			if floor_definition == null or floor_definition.dedicated_tool or floor_definition.placement != "floor":
				return null
			TrapCatalog.remove_legacy_overrides(properties)
		elif kind == "door" and properties.has("trap"):
			var attachment: Variant = properties.trap
			if not attachment is Dictionary:
				return null
			var door_definition := TrapCatalog.get_trap(str(attachment.get("trap_id", "")))
			if door_definition == null or not door_definition.can_attach_to("door"):
				return null
			TrapCatalog.remove_legacy_overrides(attachment)
		elif kind == "monster":
			if MonsterPopulationOrigin.of({"type": kind, "properties": properties}) == MonsterPopulationOrigin.SESSION:
				return null
			var party: Array[String] = monster_party_ids({"properties": properties})
			var primary: MonsterDefinition = MonsterCatalog.get_monster(party[0])
			if MonsterCatalog.is_exclusive_encounter(primary):
				var raw_party: Variant = properties.get("monster_ids", [])
				var original_id: String = MonsterCatalog.resolve_id(str(properties.get("monster_id", MonsterCatalog.DEFAULT_MONSTER_ID)))
				if original_id != primary.monster_id or (raw_party is Array and not raw_party.is_empty()):
					properties["monster_id"] = primary.monster_id
					properties.erase("monster_ids")
		elif kind == "chest":
			var variant: String = chest_variant({"type": "chest", "properties": properties})
			if variant == "chest":
				properties.erase("variant")
			else:
				properties["variant"] = variant
		var entity := {"id": entity_id, "type": kind, "x": x, "y": y, "properties": properties}
		if DungeonTrapOrigin.of(entity) == DungeonTrapOrigin.SESSION:
			return null
		if kind == "chest" and (DungeonRewardSourceOrigin.of(entity) == DungeonRewardSourceOrigin.SESSION or not DungeonRewardPayload.stored_instances_valid(entity)):
			return null
		result._append_entity(entity)
	var sliding_triggers: Array = result._entities_by_kind.get(SlidingPlates.TRIGGER, [])
	if sliding_triggers.size() > 1:
		return null
	if not sliding_triggers.is_empty():
		var trigger: Dictionary = sliding_triggers[0]
		var tx: int = int(trigger["x"])
		var ty: int = int(trigger["y"])
		if result.get_terrain(tx, ty) != "floor" or result.entities_at(tx, ty).size() != 1:
			return null
		var marks: Variant = trigger["properties"].get("walls", [])
		if not str(result.sliding_plates_configuration(marks)["error"]).is_empty():
			return null
		trigger["properties"]["walls"] = marks
	var raw_metadata: Variant = value.get("metadata", {"theme": DEFAULT_THEME})
	if typeof(raw_metadata) == TYPE_DICTIONARY:
		result.metadata = raw_metadata.duplicate(true)
		result._retired_armament_metadata_changed = DungeonTreasureConfiguration.remove_retired_armament(result.metadata)
		if not preserve_style_ids and result.metadata.has(DungeonGenerationParameters.METADATA_KEY):
			var generation: Variant = result.metadata[DungeonGenerationParameters.METADATA_KEY]
			var restored := DungeonGenerationParameters.restore(generation)
			if restored["ok"]:
				generation.merge(restored["parameters"].to_dict(), true)
	var party_rules := HeroPartyRules.from_metadata(result.metadata)
	if party_rules == null:
		return null
	if party_rules.restricted and not preserve_style_ids:
		var raw_rules: Dictionary = result.metadata[HeroPartyRules.METADATA_KEY]
		if raw_rules.get("allowed_ids") != party_rules.allowed_ids:
			raw_rules["allowed_ids"] = party_rules.allowed_ids
		if raw_rules.has("required_ids") and raw_rules["required_ids"] != party_rules.required_ids:
			raw_rules["required_ids"] = party_rules.required_ids
	if not previous_reward_properties.is_empty():
		var previous := result.entities.duplicate(true)
		for entity: Dictionary in previous:
			for key in previous_reward_properties.get(entity.id, {}):
				var old_value: Variant = previous_reward_properties[entity.id][key]
				if old_value == null:
					entity.properties.erase(key)
				else:
					entity.properties[key] = old_value
		result._retired_armament_previous_entities = previous
		var current := {"width": result.width, "height": result.height, "terrain": result.terrain, "entities": DungeonTrapOrigin.without_session(result.entities)}
		if not result.monster_no_wander_cells().is_empty():
			current["monster_no_wander_cells"] = result.monster_no_wander_cells()
		result._retired_armament_current_signature = JSON.stringify(current).sha256_text()
	if (not previous_reward_properties.is_empty() or result._retired_armament_metadata_changed) and preserve_style_ids and not AdventureOfferPassport.describe(value).is_empty():
		result.metadata[AdventureOfferPassport.METADATA_KEY]["signature"] = AdventureOfferPassport._signature(result.to_dict())
	return result
