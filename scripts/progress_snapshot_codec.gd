class_name ProgressSnapshotCodec
extends RefCounted

const FORMAT_VERSION: int = 13
const TRAP_STATE_FORMAT_VERSION: int = 12
const MERCHANT_FORMAT_VERSION: int = 11
const ACTION_FORMAT_VERSION: int = 10
const EXPEDITION_FORMAT_VERSION: int = 9
const TRAP_SETTINGS_FORMAT_VERSION: int = 8
const TRAP_FORMAT_VERSION: int = 7
const REWARD_FORMAT_VERSION: int = 6
const POPULATION_FORMAT_VERSION: int = 5
const MOVEMENT_FORMAT_VERSION: int = 4
const ITEM_FORMAT_VERSION: int = 3
const PREVIOUS_FORMAT_VERSION: int = 2
const LEGACY_FORMAT_VERSION: int = 1
const RETIRED_ARMAMENT_MAP_SIGNATURES := {
	"map_varg_01_dead_garrison_treasury": {
		"current": "4497cbc67a0b14461122edca84c0822d1428a6c80c7a65306f4f04902288cd26",
		"previous": ["d1e483bc4517a6502f6c3c72234f6e0e081ec2ba3edd15596c11db32eadf87f8", "d8f5fd8f2bf99ef13bde504b8819ba1f952a6d391b56986d94ccfbe2fc9bd240"]
	}
}
const FLOOR_FLAGS := [
	"exit_rewards", "removed", "chests", "traps", "revealed_traps", "discharged_traps", "failed_trap_disarms", "discovered_secret_doors", "triggers", "messages"
]


const LEGACY_CHARACTER_ID := "petushan"
const CURRENT_CHARACTER_ID := "greb"
const CHARACTER_ID_FIELDS := ["hero_id", "definition_id", "ability_id", "action_id", "status_id", "counter_ability_id", "source_ability_id", "target_status_id", "actor_status_id", "hero_ids", "ability_ids", "personal_ability_ids", "learned_ability_ids", "saved_action_slots", "action_chain", "initial_chain", "locked_hero_arsenal", "status_ids"]
const CHARACTER_ID_MAPS := ["statuses", "overworld_statuses", "energy_cooldowns", "intermission_usage"]


static func migrate_character_ids(value: Variant, field: String = "") -> Variant:
	if value is String and field in CHARACTER_ID_FIELDS:
		return _current_character_id(value)
	if value is Array:
		var array: Array = value
		var updated: Array = array
		for index in array.size():
			var item: Variant = migrate_character_ids(array[index], field)
			if not is_same(item, array[index]):
				if is_same(updated, array):
					updated = array.duplicate()
				updated[index] = item
		return updated
	if value is Dictionary:
		var dictionary: Dictionary = value
		var updated: Dictionary = dictionary
		for key in dictionary:
			var new_key: Variant = _current_character_id(key) if key is String and field in CHARACTER_ID_MAPS else key
			var item: Variant = migrate_character_ids(dictionary[key], str(key))
			if new_key != key and item is Dictionary and item.get("label") == key:
				item = item.duplicate()
				item["label"] = new_key
			if new_key != key or not is_same(item, dictionary[key]):
				if is_same(updated, dictionary):
					updated = dictionary.duplicate()
				if new_key != key:
					updated.erase(key)
					if dictionary.has(new_key):
						continue
				updated[new_key] = item
		return updated
	return value


static func _current_character_id(value: String) -> String:
	if value == LEGACY_CHARACTER_ID or value.begins_with(LEGACY_CHARACTER_ID + "_"):
		return CURRENT_CHARACTER_ID + value.substr(LEGACY_CHARACTER_ID.length())
	return value


static func map_signature(map_ref: DungeonMap, include_wander: bool = true) -> String:
	return JSON.stringify(_normalize_signature_numbers(_signature_data(map_ref, include_wander))).sha256_text()


