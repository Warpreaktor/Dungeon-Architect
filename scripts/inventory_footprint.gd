class_name InventoryFootprint
extends RefCounted

const COLUMNS := 10
const BASE_CELL_COUNT := COLUMNS * 4
const MAX_CELL_COUNT := BASE_CELL_COUNT * 3 * COLUMNS


static func offsets(item: ItemDefinition) -> Array[Vector2i]:
	if item != null and item.category == ItemDefinition.Category.EQUIPMENT:
		match item.equipment_slot:
			ItemDefinition.EquipmentSlot.HEAD:
				return [Vector2i.ZERO, Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
			ItemDefinition.EquipmentSlot.BELT:
				return [Vector2i.ZERO, Vector2i.RIGHT]
			ItemDefinition.EquipmentSlot.GLOVES:
				return [Vector2i.ZERO, Vector2i.DOWN]
			ItemDefinition.EquipmentSlot.BOOTS:
				return [Vector2i.ZERO, Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)]
			ItemDefinition.EquipmentSlot.BODY:
				return [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2), Vector2i(1, 2)]
	return [Vector2i.ZERO]


static func coordinate(index: int) -> Vector2i:
	return Vector2i(index % COLUMNS, floori(float(index) / COLUMNS))


static func indices(item: ItemDefinition, anchor: int, count: int) -> Array[int]:
	var result: Array[int] = []
	if anchor < 0 or anchor >= count:
		return result
	for offset in offsets(item):
		var cell := coordinate(anchor) + offset
		var index := cell.y * COLUMNS + cell.x
		if cell.x < 0 or cell.x >= COLUMNS or cell.y < 0 or index >= count:
			return []
		result.append(index)
	return result


static func occupancy(bag: Array[String]) -> Array[int]:
	var owners: Array[int] = []
	owners.resize(bag.size())
	owners.fill(-1)
	for anchor in bag.size():
		if bag[anchor].is_empty():
			continue
		var cells := indices(ItemCatalog.get_item(bag[anchor]), anchor, bag.size())
		if cells.is_empty():
			return []
		for cell in cells:
			if owners[cell] != -1:
				return []
			owners[cell] = anchor
	return owners


static func fits(owners: Array[int], item: ItemDefinition, anchor: int) -> bool:
	var cells := indices(item, anchor, owners.size())
	if cells.is_empty():
		return false
	for cell in cells:
		if owners[cell] >= 0:
			return false
	return true


static func first_fit(bag: Array[String], item: ItemDefinition) -> int:
	var owners := occupancy(bag)
	for anchor in owners.size():
		if fits(owners, item, anchor):
			return anchor
	return -1


static func migrate(bag: Array[String], quantities: Array[int], ids: Array[String]) -> Dictionary:
	var result: Array[String] = []
	var counts: Array[int] = []
	var instances: Array[String] = []
	result.resize(BASE_CELL_COUNT)
	counts.resize(BASE_CELL_COUNT)
	instances.resize(BASE_CELL_COUNT)
	result.fill("")
	counts.fill(0)
	instances.fill("")
	var anchors: Array[int] = []
	for index in bag.size():
		if not bag[index].is_empty():
			anchors.append(index)
	anchors.sort_custom(func(a: int, b: int) -> bool:
		var area_a := offsets(ItemCatalog.get_item(bag[a])).size()
		var area_b := offsets(ItemCatalog.get_item(bag[b])).size()
		return area_a > area_b if area_a != area_b else a < b)
	for index in anchors:
		var item := ItemCatalog.get_item(bag[index])
		var target := first_fit(result, item)
		while target < 0:
			result.resize(result.size() + COLUMNS)
			counts.resize(result.size())
			instances.resize(result.size())
			target = first_fit(result, item)
		result[target] = bag[index]
		counts[target] = quantities[index]
		instances[target] = ids[index] if index < ids.size() else ""
	return {"bag": result, "quantities": counts, "ids": instances}
