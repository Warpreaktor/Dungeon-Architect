class_name ItemDefinition
extends Resource

## Статическое описание предмета; изменяемое количество хранится в игровой сессии.

enum Category { QUEST, CONSUMABLE, CURRENCY, EQUIPMENT }
enum TradeCategory { NONE = 0, ARMOR = 3, ACCESSORY = 4, POTION = 5 }
enum EquipmentSlot { NONE = 0, HEAD = 3, BODY = 4, NECK = 5, RING = 6, BELT = 7, GLOVES = 8, BOOTS = 9 }
enum ConsumableEffect { NONE, HEAL, ATTACK, RESIST, VISION, ENERGY }

@export var item_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var category: Category = Category.QUEST
@export_group("Торговля")
@export var trade_category: TradeCategory = TradeCategory.NONE
@export_range(0, 1000000, 1, "or_greater") var base_price: int = 0
@export_group("")
@export_range(1, 9999, 1) var default_quantity: int = 1
@export var stackable: bool = true
@export_range(1, 9999, 1) var max_stack_size: int = 10
@export var progression_profile: EquipmentProgressionProfile
@export_range(1, 1000000, 1, "or_greater") var item_tier: int = 1
@export_range(0, 9999, 1) var healing_amount: int = 0
@export var consumable_effect: ConsumableEffect = ConsumableEffect.NONE
@export_range(0, 9999, 1) var effect_value: int = 0
@export_range(0, 9999, 1) var effect_duration_phases: int = 0

var equipment_slot: int:
	get:
		return progression_profile.equipment_slot if category == Category.EQUIPMENT and progression_profile != null else EquipmentSlot.NONE


func validation_error() -> String:
	if category != Category.EQUIPMENT:
		return "Equipment profile requires equipment category" if progression_profile != null else ""
	if item_tier < 1 or progression_profile == null or stackable:
		return "Invalid equipment progression profile or tier: %s" % item_id
	return progression_profile.validation_error()


func base_stat_value(field: String) -> int:
	if category != Category.EQUIPMENT or progression_profile == null:
		return 0
	return progression_profile.base_value(field, item_tier)


func specialization_chance() -> int:
	if category != Category.EQUIPMENT or progression_profile == null:
		return 0
	return progression_profile.specialization_chance(item_tier)


func specialization_options() -> Array[Dictionary]:
	if category != Category.EQUIPMENT or progression_profile == null:
		return []
	return progression_profile.specialization_options(item_tier)


func stack_limit() -> int:
	return max_stack_size if stackable and category != Category.EQUIPMENT else 1


func effective_consumable_value() -> int:
	return clampi(effect_value, 0, 90) if consumable_effect == ConsumableEffect.RESIST else effect_value


func get_description(instance: ItemInstance = null, rich: bool = false) -> String:
	var values: Dictionary = DescriptionTemplate.numeric_values(self)
	var stats := ItemMagicCatalog.stat_breakdown(self, instance)
	for field in ItemMagicCatalog.EQUIPMENT_FIELDS:
		values[field] = int(stats.get(field, {}).get("total", 0))
	values["duration_phases"] = DescriptionTemplate.phases(effect_duration_phases)
	values["effect_value"] = effective_consumable_value()
	values["vision_cells"] = DescriptionTemplate.quantity(effective_consumable_value(), "клетку", "клетки", "клеток")
	if item_id in LockCatalog.LOCK_IDS:
		values["lock_color"] = LockCatalog.label(item_id)
	var result: String = DescriptionTemplate.render(description, values)
	if rich:
		result = DescriptionTemplate.escape_bbcode(result)
	var equipment_stats: PackedStringArray = DescriptionTemplate.format_equipment_properties(stats, rich)
	if not equipment_stats.is_empty():
		result += "\n" + "\n".join(equipment_stats)
	if instance != null:
		var affixes: PackedStringArray = ItemMagicCatalog.affix_lines(instance)
		if not affixes.is_empty():
			var names: String = ", ".join(affixes)
			result += "\n" + (DescriptionTemplate.escape_bbcode(names) if rich else names)
	return result