static func matches_map_signature(map_ref: DungeonMap, signature: String, include_wander: bool = true, allow_retired_armament: bool = false) -> bool:
	if signature == map_signature(map_ref, include_wander):
		return true
	if signature == JSON.stringify(_signature_data(map_ref, include_wander)).sha256_text():
		return true
	var reloaded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(map_ref.to_dict())))
	if reloaded != null and signature == JSON.stringify(_signature_data(reloaded, include_wander)).sha256_text():
		return true
	if not allow_retired_armament:
		return false
	var known: Dictionary = RETIRED_ARMAMENT_MAP_SIGNATURES.get(map_ref.map_id, {})
	if not known.is_empty() and map_signature(map_ref) == known.current and signature in known.previous:
		return true
	var current := _signature_data(map_ref, true)
	if not map_ref._retired_armament_previous_entities.is_empty() and map_ref._retired_armament_current_signature == JSON.stringify(current).sha256_text():
		var previous := _signature_data(map_ref, include_wander)
		previous.entities = map_ref._retired_armament_previous_entities
		if signature in [JSON.stringify(previous).sha256_text(), JSON.stringify(_normalize_signature_numbers(previous)).sha256_text()]:
			return true
	return false


static func _signature_data(map_ref: DungeonMap, include_wander: bool) -> Dictionary:
	var data := {
		"width": map_ref.width,
		"height": map_ref.height,
		"terrain": map_ref.terrain,
		"entities": DungeonTrapOrigin.without_session(map_ref.entities)
	}
	if include_wander and not map_ref.monster_no_wander_cells().is_empty():
		data["monster_no_wander_cells"] = map_ref.monster_no_wander_cells()
	return data


static func _normalize_signature_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var normalized := {}
		for key in value:
			normalized[key] = _normalize_signature_numbers(value[key])
		return normalized
	if value is Array:
		var normalized: Array = []
		for element in value:
			normalized.append(_normalize_signature_numbers(element))
		return normalized
	if value is float and absf(value) <= 9007199254740991.0 and value == floorf(value):
		return int(value)
	return value


static func capture_terrain_state(map_ref: DungeonMap) -> Dictionary:
	var states := {}
	for entity: Dictionary in map_ref.entities:
		var definition := TrapCatalog.from_placement(entity)
		if definition == null:
			continue
		var state := definition.capture_map_state(map_ref, entity)
		if not state.is_empty():
			states[entity.id] = {"trap_id": definition.trap_id, "state": state}
	return {"trap_map_states": states}


static func _decode_terrain_states(raw: Dictionary, map_ref: DungeonMap) -> Dictionary:
	if raw.has("trap_map_states"):
		if not raw.trap_map_states is Dictionary or raw.has("sliding_plates_shifted") or raw.has("sliding_plates_trigger_id"):
			return {}
		return {"states": raw.trap_map_states}
	# Совместимость сохранений, созданных до переноса состояния механизма в ресурс.
	var id := map_ref.sliding_plates_trigger_id()
	var shifted: Variant = raw.get("sliding_plates_shifted", false)
	if not shifted is bool or (raw.has("sliding_plates_trigger_id") and (id.is_empty() or raw.sliding_plates_trigger_id != id)) or (shifted and id.is_empty()):
		return {}
	var states := {}
	if not id.is_empty():
		states[id] = {"trap_id": SlidingPlates.TRIGGER, "state": {"shifted": shifted}}
	return {"states": states}


static func restore_terrain_map(map_ref: DungeonMap, raw_floor: Dictionary) -> DungeonMap:
	var runtime_map := map_ref.copy_for_play()
	if runtime_map == null:
		return null
	var decoded := _decode_terrain_states(raw_floor, runtime_map)
	if decoded.is_empty():
		return null
	var states: Dictionary = decoded.states
	var applied := {}
	for entity: Dictionary in runtime_map.entities:
		if not states.has(entity.id):
			continue
		var record: Variant = states[entity.id]
		var definition := TrapCatalog.from_placement(entity)
		if definition == null or not record is Dictionary or record.size() != 2 or record.get("trap_id") != definition.trap_id or not record.get("state") is Dictionary:
			return null
		if not definition.restore_map_state(runtime_map, entity, record.state):
			return null
		applied[entity.id] = true
	if applied.size() != states.size() or capture_terrain_state(runtime_map).trap_map_states != states:
		return null
	return runtime_map


