class_name EquipmentSlotRules
extends RefCounted

const SLOT_IDS: Array[String] = EquipmentSlotIds.SLOT_IDS
const ARMOR_WEAR_SLOT_IDS: Array[String] = EquipmentSlotIds.ARMOR_WEAR_SLOT_IDS
const LABELS: Dictionary = {
	"head": "Голова", "neck": "Шея", "body": "Броня",
	"ring_left": "Кольцо", "ring_right": "Кольцо",
	"belt": "Пояс", "gloves": "Перчатки", "boots": "Обувь"
}
const SYMBOLS: Dictionary = {
	"head": "♜", "neck": "◇", "body": "▣",
	"ring_left": "◯", "ring_right": "◯", "belt": "▰", "gloves": "✥", "boots": "⌑"
}

static func is_slot(slot_id: Variant) -> bool:
	return typeof(slot_id) in [TYPE_STRING, TYPE_STRING_NAME] and SLOT_IDS.has(str(slot_id))


static func equipped_item_id(hero: Variant, slot_id: String) -> String:
	if hero == null or not is_slot(slot_id):
		return ""
	return str(hero.equipped_accessories.get(slot_id, ""))


static func equipped_instance_id(hero: Variant, slot_id: String) -> String:
	if hero == null or not is_slot(slot_id):
		return ""
	return str(hero.equipped_instance_ids.get(slot_id, ""))


static func accepts(slot_id: String, item: ItemDefinition) -> bool:
	if not is_slot(slot_id) or item == null or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable:
		return false
	match slot_id:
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
