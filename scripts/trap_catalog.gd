class_name TrapCatalog
extends RefCounted

const DEFAULT_TRAP_ID := "spikes"
const LEGACY_OVERRIDE_FIELDS := ["detection_difficulty", "avoidance_difficulty", "disarm_difficulty", "avoidance_stat", "initial_state"]
const DIRECTORY := "res://traps"

static var _definitions: Dictionary = {}
static var _loaded: bool = false
static var _reserving_definitions: Array[TrapDefinition] = []


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_definitions = read_directory(DIRECTORY)
	for definition: TrapDefinition in _definitions.values():
		if definition.reserves_map_cells:
			_reserving_definitions.append(definition)
	_loaded = true


static func read_directory(directory: String) -> Dictionary:
	var definitions := {}
	var duplicates := {}
	for resource_id in ResourceCatalog.list_ids(directory):
		var trap := ResourceCatalog.load_by_id(directory, resource_id) as TrapDefinition
		if trap == null or not trap.validation_error().is_empty():
			push_warning("Invalid trap resource: " + resource_id)
			continue
		if definitions.has(trap.trap_id) or duplicates.has(trap.trap_id):
			definitions.erase(trap.trap_id)
			duplicates[trap.trap_id] = true
			push_warning("Duplicate trap ID: %s" % trap.trap_id)
			continue
		definitions[trap.trap_id] = trap
	return definitions


static func list_ids(placement: String = "", include_dedicated: bool = true) -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for trap_id in _definitions:
		var trap: TrapDefinition = _definitions[trap_id]
		if not include_dedicated and trap.dedicated_tool:
			continue
		if placement.is_empty() or trap.can_attach_to(placement):
			ids.append(trap_id)
	ids.sort()
	return ids


static func has(trap_id: String) -> bool:
	return definition(trap_id) != null


static func definition(trap_id: String) -> TrapDefinition:
	_ensure_loaded()
	return _definitions.get(trap_id) as TrapDefinition


static func resolve_id(trap_id: String) -> String:
	if not has(trap_id):
		push_warning("Unknown trap ID: " + trap_id)
		return DEFAULT_TRAP_ID
	return trap_id


static func get_trap(trap_id: String) -> TrapDefinition:
	return definition(resolve_id(trap_id))


static func settings(entity: Dictionary) -> Dictionary:
	var kind: String = str(entity.get("type", ""))
	if kind != "door" and not is_standalone_entity(entity):
		return {}
	var properties: Dictionary = entity.get("properties", {})
	var is_door: bool = kind == "door"
	var trap_id: String = DungeonMap.door_trap_id(entity) if is_door else DungeonMap.trap_id(entity)
	if is_door and trap_id.is_empty():
		return {}
	var definition: TrapDefinition = get_trap(trap_id)
	if not definition.can_attach_to("door" if is_door else ("edge" if kind == "edge_trap" else "floor")):
		return {}
	var source: Dictionary = properties.get("trap", {}) if is_door else properties
	return normalize_settings(definition, source)


static func normalize_settings(definition: TrapDefinition, source: Dictionary) -> Dictionary:
	var hidden: Variant = source.get("hidden", definition.hidden_by_default)
	return {"hidden": hidden if typeof(hidden) == TYPE_BOOL else definition.hidden_by_default}


static func settings_overrides(definition: TrapDefinition, source: Dictionary) -> Dictionary:
	var values: Dictionary = normalize_settings(definition, source)
	return values if values["hidden"] != definition.hidden_by_default else {}


static func remove_legacy_overrides(properties: Dictionary) -> void:
	for field in LEGACY_OVERRIDE_FIELDS:
		properties.erase(field)


static func is_floor_entity(entity: Dictionary) -> bool:
	return str(entity.get("type", "")) in ["trap", SlidingPlates.TRIGGER]


static func is_standalone_entity(entity: Dictionary) -> bool:
	return is_floor_entity(entity) or entity.get("type") == "edge_trap"


static func from_entity(entity: Dictionary) -> TrapDefinition:
	if not is_standalone_entity(entity):
		return null
	var definition: TrapDefinition = get_trap(DungeonMap.trap_id(entity))
	if definition.trap_id == SlidingPlates.TRIGGER and entity.get("type") != SlidingPlates.TRIGGER:
		return null
	return definition if definition.can_attach_to("edge" if entity.get("type") == "edge_trap" else "floor") else null


static func from_door(door: Dictionary) -> TrapDefinition:
	var trap_id: String = DungeonMap.door_trap_id(door)
	return get_trap(trap_id) if not trap_id.is_empty() else null


static func from_placement(entity: Dictionary) -> TrapDefinition:
	return from_door(entity) if entity.get("type") == "door" else from_entity(entity)


static func editor_extensions() -> Array[TrapEditorExtension]:
	var result: Array[TrapEditorExtension] = []
	for id in list_ids():
		var extension := definition(id).editor_extension
		if extension != null:
			result.append(extension)
	return result


static func editor_tool_binding(tool_id: String) -> Dictionary:
	for extension in editor_extensions():
		var group := extension.palette_group()
		for tool in group.get("tools", []):
			if tool.get("id") == tool_id:
				return {"extension": extension, "group": group.id, "tool": tool}
	return {}



static func reserving_definitions() -> Array[TrapDefinition]:
	_ensure_loaded()
	return _reserving_definitions