static func encode_floor(state: Dictionary) -> Dictionary:
	var position: Vector2i = state.get("position", Vector2i(-1, -1))
	var result: Dictionary = {
		"map_id": str(state.get("map_id", "")),
		"position": [position.x, position.y],
		"ground_loot": state.get("ground_loot", []).duplicate(true),
		"revealed": state.get("revealed", []).duplicate(true)
	}
	if state.has("monster_movement"):
		result["monster_movement"] = state["monster_movement"].duplicate(true)
		result["monster_tick"] = state.get("monster_tick", 0.0)
	if state.has("population"):
		result["population"] = state["population"].duplicate(true)
	if state.has("generated_rewards"):
		result["generated_rewards"] = state["generated_rewards"].duplicate(true)
	if not state.get("trap_states", {}).is_empty():
		result["trap_states"] = state.trap_states.duplicate(true)
	if state.has("generated_traps"):
		result["generated_traps"] = DungeonTrapSessionLayout.encode(state["generated_traps"])
	for field in FLOOR_FLAGS:
		result[field] = state.get(field, {}).duplicate(true)
	result["energy_sources"] = state.get("energy_sources", {}).duplicate(true)
	if not state.get("merchant_shop", {}).is_empty():
		result["merchant_shop"] = state.merchant_shop.duplicate(true)
	if not state.get("trap_map_states", {}).is_empty():
		result["trap_map_states"] = state.trap_map_states.duplicate(true)
	return result


