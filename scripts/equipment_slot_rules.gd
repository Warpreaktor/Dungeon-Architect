class_name EquipmentSlotRules
extends RefCounted

const SLOT_IDS: Array[String] = EquipmentSlotIds.SLOT_IDS
const ARMOR_WEAR_SLOT_IDS: Array[String] = EquipmentSlotIds.ARMOR_WEAR_SLOT_IDS
const LABELS: Dictionary = {
	"head": "Голова", "neck": "Шея", "body": "Броня", "main_hand": "Личное вооружение",
	"off_hand": "Левая рука", "ring_left": "Кольцо", "ring_right": "Кольцо",
	"belt": "Пояс", "gloves": "Перчатки", "boots": "Обувь"
}
const SYMBOLS: Dictionary = {
	"head": "♜", "neck": "◇", "body": "▣", "main_hand": "⚔", "off_hand": "⬡",
	"ring_left": "◯", "ring_right": "◯", "belt": "▰", "gloves": "✥", "boots": "⌑"
}

static func equipped_item_id(hero: Variant, slot_id: String) -> String:
	if hero == null:
		return ""
	match slot_id:
		"main_hand":
			return str(hero.equipped_weapon_id)
		"off_hand":
			return str(hero.equipped_shield_id)
		_:
			return str(hero.equipped_accessories.get(slot_id, ""))


static func accepts(slot_id: String, item: ItemDefinition) -> bool:
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
		return false
	match slot_id:
		"main_hand":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.WEAPON
		"off_hand":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.SHIELD
		"head":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.HEAD
		"body":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.BODY
		"neck":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.NECK
		"ring_left", "ring_right":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.RING
		"belt":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.BELT
		"gloves":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.GLOVES
		"boots":
			return item.equipment_slot == ItemDefinition.EquipmentSlot.BOOTS
	return false


static func matching_slots(item: ItemDefinition) -> Array[String]:
	var result: Array[String] = []
	for slot_id in SLOT_IDS:
		if accepts(slot_id, item):
			result.append(slot_id)
	return result
