class_name ExpeditionShopState
extends RefCounted


static func restore(raw: Variant, seed_value: int) -> Dictionary:
	if not raw is Dictionary or not raw.get("initialized") is bool or not raw.get("stock") is Array or not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or int(raw.seed) != seed_value:
		return {}
	var buyback: Variant = raw.get("buyback", [])
	if not buyback is Array or not ExpeditionState._json_value(raw) or (not raw.initialized and (not raw.stock.is_empty() or not buyback.is_empty())):
		return {}
	var context := TradePriceContext.from_snapshot(raw.get("price_context", TradePriceContext.new().to_snapshot()))
	if context == null:
		return {}
	var result := {"seed": str(seed_value), "initialized": raw.initialized, "stock": [], "buyback": [], "price_context": context.to_snapshot()}
	var seen_offers := {}
	var seen_instances := {}
	for section in ["stock", "buyback"]:
		for entry in raw.get(section, []):
			var decoded := _restore_entry(entry, section == "buyback", seen_offers, seen_instances)
			if decoded.is_empty():
				return {}
			result[section].append(decoded)
	return result


static func _restore_entry(entry: Variant, is_buyback: bool, seen_offers: Dictionary, seen_instances: Dictionary) -> Dictionary:
	if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty() or seen_offers.has(entry.id) or not entry.get("item_id") is String:
		return {}
	var item := ItemCatalog.get_item(entry.item_id)
	if item == null or item.category == ItemDefinition.Category.QUEST or item.item_id == "gold":
		return {}
	for field in ["price", "remaining"]:
		if not ProgressSnapshotCodec._is_integer(entry.get(field)) or entry[field] < 0 or entry[field] > ItemPriceService.MAX_AMOUNT:
			return {}
	if not entry.get("instances") is Array:
		return {}
	if is_buyback and (not ProgressSnapshotCodec._is_integer(entry.get("sold_unit_price")) or entry.sold_unit_price < 0 or entry.sold_unit_price > entry.price or entry.remaining <= 0 or entry.price <= 0):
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
	var result := {"id": entry.id, "item_id": entry.item_id, "price": int(entry.price), "remaining": int(entry.remaining), "instances": instances}
	if is_buyback:
		result["sold_unit_price"] = int(entry.sold_unit_price)
	return result


static func empty(seed_value: int) -> Dictionary:
	return {"seed": str(seed_value), "initialized": false, "stock": [], "buyback": [], "price_context": TradePriceContext.new().to_snapshot()}


static func after_purchase(shop: Dictionary, offer_id: String, quantity: int, from_buyback: bool = false) -> Dictionary:
	if quantity <= 0 or not shop.get("initialized", false):
		return {}
	var result := shop.duplicate(true)
	var entries: Array = result.get("buyback" if from_buyback else "stock", [])
	for index in range(entries.size()):
		var entry: Dictionary = entries[index]
		if entry.id != offer_id:
			continue
		if quantity > entry.remaining:
			return {}
		entry.remaining -= quantity
		if not entry.instances.is_empty():
			entry.instances = entry.instances.slice(quantity)
		if from_buyback and entry.remaining == 0:
			entries.remove_at(index)
		return result
	return {}


static func with_buyback_offer(shop: Dictionary, entry: Dictionary) -> Dictionary:
	if not shop.get("initialized", false):
		return {}
	var result := shop.duplicate(true)
	if not result.has("buyback"):
		result["buyback"] = []
	result.buyback.append(entry.duplicate(true))
	return restore(result, int(result.seed))