static func decode_floor(data: Variant, map_ref: DungeonMap, require_movement: bool = false, require_population: bool = false, require_rewards: bool = false, require_traps: bool = false, require_trap_settings: bool = false) -> Dictionary:
	if not (data is Dictionary) or map_ref == null or str(data.get("map_id", "")) != map_ref.map_id:
		return {}
	var decoded_terrain := _decode_terrain_states(data, map_ref)
	var terrain_state := capture_terrain_state(map_ref)
	if decoded_terrain.is_empty() or decoded_terrain.states != terrain_state.trap_map_states:
		return {}
	var raw_position: Variant = data.get("position")
	if not (raw_position is Array) or raw_position.size() != 2:
		return {}
	if not _is_integer(raw_position[0]) or not _is_integer(raw_position[1]):
		return {}
	var position := Vector2i(int(raw_position[0]), int(raw_position[1]))
	if not map_ref.contains(position.x, position.y) or map_ref.get_terrain(position.x, position.y) != "floor":
		return {}
	var raw_revealed: Variant = data.get("revealed")
	if not (raw_revealed is Array) or raw_revealed.size() != map_ref.height:
		return {}
	for row in raw_revealed:
		if not (row is Array) or row.size() != map_ref.width:
			return {}
		for visible_cell in row:
			if typeof(visible_cell) != TYPE_BOOL:
				return {}
	var raw_ground: Variant = data.get("ground_loot")
	if not (raw_ground is Array):
		return {}
	var ground_ids: Dictionary = {}
	var retained_ground: Array = []
	var ordinary_count := 0
	for container in raw_ground:
		if not (container is Dictionary) or typeof(container.get("id")) != TYPE_STRING:
			return {}
		var container_id: String = str(container["id"])
		if container_id.is_empty() or ground_ids.has(container_id):
			return {}
		ground_ids[container_id] = true
		if container.has("fallen_instance_id") or container.has("hero_id"):
			if not PlaythroughIdentity.is_valid(container.get("fallen_instance_id"), "hero_") or not container.get("hero_id") is String or not HeroCatalog.has(container["hero_id"]):
				return {}
		else:
			ordinary_count += 1
			if ordinary_count > map_ref.width * map_ref.height:
				return {}
		if not _is_integer(container.get("x")) or not _is_integer(container.get("y")):
			return {}
		var x: int = int(container["x"])
		var y: int = int(container["y"])
		if not map_ref.contains(x, y) or map_ref.get_terrain(x, y) != "floor":
			return {}
		if not (container.get("loot") is Array) or container["loot"].is_empty():
			return {}
		var retained_loot: Array = []
		for item in container["loot"]:
			if not (item is Dictionary) or typeof(item.get("item_id")) != TYPE_STRING:
				return {}
			if not _is_integer(item.get("quantity")) or int(item["quantity"]) <= 0:
				return {}
			if ItemCatalog.RETIRED_ITEM_IDS.has(item["item_id"]):
				continue
			if ItemCatalog.get_item(str(item["item_id"])) == null:
				return {}
			retained_loot.append(item.duplicate(true))
			if item.has("instances"):
				var instances: Variant = item["instances"]
				var definition: ItemDefinition = ItemCatalog.get_item(str(item["item_id"]))
				if not (instances is Array) or definition == null or definition.category != ItemDefinition.Category.EQUIPMENT or definition.stackable or instances.size() != int(item["quantity"]):
					return {}
				for raw_instance in instances:
					var instance: ItemInstance = ItemInstance.from_dict(raw_instance)
					if instance == null or instance.item_id != str(item["item_id"]):
						return {}
			if item.has("durabilities"):
				if not (item["durabilities"] is Array) or item["durabilities"].size() != int(item["quantity"]):
					return {}
				for index in range(item["durabilities"].size()):
					var durability: Variant = item["durabilities"][index]
					if not _is_integer(durability) or int(durability) < 0:
						return {}
					if item.has("instances") and int(item["instances"][index]["durability"]) != int(durability):
						return {}
		if not retained_loot.is_empty():
			var retained: Dictionary = container.duplicate(true)
			retained.loot = retained_loot
			retained_ground.append(retained)
	var restored: Dictionary = {
		"map_id": map_ref.map_id,
		"trap_map_states": terrain_state.trap_map_states.duplicate(true),
		"position": position,
		"ground_loot": retained_ground,
		"revealed": raw_revealed.duplicate(true)
	}
	for field in FLOOR_FLAGS:
		var flags: Variant = data.get(field, {} if field in ["revealed_traps", "discharged_traps", "failed_trap_disarms", "discovered_secret_doors"] else null)
		if not (flags is Dictionary):
			return {}
		for entity_id in flags:
			if typeof(entity_id) != TYPE_STRING or str(entity_id).is_empty() or typeof(flags[entity_id]) != TYPE_BOOL:
				return {}
		restored[field] = flags.duplicate(true)
	var secret_ids: Dictionary = {}
	for door in map_ref.secret_doors():
		secret_ids[str(door["id"])] = true
	for door_id in restored["discovered_secret_doors"]:
		if not secret_ids.has(door_id) or not restored["discovered_secret_doors"][door_id]:
			return {}
	var sources: Variant = data.get("energy_sources", {})
	if not sources is Dictionary or not _valid_energy_sources(sources, map_ref):
		return {}
	restored["energy_sources"] = sources.duplicate(true)
	var raw_shop: Variant = data.get("merchant_shop", {})
	if not raw_shop is Dictionary:
		return {}
	var shop := {}
	if not raw_shop.is_empty():
		if map_ref.find_entity_position("merchant") == Vector2i(-1, -1) or not valid_random_integer(raw_shop.get("seed")):
			return {}
		shop = ExpeditionShopState.restore(raw_shop, int(raw_shop.seed))
		if shop.is_empty() or not shop.initialized:
			return {}
	restored["merchant_shop"] = shop
	for entity_id in restored["discharged_traps"]:
		if not restored["traps"].has(entity_id):
			return {}
	if require_population and not data.has("population"):
		return {}
	var population := _decode_population(data.get("population", {"initialized": true, "instances": {}}), map_ref, restored["removed"], require_population)
	if population.is_empty():
		return {}
	restored["population"] = population
	if require_rewards and not data.has("generated_rewards"):
		return {}
	var rewards := _decode_generated_rewards(data.get("generated_rewards", {"initialized": true, "instances": {}}), map_ref, population["instances"])
	if rewards.is_empty():
		return {}
	restored["generated_rewards"] = rewards
	if require_traps and not data.has("generated_traps"):
		return {}
	var traps := DungeonTrapSessionLayout.restore(data.get("generated_traps", DungeonTrapSessionLayout.empty()), map_ref, population, rewards, require_trap_settings)
	if traps.is_empty():
		return {}
	restored["generated_traps"] = traps
	var states: Variant = data.get("trap_states", {})
	if not states is Dictionary:
		return {}
	if not states.is_empty():
		var materialized := DungeonTrapSessionLayout.materialize(map_ref, traps)
		if materialized == null:
			return {}
		var definitions := {}
		for entity in materialized.entities:
			if states.has(entity.id):
				definitions[entity.id] = TrapCatalog.from_door(entity) if entity.type == "door" else TrapCatalog.from_entity(entity)
		for id in states:
			if not states[id] is Dictionary or definitions.get(id) == null or not definitions[id].valid_state(states[id]):
				return {}
		restored["trap_states"] = states.duplicate(true)
	if require_movement or not population["instances"].is_empty() or data.has("monster_movement") or data.has("monster_tick"):
		var movement: Variant = data.get("monster_movement")
		var tick: Variant = data.get("monster_tick")
		if not (movement is Dictionary) or not _finite_number(tick) or float(tick) < 0.0 or float(tick) >= GameSession.MONSTER_TICK_SECONDS + 0.0000001:
			return {}
		if not _valid_monster_movement(movement, map_ref, restored["removed"], population["instances"]):
			return {}
		restored["monster_movement"] = movement.duplicate(true)
		restored["monster_tick"] = float(tick)
	return restored


