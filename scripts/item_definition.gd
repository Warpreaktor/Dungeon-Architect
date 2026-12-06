class_name ItemDefinition
extends Resource

## Статическое описание предмета; изменяемое количество хранится в игровой сессии.

enum Category { QUEST, CONSUMABLE, CURRENCY, EQUIPMENT }
enum TradeCategory { NONE, WEAPON, SHIELD, ARMOR, ACCESSORY, POTION }
enum EquipmentSlot { NONE, WEAPON, SHIELD, HEAD, BODY, NECK, RING, BELT, GLOVES, BOOTS }
enum WeaponKind { MELEE, RANGED }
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
@export var two_handed: bool = false
## Собственный урон оружия, без скрытой атаки персонажа.
@export_range(0, 999, 1) var weapon_damage: int = 0
@export var weapon_kind: WeaponKind = WeaponKind.MELEE
@export var weapon_type_id: String = ""
@export var weapon_traits: PackedStringArray = []
@export var monster_attack_icon: Texture2D
@export var defense_bonus: int = 0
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

static var _reported_unclassified_weapons: Dictionary = {}


func weapon_compatibility_tags() -> PackedStringArray:
	if equipment_slot != EquipmentSlot.WEAPON:
		return PackedStringArray()
	if weapon_type_id.strip_edges().is_empty():
		var diagnostic_id: String = item_id if not item_id.is_empty() else resource_path
		if diagnostic_id.is_empty():
			diagnostic_id = "<без ID>"
		if not _reported_unclassified_weapons.has(diagnostic_id):
			_reported_unclassified_weapons[diagnostic_id] = true
			push_warning("Оружие без категории: %s. Требования по признакам оружия недоступны." % diagnostic_id)
		return PackedStringArray()
	var tags := PackedStringArray(["two_handed" if two_handed else "one_handed",
		"ranged" if weapon_kind == WeaponKind.RANGED else "melee"])
	for extra_tag in weapon_traits:
		if not extra_tag.is_empty() and extra_tag not in ["one_handed", "two_handed", "melee", "ranged"] and not tags.has(extra_tag):
			tags.append(extra_tag)
	return tags


func has_weapon_tags(required_tags: PackedStringArray) -> bool:
	var tags := weapon_compatibility_tags()
	if tags.is_empty():
		return false
	for tag in required_tags:
		if not tags.has(tag):
			return false
	return true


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
	if instance != null:
		for field in ItemMagicCatalog.MODIFIER_FIELDS:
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
