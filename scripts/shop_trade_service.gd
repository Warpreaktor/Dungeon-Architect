class_name ShopTradeService
extends RefCounted


static func _shop(session: GameSession) -> Dictionary:
	if session == null or session.expedition == null or session.expedition.stage != ExpeditionState.PREPARATION or session.expedition.needs_difficulty() or session.map_data != null or session.hero == null or session.is_party_defeated():
		return {}
	var shop := session.expedition.shop_snapshot()
	return shop if shop.initialized else {}


static func buy_quote(session: GameSession, section: String, offer_id: String) -> Dictionary:
	var shop := _shop(session)
	if shop.is_empty() or section not in ["stock", "buyback"]:
		return {}
	for offer: Dictionary in shop[section]:
		if offer.id != offer_id:
			continue
		var item := ItemCatalog.get_item(offer.item_id)
		var reason := ""
		if not ItemPriceService.is_tradeable(item):
			reason = "Предмет недоступен для торговли"
		elif offer.remaining <= 0:
			reason = "Нет в наличии"
		elif offer.price <= 0:
			reason = "Предмет недоступен для торговли"
		elif not ExpeditionShopState._can_advance(shop):
			reason = "Торговля недоступна"
		elif not offer.instances.is_empty() and session.item_instance(str(offer.instances[0].instance_id)) != null:
			reason = "Предмет уже принадлежит отряду"
		elif session.gold < offer.price:
			reason = "Недостаточно золота. Не хватает %d монет" % (offer.price - session.gold)
		elif GameSession._stack_capacity(session.inventory_slot_ids(), session._bag_quantities, item) <= 0:
			reason = "Нет места в сумке"
		var instance: Dictionary = offer.instances[0] if not offer.instances.is_empty() else {}
		return {"available": reason.is_empty(), "reason": reason, "section": section, "offer_id": offer_id,
			"item_id": offer.item_id, "price": offer.price, "remaining": offer.remaining, "instance": instance,
			"revision": session.expedition.revision, "shop_seed": shop.seed, "trade_revision": int(shop.get("trade_revision", 0))}
	return {}


static func sell_quote(session: GameSession, kind: String, slot: Variant) -> Dictionary:
	var shop := _shop(session)
	if shop.is_empty():
		return {}
	var member := session._inventory_equipment_member()
	var item_id := ""
	var quantity := 1
	var instance: ItemInstance
	if kind == "bag" and typeof(slot) == TYPE_INT and int(slot) >= 0 and int(slot) < session.inventory_slot_ids().size():
		item_id = session.inventory_slot_ids()[int(slot)]
		quantity = session.inventory_slot_quantity(int(slot))
		instance = session.item_instance(session.inventory_instance_id(int(slot)))
	elif kind == "equipment" and member != null and EquipmentSlotRules.SLOT_IDS.has(str(slot)):
		item_id = session.equipment_item_id(str(slot))
		instance = session.item_instance(session.equipment_instance_id(str(slot)))
	else:
		return {}
	var item := ItemCatalog.get_item(item_id)
	if item == null or quantity <= 0:
		return {}
	var result := {"available": false, "reason": "Предмет недоступен для торговли", "kind": kind, "slot": slot,
		"item_id": item_id, "quantity": quantity, "instance": instance.to_dict() if instance != null else {},
		"member_id": member.instance_id if member != null else "", "revision": session.expedition.revision, "shop_seed": shop.seed, "trade_revision": int(shop.get("trade_revision", 0))}
	if not ExpeditionShopState._can_advance(shop) or int(session.carried_items.get(item_id, 0)) < 1:
		return result
	if item.category == ItemDefinition.Category.EQUIPMENT and (instance == null or instance.item_id != item_id or quantity != 1):
		return result
	if kind == "equipment":
		var layout := session._equipment_snapshot(member)
		layout[str(slot)] = ""
		if not session._can_equip_layout(layout):
			return result
	var context := TradePriceContext.from_snapshot(shop.price_context)
	if context == null:
		return result
	var price := ItemPriceService.quote(item, instance, 1, context)
	if not price.valid:
		return result
	result["price"] = price.unit_sell_price
	result["buyback_price"] = maxi(price.unit_buy_price, price.unit_sell_price)
	if session.gold > ItemPriceService.MAX_AMOUNT - price.unit_sell_price:
		result.reason = "Кошелёк переполнен"
		return result
	result.available = true
	result.reason = ""
	return result