static func _valid_energy_sources(records: Dictionary, map_ref: DungeonMap) -> bool:
	var sources: Dictionary = {}
	for entity in map_ref.entities:
		if entity.get("type") == EnergySourceCatalog.ENTITY_TYPE:
			sources[entity["id"]] = true
	for id in records:
		var record: Variant = records[id]
		if not sources.has(id) or not record is Dictionary:
			return false
		var remaining: Variant = record.get("remaining")
		var applications: Variant = record.get("applications")
		var capacity: Variant = record.get("capacity")
		if not _is_integer(remaining) or remaining < 0 or remaining > EnergySourceCatalog.MAX_VALUE or not _is_integer(capacity) or capacity > EnergySourceCatalog.MAX_VALUE or not applications is Array or applications.is_empty() or remaining + applications.size() != capacity:
			return false
		for application in applications:
			if not application is Array or application.is_empty() or application.size() > GameSession.MAX_PARTY_SIZE:
				return false
			var seen := {}
			for entry in application:
				if not entry is Dictionary or not entry.get("hero_id") is String or not HeroCatalog.has(entry["hero_id"]) or seen.has(entry["hero_id"]):
					return false
				var amount: Variant = entry.get("amount")
				if not _is_integer(amount) or amount <= 0 or amount > EnergySourceCatalog.MAX_VALUE:
					return false
				seen[entry["hero_id"]] = true
	return true


static func _finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _valid_cell(raw: Variant, map_ref: DungeonMap) -> bool:
	if not raw is Array or raw.size() != 2 or not _finite_number(raw[0]) or not _finite_number(raw[1]):
		return false
	if raw[0] < 0 or raw[0] >= map_ref.width or raw[1] < 0 or raw[1] >= map_ref.height:
		return false
	return _is_integer(raw[0]) and _is_integer(raw[1])


