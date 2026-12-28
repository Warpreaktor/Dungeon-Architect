class_name ItemInstance
extends RefCounted

enum Rarity { COMMON, MAGIC, RARE, UNIQUE }

const DURABILITY_BALANCE_VERSION: int = 1
const LEGACY_JEWELRY_AFFIX_IDS: Array[String] = [
	"vigor", "might", "swiftness", "insight", "keen", "evasion", "venom_ward"
]

var instance_id: String = ""
var item_id: String = ""
var durability: int = 0
var durability_limit: int = -1
var rarity: int = Rarity.COMMON
var quality_id: String = ""
var affix_ids: Array[String] = []
var modifiers: Dictionary = {}
var unique_id: String = ""
var specialization_values: Dictionary[String, int] = {}
var specialization_initialized: bool = false
var migrated_affix_fields: Array[String] = []


static func create(id: String, definition: ItemDefinition, current_durability: int = -1, generate_specialization: bool = true, specialization_seed: int = 0) -> ItemInstance:
	if id.is_empty() or definition == null or definition.category != ItemDefinition.Category.EQUIPMENT or definition.stackable:
		return null
	var result := ItemInstance.new()
	result.instance_id = id
	result.item_id = definition.item_id
	result.quality_id = ItemMagicCatalog.RULES.default_quality_id
	if generate_specialization and not definition.specialization_groups.is_empty():
		result.specialization_values = EquipmentSpecialization.roll(definition, id, specialization_seed)
		result.specialization_initialized = true
	ItemDurabilityService.initialize(result, definition, current_durability)
	return result


func stat(field: String) -> int:
	return ItemMagicCatalog.effective_value(ItemCatalog.get_item(item_id), self, field)


func display_name() -> String:
	return ItemMagicCatalog.display_name(ItemCatalog.get_item(item_id), self)


func to_dict() -> Dictionary:
	var data := {"instance_id": instance_id, "item_id": item_id, "durability": durability, "durability_limit": durability_limit,
		"durability_balance_version": DURABILITY_BALANCE_VERSION, "rarity": int(rarity), "quality_id": quality_id, "affix_ids": affix_ids.duplicate(),
		"modifiers": modifiers.duplicate(true), "unique_id": unique_id}
	if specialization_initialized:
		data["specialization"] = specialization_values.duplicate()
	return data