static func buy(session: GameSession, expected: Dictionary, target_index: int = -1) -> bool:
	var quote := buy_quote(session, str(expected.get("section", "")), str(expected.get("offer_id", "")))
	if quote.is_empty() or not quote.available or quote != expected or target_index < -1 or not ExpeditionFlow._shop_disjoint(session, session.expedition.shop_snapshot()):
		return false
	var item := ItemCatalog.get_item(quote.item_id)
	var shop := ExpeditionShopState.after_purchase(session.expedition.shop_snapshot(), quote.offer_id, 1, quote.section == "buyback")
	if shop.is_empty():
		return false
	var bag := session.inventory_slot_ids()
	var quantities := session._bag_quantities.duplicate()
	var ids := session._bag_instance_ids.duplicate()
	var instance: ItemInstance
	if not quote.instance.is_empty():
		instance = ItemInstance.from_dict(quote.instance)
		if instance == null or session.item_instance(instance.instance_id) != null:
			return false
		var index := target_index if target_index >= 0 else bag.find("")
		if index < 0 or index >= bag.size() or not bag[index].is_empty():
			return false
		bag[index] = item.item_id
		quantities[index] = 1
		ids[index] = instance.instance_id
	elif target_index >= 0:
		if target_index >= bag.size() or (not bag[target_index].is_empty() and (bag[target_index] != item.item_id or not item.stackable or quantities[target_index] >= item.stack_limit())):
			return false
		bag[target_index] = item.item_id
		quantities[target_index] += 1
	elif GameSession._fill_stack_slots(bag, quantities, item, 1) != 1:
		return false
	session._inventory_order = bag
	session._bag_quantities = quantities
	session._bag_instance_ids = ids
	if instance != null:
		session._item_instances[instance.instance_id] = instance
		if session._is_shield(instance.item_id):
			session._refresh_inventory_equipment(session.hero)
	session._update_carried_count(item.item_id, 1)
	session.gold -= int(quote.price)
	session.expedition._shop = shop
	session.checkpoint()
	return true


static func sell(session: GameSession, expected: Dictionary) -> bool:
	var quote := sell_quote(session, str(expected.get("kind", "")), expected.get("slot"))
	if quote.is_empty() or not quote.available or quote != expected or not ExpeditionFlow._shop_disjoint(session, session.expedition.shop_snapshot()):
		return false
	var shop := session.expedition.shop_snapshot()
	var prefix := "sale_%s_" % shop.seed
	var serial := int(shop.get("trade_revision", 0))
	var used := {}
	for section in ["stock", "buyback"]:
		for entry: Dictionary in shop[section]:
			used[entry.id] = true
	while used.has(prefix + str(serial)):
		serial += 1
	var instances: Array = [] if quote.instance.is_empty() else [quote.instance]
	var next_shop := ExpeditionShopState.with_buyback_offer(shop, {"id": prefix + str(serial), "item_id": quote.item_id,
		"price": quote.buyback_price, "sold_unit_price": quote.price, "remaining": 1, "instances": instances})
	if next_shop.is_empty():
		return false
	if quote.kind == "bag":
		if not session._remove_carried_item(quote.item_id, 1, int(quote.slot)):
			return false
	else:
		var member := session._inventory_equipment_member()
		var equipped := session._equipment_snapshot(member)
		var id := session.equipment_instance_id(str(quote.slot), member)
		equipped[str(quote.slot)] = ""
		member.equipped_instance_ids.erase(str(quote.slot))
		session._item_instances.erase(id)
		session._apply_equipment_snapshot(member, equipped)
		session._update_carried_count(quote.item_id, -1)
		session._refresh_inventory_equipment(member)
	session.gold += int(quote.price)
	session.expedition._shop = next_shop
	session.checkpoint()
	return true