static func _cell(raw: Array) -> Vector2i:
	return Vector2i(int(raw[0]), int(raw[1]))


static func _decode_generated_rewards(raw: Variant, map_ref: DungeonMap, population: Dictionary) -> Dictionary:
	if not raw is Dictionary or not raw.get("initialized") is bool or not raw.initialized or not raw.get("instances") is Dictionary:
		return {}
	if raw.has("seed") != raw.has("algorithm_version"):
		return {}
	if raw.has("seed") and (not valid_random_integer(raw.seed) or not _is_integer(raw.algorithm_version) or int(raw.algorithm_version) < 1):
		return {}
	if raw.instances.size() > map_ref.width * map_ref.height or (not raw.instances.is_empty() and not raw.has("seed")):
		return {}
	var occupied := {}
	var map_ids := {}
	for entity in map_ref.entities:
		map_ids[entity.id] = true
	var normalized := {}
	var reserved := DungeonRewardPlacement._reserved(map_ref, [])
	var population_cells := {}
	for entity: Dictionary in population.values():
		population_cells[Vector2i(entity.x, entity.y)] = true
	for id in raw.instances:
		var entity: Variant = raw.instances[id]
		if not id is String or id.is_empty() or map_ids.has(id) or population.has(id) or not entity is Dictionary or entity.get("id") != id or not entity.get("type") is String or not entity.get("properties") is Dictionary:
			return {}
		if not _valid_cell([entity.get("x"), entity.get("y")], map_ref):
			return {}
		var cell := Vector2i(int(entity.x), int(entity.y))
		entity = entity.duplicate(true)
		var previous_contents: Variant = entity.properties.get("contents")
		var had_retired: bool = previous_contents is Array and previous_contents.any(func(item_id: Variant) -> bool: return ItemCatalog.RETIRED_ITEM_IDS.has(item_id))
		DungeonRewardPayload.remove_retired_armament(entity.properties)
		if had_retired and entity.properties.get("contents") == []:
			entity.properties.erase("variant")
		var source := DungeonRewardSourceCatalog.for_entity(entity)
		if source == null or source.placement_weight <= 0.0 or DungeonRewardSourceOrigin.of(entity) != DungeonRewardSourceOrigin.SESSION or reserved.has(cell) or occupied.has(cell):
			return {}
		if not DungeonRewardPlacement._available(map_ref, cell, source.allows_monster_overlap) or (population_cells.has(cell) and not source.allows_monster_overlap):
			return {}
		var properties: Dictionary = entity.properties
		if properties.get("loot_mode") != "fixed" or not properties.get("hidden") is bool or (properties.hidden and not source.supports_hidden) or not properties.get("contents") is Array or not properties.get("item_quantities") is Dictionary:
			return {}
		if properties.contents.size() != properties.item_quantities.size() or (properties.contents.is_empty() and source.source_id != DungeonRewardSourceCatalog.DEFAULT_CONTAINER_ID):
			return {}
		if not properties.get(DungeonRewardPayload.INSTANCES_KEY, {}) is Dictionary:
			return {}
		var items := {}
		for item_id in properties.contents:
			if not item_id is String or items.has(item_id) or not _is_integer(properties.item_quantities.get(item_id)) or int(properties.item_quantities[item_id]) <= 0:
				return {}
			var item := ItemCatalog.get_item(item_id)
			if not DungeonTreasureCatalog.is_eligible_item(item) or not source.accepts_item(item):
				return {}
			if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable and not properties.get(DungeonRewardPayload.INSTANCES_KEY, {}).has(item_id):
				return {}
			items[item_id] = true
		if properties.has("gold_amount") and (not _is_integer(properties.gold_amount) or properties.gold_amount != properties.item_quantities.get("gold")):
			return {}
		var effective := DungeonMap.chest_item_quantities(entity)
		if effective.size() != items.size() or not DungeonRewardPayload.stored_instances_valid(entity):
			return {}
		for item_id in items:
			if effective.get(item_id) != properties.item_quantities[item_id]:
				return {}
		var canonical := properties.duplicate(true)
		for item_id in canonical.item_quantities:
			canonical.item_quantities[item_id] = int(canonical.item_quantities[item_id])
		if canonical.has("gold_amount"):
			canonical.gold_amount = int(canonical.gold_amount)
		for item_id in canonical.get(DungeonRewardPayload.INSTANCES_KEY, {}):
			var records: Array = canonical[DungeonRewardPayload.INSTANCES_KEY][item_id]
			for index in range(records.size()):
				records[index] = ItemInstance.from_dict(records[index]).to_dict()
		occupied[cell] = true
		normalized[id] = {"id": id, "type": entity.type, "x": cell.x, "y": cell.y, "properties": canonical}
	var result := {"initialized": true, "instances": normalized}
	if raw.has("seed"):
		result["seed"] = raw.seed
		result["algorithm_version"] = int(raw.algorithm_version)
	return result


