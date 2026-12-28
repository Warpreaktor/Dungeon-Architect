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
@export var equipment_slot: int = EquipmentSlot.NONE
@export_range(1, 99, 1) var specialization_grade: int = 1
@export var specialization_groups: Array[EquipmentSpecializationGroup] = []
@export var armor_bonus: int = 0
@export var health_bonus: int = 0
@export var strength_bonus: int = 0
@export var agility_bonus: int = 0
@export var perception_bonus: int = 0
@export var dodge_bonus_percent: int = 0
@export var accuracy_bonus_percent: int = 0
@export var poison_resistance_percent: int = 0
@export_range(0, 999, 1) var max_durability: int = 0
@export var durability_profile: ItemDurabilityProfile
@export_range(0, 9999, 1) var healing_amount: int = 0
@export var consumable_effect: ConsumableEffect = ConsumableEffect.NONE
@export_range(0, 9999, 1) var effect_value: int = 0
@export_range(0, 9999, 1) var effect_duration_phases: int = 0


func base_durability() -> int:
	if max_durability > 0 or durability_profile == null:
		return max_durability
	return durability_profile.default_maximum


func stack_limit() -> int:
	return max_stack_size if stackable and category != Category.EQUIPMENT else 1


func effective_consumable_value() -> int:
	return clampi(effect_value, 0, 90) if consumable_effect == ConsumableEffect.RESIST else effect_value


func get_description(instance: ItemInstance = null, rich: bool = false) -> String:
	var values: Dictionary = DescriptionTemplate.numeric_values(self)
	for field in ItemMagicCatalog.EQUIPMENT_FIELDS:
		values[field] = ItemMagicCatalog.effective_value(self, instance, field)
	values["max_durability"] = ItemMagicCatalog.effective_value(self, instance, "max_durability")
	values["duration_phases"] = DescriptionTemplate.phases(effect_duration_phases)
	values["effect_value"] = effective_consumable_value()
	values["vision_cells"] = DescriptionTemplate.quantity(effective_consumable_value(), "клетку", "клетки", "клеток")
	if item_id in LockCatalog.LOCK_IDS:
		values["lock_color"] = LockCatalog.label(item_id)
	var result: String = DescriptionTemplate.render(description, values)
	if rich:
		result = DescriptionTemplate.escape_bbcode(result)
	var equipment_stats: PackedStringArray = DescriptionTemplate.equipment_properties(self, instance, rich)
	if not equipment_stats.is_empty():
		result += "\n" + "\n".join(equipment_stats)
	if instance != null:
		var affixes: PackedStringArray = ItemMagicCatalog.affix_lines(instance)
		if not affixes.is_empty():
			var names: String = ", ".join(affixes)
			result += "\n" + (DescriptionTemplate.escape_bbcode(names) if rich else names)
	return result