static func from_dict(data: Variant) -> ItemInstance:
	if not (data is Dictionary):
		return null
	if data.has("durability_balance_version") and (not _is_integer(data.durability_balance_version) or int(data.durability_balance_version) not in [0, DURABILITY_BALANCE_VERSION]):
		return null
	if typeof(data.get("instance_id")) != TYPE_STRING or typeof(data.get("item_id")) != TYPE_STRING:
		return null
	var item: ItemDefinition = ItemCatalog.get_item(str(data["item_id"]))
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable:
		return null
	if not _is_integer(data.get("durability")) or not _is_integer(data.get("rarity")):
		return null
	var kind: int = int(data["rarity"])
	if kind < Rarity.COMMON or kind > Rarity.UNIQUE or not (data.get("modifiers") is Dictionary):
		return null
	if typeof(data.get("unique_id")) != TYPE_STRING:
		return null
	var durability_value: int = int(data["durability"])
	if durability_value < 0 or durability_value > 100000000:
		return null
	var result: ItemInstance = create(str(data["instance_id"]), item, durability_value, not data.has("specialization"))
	if result == null:
		return null
	if data.has("specialization"):
		if not data.specialization is Dictionary:
			return null
		for field in data.specialization:
			if not field is String or not _is_integer(data.specialization[field]) or int(data.specialization[field]) <= 0:
				return null
		result.specialization_values = EquipmentSpecialization.restored_values(item, data.specialization)
		result.specialization_initialized = true
	var saved_quality: Variant = data.get("quality_id", ItemMagicCatalog.RULES.default_quality_id)
	if typeof(saved_quality) != TYPE_STRING or ItemMagicCatalog.quality(saved_quality) == null or not ItemMagicCatalog.quality(saved_quality).accepts(item):
		return null
	result.quality_id = saved_quality
	var saved_affixes: Variant = data.get("affix_ids", [])
	if not (saved_affixes is Array):
		return null
	var retired_affixes: Array[String] = []
	for saved_id in saved_affixes:
		if typeof(saved_id) != TYPE_STRING or ItemMagicCatalog.affix(saved_id) == null or result.affix_ids.has(saved_id):
			return null
		var definition: ItemAffixDefinition = ItemMagicCatalog.affix(saved_id)
		var retired_health_affix: bool = item.equipment_slot == ItemDefinition.EquipmentSlot.HEAD and definition.stat_id == "health_bonus"
		var retired_jewelry_affix: bool = item.equipment_slot in [ItemDefinition.EquipmentSlot.RING, ItemDefinition.EquipmentSlot.NECK] and saved_id in LEGACY_JEWELRY_AFFIX_IDS and not definition.accepts(item)
		if (not definition.accepts(item) and not retired_health_affix and not retired_jewelry_affix) or not ItemMagicCatalog.modifier_is_valid(item, definition.stat_id):
			return null
		if retired_health_affix or retired_jewelry_affix:
			retired_affixes.append(saved_id)
		result.affix_ids.append(saved_id)
	result.rarity = kind
	result.unique_id = str(data["unique_id"])
	for key in data["modifiers"]:
		if typeof(key) != TYPE_STRING or str(key).is_empty():
			return null
		if typeof(data["modifiers"][key]) not in [TYPE_INT, TYPE_FLOAT]:
			return null
		result.modifiers[key] = data["modifiers"][key]
	if not result.affix_ids.is_empty():
		var rarity_definition: ItemRarityDefinition = ItemMagicCatalog.rarity(result.rarity)
		if rarity_definition == null or not rarity_definition.accepts(item) or result.affix_ids.size() < rarity_definition.minimum_affixes or result.affix_ids.size() > rarity_definition.maximum_affixes:
			return null
		var allowed: Dictionary = {}
		for affix_id in result.affix_ids:
			var affix_definition: ItemAffixDefinition = ItemMagicCatalog.affix(affix_id)
			var key: String = affix_definition.stat_id
			var bounds: Vector2i = allowed.get(key, Vector2i.ZERO)
			allowed[key] = bounds + Vector2i(mini(affix_definition.minimum_value, affix_definition.maximum_value), maxi(affix_definition.minimum_value, affix_definition.maximum_value))
		if allowed.size() != result.modifiers.size():
			return null
		for key in allowed:
			if not result.modifiers.has(key) or float(result.modifiers[key]) != float(int(result.modifiers[key])):
				return null
			var value: int = int(result.modifiers[key])
			var bounds: Vector2i = allowed[key]
			if value < bounds.x or value > bounds.y:
				return null
			result.modifiers[key] = value
	if not retired_affixes.is_empty():
		for id in retired_affixes:
			var field := ItemMagicCatalog.affix(id).stat_id
			result.affix_ids.erase(id)
			result.modifiers.erase(field)
			if not result.migrated_affix_fields.has(field):
				result.migrated_affix_fields.append(field)
		while result.rarity > Rarity.COMMON and result.affix_ids.size() < ItemMagicCatalog.rarity(result.rarity).minimum_affixes:
			result.rarity -= 1
	if data.has("durability_limit"):
		if not _is_integer(data["durability_limit"]) or int(data["durability_limit"]) < -1 or int(data["durability_limit"]) > 100000000:
			return null
		result.durability_limit = int(data["durability_limit"])
		if not ItemDurabilityService.tracks(item):
			result.durability_limit = -1
		if int(data.get("durability_balance_version", 0)) < DURABILITY_BALANCE_VERSION:
			durability_value = ItemDurabilityService.migrate_legacy_condition(result, item, durability_value)
		ItemDurabilityService.set_current(result, item, durability_value)
	else:
		ItemDurabilityService.initialize(result, item)
	return result


func configured_copy(options: Dictionary, fresh: bool = false) -> ItemInstance:
	var item := ItemCatalog.get_item(item_id)
	if item == null or not (options.get("affix_ids") is Array) or not (options.get("modifiers") is Dictionary) or not _is_integer(options.get("rarity")):
		return null
	var quality_definition := ItemMagicCatalog.quality(str(options.get("quality_id", "")))
	var rarity_definition := ItemMagicCatalog.rarity(int(options["rarity"]))
	if quality_definition == null or not quality_definition.accepts(item) or rarity_definition == null or not rarity_definition.accepts(item):
		return null
	for affix_id in options["affix_ids"]:
		var definition := ItemMagicCatalog.affix(str(affix_id))
		if definition == null or not definition.accepts(item):
			return null
	var count: int = options["affix_ids"].size()
	if count < rarity_definition.minimum_affixes or count > rarity_definition.maximum_affixes or (count == 0 and not options["modifiers"].is_empty()):
		return null
	var saved := to_dict()
	for field in ["quality_id", "rarity", "affix_ids", "modifiers"]:
		saved[field] = options[field]
	var candidate := from_dict(saved)
	if candidate != null:
		ItemDurabilityService.reconfigure(candidate, item, durability, fresh)
	return candidate


static func _is_integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and float(value) == float(int(value))