static func _decode_population(raw: Variant, map_ref: DungeonMap, removed: Dictionary, require_state: bool) -> Dictionary:
	if not raw is Dictionary or not raw.get("initialized") is bool or not raw["initialized"] or not raw.get("instances") is Dictionary:
		return {}
	if raw.has("seed") != raw.has("algorithm_version"):
		return {}
	if raw.has("seed") and (not valid_random_integer(raw["seed"]) or not _is_integer(raw["algorithm_version"]) or int(raw["algorithm_version"]) < 1):
		return {}
	var instances: Dictionary = raw["instances"]
	if instances.size() > map_ref.width * map_ref.height:
		return {}
	var occupied := {}
	var normalized := {}
	var map_ids := {}
	for entity in map_ref.entities:
		map_ids[str(entity["id"])] = true
	for id in instances:
		if not id is String or id.is_empty() or map_ids.has(id):
			return {}
		var entity: Variant = instances[id]
		if not entity is Dictionary or entity.get("id") != id or entity.get("type") != "monster" or not entity.get("properties") is Dictionary:
			return {}
		if not _valid_cell([entity.get("x"), entity.get("y")], map_ref):
			return {}
		var cell := Vector2i(int(entity["x"]), int(entity["y"]))
		if occupied.has(cell) or (not map_ref.can_place_population_monster_at(cell) and not AdventureBossEncounter.is_guard(entity, map_ref)):
			return {}
		var properties: Dictionary = entity["properties"]
		if MonsterPopulationOrigin.of(entity) != MonsterPopulationOrigin.SESSION or not properties.get("monster_id") is String or not properties.get("monster_ids", []) is Array:
			return {}
		var party: Array[String] = [properties["monster_id"]]
		for member in properties.get("monster_ids", []):
			if not member is String:
				return {}
			party.append(member)
		if not DungeonMap.valid_monster_party(party):
			return {}
		var canonical := DungeonMap.monster_spawn_properties(party, MonsterPopulationOrigin.SESSION)
		if properties != canonical:
			return {}
		occupied[cell] = true
		normalized[id] = {"id": id, "type": "monster", "x": cell.x, "y": cell.y, "properties": canonical}
	var health: Variant = raw.get("health", {} if not require_state else null)
	var defeated: Variant = raw.get("defeated_cells", {} if not require_state else null)
	if not health is Dictionary or not defeated is Dictionary:
		return {}
	var normalized_health := {}
	var normalized_defeated := {}
	for id in health:
		if not normalized.has(id) or removed.has(id):
			return {}
		var definitions: Array[MonsterDefinition] = []
		for monster_id in DungeonMap.monster_party_ids(normalized[id]):
			definitions.append(MonsterCatalog.get_monster(monster_id))
		var members := BattleState.encounter_members(definitions)
		var entries: Variant = health[id]
		if not entries is Array or entries.size() != members.size():
			return {}
		var records: Array[Dictionary] = []
		var living := false
		for index in range(members.size()):
			var entry: Variant = entries[index]
			var member := members[index]
			if not entry is Dictionary or entry.get("monster_id") != member.monster_id or not _is_integer(entry.get("hp")) or entry["hp"] < 0 or entry["hp"] > maxi(member.max_health, int(MonsterVariantFactory.bounds(member).max_health)):
				return {}
			var hp := int(entry["hp"])
			living = living or hp > 0
			records.append({"monster_id": member.monster_id, "hp": hp})
		if not living:
			return {}
		normalized_health[id] = records
	for id in defeated:
		if not normalized.has(id) or not removed.has(id) or not _valid_cell(defeated[id], map_ref):
			return {}
		var cell := _cell(defeated[id])
		normalized_defeated[id] = [cell.x, cell.y]
	for id in normalized:
		if removed.has(id) and not normalized_defeated.has(id):
			if require_state:
				return {}
			normalized_defeated[id] = [normalized[id]["x"], normalized[id]["y"]]
	var result := {"initialized": true, "instances": normalized, "health": normalized_health, "defeated_cells": normalized_defeated}
	if raw.has("seed"):
		result["seed"] = raw["seed"]
		result["algorithm_version"] = int(raw["algorithm_version"])
	return result


