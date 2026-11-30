class_name DungeonTreasureCatalog
extends RefCounted

const DIRECTORY := "res://data/dungeon_treasure"
const DEFAULT_PROFILE_ID := "stashes"


static func list_ids() -> Array[String]:
	var ids: Array[String] = []
	for profile_id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(profile_id) != null:
			ids.append(profile_id)
	ids.sort_custom(_profile_precedes)
	return ids


static func definition(profile_id: String) -> DungeonTreasureProfile:
	var profile := ResourceCatalog.load_by_id(DIRECTORY, profile_id) as DungeonTreasureProfile
	return profile if profile != null and profile.profile_id == profile_id and profile.validation_error().is_empty() else null


static func _profile_precedes(left: String, right: String) -> bool:
	var left_profile := definition(left)
	var right_profile := definition(right)
	return left < right if left_profile.sort_order == right_profile.sort_order else left_profile.sort_order < right_profile.sort_order


static func category_id(category: int) -> String:
	if category == ItemDefinition.Category.QUEST or not ItemDefinition.Category.values().has(category):
		return ""
	return str(ItemDefinition.Category.find_key(category)).to_lower()


static func category_ids() -> Array[String]:
	var ids: Array[String] = []
	for category in ItemDefinition.Category.values():
		var id := category_id(category)
		if not id.is_empty():
			ids.append(id)
	return ids


static func equipment_slot_id(slot: int) -> String:
	if slot == ItemDefinition.EquipmentSlot.NONE or not ItemDefinition.EquipmentSlot.values().has(slot):
		return ""
	return str(ItemDefinition.EquipmentSlot.find_key(slot)).to_lower()


static func equipment_slot_ids() -> Array[String]:
	var ids: Array[String] = []
	for slot in ItemDefinition.EquipmentSlot.values():
		var id := equipment_slot_id(slot)
		if not id.is_empty():
			ids.append(id)
	return ids


static func is_eligible_item(item: ItemDefinition) -> bool:
	return item != null and ItemCatalog.is_listed(item.item_id) and not category_id(item.category).is_empty()


static func eligible_items() -> Dictionary:
	var items := {}
	for item_id in ItemCatalog.list_ids():
		var item := ItemCatalog.get_item(item_id)
		if is_eligible_item(item) and item.item_id == item_id:
			items[item_id] = item
	return items
