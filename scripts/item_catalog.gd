class_name ItemCatalog
extends RefCounted

const ITEM_DIRECTORY: String = "res://items"
const LOOT_TABLE: WeightedLootTable = preload("res://data/default_loot.tres")
const LEGACY_IDS := {"key_yellow": "key"}
const RETIRED_ARMAMENT_IDS := ["battle_axe", "burolom_drill", "dagger", "flail", "greatsword", "halberd", "hatchet", "heraldic_shield", "mace", "pickaxe", "shield", "spear", "spiked_shield", "sword", "tower_shield", "warhammer", "wooden_shield"]
const RETIRED_ITEM_IDS := RETIRED_ARMAMENT_IDS + ["leather_cap"]
const LEGACY_UNLISTED_EQUIPMENT_IDS := ["leather_armor", "leather_boots", "leather_gloves", "plain_amulet", "cloth_belt", "copper_ring"]

static var _prepared: bool = false
static var _default_loot_stages: Array[int] = []
static var _default_loot_weights: Dictionary = {}


static func prepare() -> void:
	if _prepared:
		return
	var tier_table := EquipmentStatTierTable.DEFAULT
	var tier_error := tier_table.validation_error() if tier_table != null else "Missing equipment stat tier table"
	if not tier_error.is_empty():
		push_error(tier_error)
	var profile_error := EquipmentProgressionCatalog.validation_error()
	if not profile_error.is_empty():
		push_error(profile_error)
	ResourceCatalog.warm(ITEM_DIRECTORY, true)
	_prepare_default_loot()
	_prepared = true


static func _prepare_default_loot() -> void:
	if not _default_loot_stages.is_empty():
		return
	_default_loot_stages.append(0)
	for minimum_stage in LOOT_TABLE.minimum_item_stage.values():
		var stage: int = maxi(int(minimum_stage), 0)
		if not _default_loot_stages.has(stage):
			_default_loot_stages.append(stage)
	_default_loot_stages.sort()
	for stage in _default_loot_stages:
		_default_loot_weights[stage] = _available_loot_weights(LOOT_TABLE, stage)


static func _available_loot_weights(table: WeightedLootTable, stage: int) -> Dictionary:
	var available: Dictionary = {}
	for item_id in table.weights:
		var item: ItemDefinition = get_item(str(item_id))
		if item != null and item.category != ItemDefinition.Category.QUEST and table.allows(str(item_id), stage):
			available[item_id] = table.weights[item_id]
	return available


static func _prepared_loot_weights(stage: int) -> Dictionary:
	if stage < 0:
		return {}
	_prepare_default_loot()
	var unlocked_stage: int = 0
	for minimum_stage in _default_loot_stages:
		if minimum_stage > stage:
			break
		unlocked_stage = minimum_stage
	return _default_loot_weights[unlocked_stage]


static func all_ids() -> Array[String]:
	return ResourceCatalog.list_ids(ITEM_DIRECTORY, true).filter(func(id: String) -> bool: return not RETIRED_ITEM_IDS.has(id))


static func is_listed(item_id: String) -> bool:
	return not LEGACY_IDS.has(item_id) and item_id not in LEGACY_UNLISTED_EQUIPMENT_IDS and has(item_id)


static func list_ids() -> Array[String]:
	var ids: Array[String] = all_ids()
	for item_id in LEGACY_UNLISTED_EQUIPMENT_IDS:
		ids.erase(item_id)
	return ids


static func has(item_id: String) -> bool:
	return get_item(item_id) != null


static func get_item(item_id: String) -> ItemDefinition:
	if RETIRED_ITEM_IDS.has(item_id):
		return null
	var item := ResourceCatalog.load_by_id(ITEM_DIRECTORY, str(LEGACY_IDS.get(item_id, item_id)), true) as ItemDefinition
	if item != null and item.category == ItemDefinition.Category.EQUIPMENT and (item.equipment_slot == ItemDefinition.EquipmentSlot.NONE or not ItemDefinition.EquipmentSlot.values().has(item.equipment_slot)):
		return null
	if item != null and not item.specialization_groups.is_empty() and not EquipmentSpecialization.RULES.accepts(item):
		return null
	return item


static func quantity_for_entity(entity: Dictionary) -> int:
	var definition: ItemDefinition = get_item(str(entity.get("type", "")))
	if definition == null:
		return 0
	var properties: Dictionary = entity.get("properties", {})
	return maxi(1, int(properties.get("quantity", definition.default_quantity)))


static func possible_loot_ids(stage: int) -> Array[String]:
	var ids: Array[String] = []
	var weights: Dictionary = _prepared_loot_weights(stage)
	for item_id in weights:
		if int(weights[item_id]) > 0:
			ids.append(str(item_id))
	return ids


static func roll_loot(rng: RandomNumberGenerator, table: WeightedLootTable = LOOT_TABLE, stage: int = 0, weight_filter: Callable = Callable()) -> Dictionary:
	if rng == null:
		return {}
	var available: Dictionary = _prepared_loot_weights(stage) if table == LOOT_TABLE else _available_loot_weights(table, stage)
	if weight_filter.is_valid():
		available = weight_filter.call(available)
	var item_id: String = table.draw_id(available, rng)
	if item_id.is_empty():
		return {}
	var definition: ItemDefinition = get_item(item_id)
	var reward: Dictionary = {"item_id": item_id, "quantity": table.quantity(item_id, definition.default_quantity, rng)}
	if definition.category == ItemDefinition.Category.EQUIPMENT and not definition.stackable:
		reward["roll_magic"] = true
	return reward


static func ids_by_category(category: int) -> Array[String]:
	var result: Array[String] = []
	for item_id in list_ids():
		var item: ItemDefinition = get_item(item_id)
		if item != null and item.category == category:
			result.append(item_id)
	return result


static func consumable_ids() -> Array[String]:
	return ids_by_category(ItemDefinition.Category.CONSUMABLE)


static func equipment_ids() -> Array[String]:
	return ids_by_category(ItemDefinition.Category.EQUIPMENT)