static func _valid_monster_movement(records: Dictionary, map_ref: DungeonMap, removed: Dictionary, population: Dictionary = {}) -> bool:
	var occupied: Dictionary = {}
	var reserved: Dictionary = {}
	var expected: int = 0
	var entities: Array = map_ref.entities.duplicate()
	entities.append_array(population.values())
	for entity in entities:
		if entity.get("type") != "monster" or removed.has(str(entity["id"])):
			continue
		expected += 1
		var id := str(entity["id"])
		var data: Variant = records.get(id)
		if not data is Dictionary:
			return false
		for key in ["spawn", "cell", "target"]:
			if not _valid_cell(data.get(key), map_ref):
				return false
		var spawn := Vector2i(int(entity["x"]), int(entity["y"]))
		var cell := _cell(data["cell"])
		var target := _cell(data["target"])
		if _cell(data["spawn"]) != spawn or occupied.has(cell):
			return false
		occupied[cell] = id
		for key in ["pause_remaining", "step_remaining", "step_duration"]:
			if not _finite_number(data.get(key)):
				return false
		var pause := float(data["pause_remaining"])
		var remaining := float(data["step_remaining"])
		var duration := float(data["step_duration"])
		if pause < -1.0 or remaining < 0.0 or duration < 0.0 or remaining > duration:
			return false
		var profile := MonsterGroupMovement.for_entity(entity, map_ref)
		var state := MonsterMovementState.new(map_ref.map_id, id, spawn)
		state.current_cell = cell
		if profile.radius == 0 and (cell != spawn or target != cell):
			return false
		if not profile.ethereal and (state.distance_from_spawn(cell) > profile.radius or map_ref.get_terrain(cell.x, cell.y) != "floor"):
			return false
		if cell != spawn and map_ref.is_monster_wander_forbidden(cell):
			return false
		if target == cell:
			if remaining != 0.0:
				return false
		else:
			if remaining <= 0.0 or not state.can_step_to(map_ref, profile.radius, target, profile.ethereal) or reserved.has(target):
				return false
			reserved[target] = id
	for cell in reserved:
		if occupied.has(cell):
			return false
	return expected == records.size()


static func valid_monster_random(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	for key in ["seed", "state"]:
		if not valid_random_integer(data.get(key)):
			return false
	return true


static func valid_random_integer(value: Variant) -> bool:
	return valid_integer_text(value)


static func valid_integer_text(value: Variant) -> bool:
	if not value is String or not value.is_valid_int():
		return false
	var digits: String = value.trim_prefix("-")
	var limit := "9223372036854775808" if value.begins_with("-") else "9223372036854775807"
	return digits.length() <= limit.length() and (digits.length() < limit.length() or digits <= limit) and str(int(value)) == value


static func _is_integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and float(value) == float(int(value))
