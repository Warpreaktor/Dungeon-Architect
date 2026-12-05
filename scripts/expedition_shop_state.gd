class_name ExpeditionShopState
extends RefCounted


static func restore(raw: Variant, seed_value: int) -> Dictionary:
	if not raw is Dictionary or not raw.get("initialized") is bool or not raw.get("stock") is Array or not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or int(raw.seed) != seed_value:
		return {}
	if not ExpeditionState._json_value(raw) or (not raw.initialized and not raw.stock.is_empty()):
		return {}
	var result := {"seed": str(seed_value), "initialized": raw.initialized, "stock": []}
	var seen_offers := {}
	var seen_instances := {}
	for entry in raw.stock:
		if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty() or seen_offers.has(entry.id) or not entry.get("item_id") is String:
			return {}
		var item := ItemCatalog.get_item(entry.item_id)
		if item == null or item.category == ItemDefinition.Category.QUEST or item.item_id == "gold":
			return {}
		for field in ["price", "remaining"]:
			if not ProgressSnapshotCodec._is_integer(entry.get(field)) or entry[field] < 0 or entry[field] > 9007199254740991:
				return {}
		if not entry.get("instances") is Array:
			return {}
		var individual := item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable
		if entry.instances.size() != (int(entry.remaining) if individual else 0):
			return {}
		var instances: Array[Dictionary] = []
		for data in entry.instances:
			var instance := ItemInstance.from_dict(data)
			if instance == null or instance.item_id != item.item_id or seen_instances.has(instance.instance_id):
				return {}
			seen_instances[instance.instance_id] = true
			instances.append(instance.to_dict())
		seen_offers[entry.id] = true
		result.stock.append({"id": entry.id, "item_id": entry.item_id, "price": int(entry.price), "remaining": int(entry.remaining), "instances": instances})
	return result


static func empty(seed_value: int) -> Dictionary:
	return {"seed": str(seed_value), "initialized": false, "stock": []}


static func after_purchase(shop: Dictionary, offer_id: String, quantity: int) -> Dictionary:
	if quantity <= 0 or not shop.get("initialized", false):
		return {}
	var result := shop.duplicate(true)
	for entry: Dictionary in result.stock:
		if entry.id != offer_id:
			continue
		if quantity > entry.remaining:
			return {}
		entry.remaining -= quantity
		if not entry.instances.is_empty():
			entry.instances = entry.instances.slice(quantity)
		return result
	return {}
