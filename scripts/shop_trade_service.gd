class_name ShopTradeService
extends RefCounted

static var _campaign_profile: AdventureProfile


static func _shop(session: GameSession) -> Dictionary:
	if session == null or session.hero == null or session.is_party_defeated():
		return {}
	if session.expedition == null:
		return session._merchant_shop.duplicate(true) if session.merchant_shop_open and session.pending_interaction == null and not session._merchant_at_player().is_empty() else {}
	if session.expedition.stage != ExpeditionState.PREPARATION or session.expedition.departure_confirmed or session.expedition.needs_difficulty() or session.map_data != null:
		return {}
	var shop := session.expedition.shop_snapshot()
	return shop if shop.initialized else {}


static func service_profile(session: GameSession) -> AdventureShopProfile:
	if session.adventure_profile != null:
		return session.adventure_profile.shop_profile
	if _campaign_profile == null:
		_campaign_profile = AdventureProfile.default_profile()
	return _campaign_profile.shop_profile if _campaign_profile != null else null


static func _scope(session: GameSession) -> String:
	return session.expedition.expedition_id if session.expedition != null else "%s:%s" % [session._population_run_seed, session.map_data.map_id]


static func _revision(session: GameSession) -> int:
	return session.expedition.revision if session.expedition != null else session._next_interaction_id


static func _set_shop(session: GameSession, shop: Dictionary) -> void:
	if session.expedition != null:
		session.expedition._shop = shop
	else:
		session._merchant_shop = shop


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
			"expedition_id": _scope(session), "revision": _revision(session), "shop_seed": shop.seed, "trade_revision": int(shop.get("trade_revision", 0))}
	return {}


static func sell_quote(session: GameSession, kind: String, slot: Variant, owner: HeroState = null) -> Dictionary:
	var shop := _shop(session)
	if shop.is_empty():
		return {}
	if owner != null and (kind != "equipment" or not session.party.has(owner)):
		return {}
	var member := owner if owner != null else session._inventory_equipment_member()
	var item_id := ""
	var quantity := 1
	var instance: ItemInstance
	if kind == "bag" and typeof(slot) == TYPE_INT and int(slot) >= 0 and int(slot) < session.inventory_slot_ids().size():
		item_id = session.inventory_slot_ids()[int(slot)]
		quantity = session.inventory_slot_quantity(int(slot))
		instance = session.item_instance(session.inventory_instance_id(int(slot)))
	elif kind == "equipment" and member != null and EquipmentSlotRules.is_slot(slot):
		item_id = EquipmentSlotRules.equipped_item_id(member, str(slot))
		instance = session.item_instance(session.equipment_instance_id(str(slot), member))
	else:
		return {}
	var item := ItemCatalog.get_item(item_id)
	if item == null or quantity <= 0:
		return {}
	var result := {"available": false, "reason": "Предмет недоступен для торговли", "kind": kind, "slot": slot,
		"item_id": item_id, "quantity": quantity, "instance": instance.to_dict() if instance != null else {},
		"member_id": member.instance_id if member != null else "", "expedition_id": _scope(session), "revision": _revision(session), "shop_seed": shop.seed, "trade_revision": int(shop.get("trade_revision", 0))}
	if not ExpeditionShopState._can_advance(shop) or int(session.carried_items.get(item_id, 0)) < 1:
		return result
	if item.category == ItemDefinition.Category.EQUIPMENT and (instance == null or instance.item_id != item_id or quantity != 1):
		return result
	if kind == "equipment":
		if slot == "belt" and not session.can_remove_prepared_belt(member):
			result.reason = "Нет места для зелий с кушака"
			return result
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
	if quote.is_empty() or not quote.available or quote != expected or target_index < -1 or not ExpeditionFlow._shop_disjoint(session, _shop(session)):
		return false
	var item := ItemCatalog.get_item(quote.item_id)
	var shop := ExpeditionShopState.after_purchase(_shop(session), quote.offer_id, 1, quote.section == "buyback")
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
		var index := target_index if target_index >= 0 else InventoryFootprint.first_fit(bag, item)
		if index < 0 or index >= bag.size() or not InventoryFootprint.fits(InventoryFootprint.occupancy(bag), item, index):
			return false
		if quote.section == "stock" and not instance.instance_id.begins_with("item_"):
			session._next_item_instance_number += 1
			instance.instance_id = "item_%d" % session._next_item_instance_number
		bag[index] = item.item_id
		quantities[index] = 1
		ids[index] = instance.instance_id
	elif target_index >= 0:
		if target_index >= bag.size() or (bag[target_index].is_empty() and not InventoryFootprint.fits(InventoryFootprint.occupancy(bag), item, target_index)) or (not bag[target_index].is_empty() and (bag[target_index] != item.item_id or not item.stackable or quantities[target_index] >= item.stack_limit())):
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
	session._update_carried_count(item.item_id, 1)
	session.gold -= int(quote.price)
	_set_shop(session, shop)
	session.checkpoint()
	return true


static func sell(session: GameSession, expected: Dictionary, owner: HeroState = null) -> bool:
	var quote := sell_quote(session, str(expected.get("kind", "")), expected.get("slot"), owner)
	if quote.is_empty() or not quote.available or quote != expected or not ExpeditionFlow._shop_disjoint(session, _shop(session)):
		return false
	var shop := _shop(session)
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
		var member := owner if owner != null else session._inventory_equipment_member()
		var equipped := session._equipment_snapshot(member)
		var id := session.equipment_instance_id(str(quote.slot), member)
		equipped[str(quote.slot)] = ""
		member.equipped_instance_ids.erase(str(quote.slot))
		session._item_instances.erase(id)
		session._apply_equipment_snapshot(member, equipped)
		session._update_carried_count(quote.item_id, -1)
		session._refresh_inventory_equipment(member)
	session.gold += int(quote.price)
	if session.expedition != null:
		AdventureExpeditionStatistics.add_context(session.expedition._statistics_context, "gold_from_sales", int(quote.price))
	session._observe_adventure_wallet()
	_set_shop(session, next_shop)
	session.checkpoint()
	return true


static func rest_quote(session: GameSession, member_id: String) -> Dictionary:
	var shop := _shop(session)
	if shop.is_empty() or service_profile(session) == null:
		return {}
	var member := _rest_member(session, member_id)
	if member == null:
		return {}
	var price := service_profile(session).rest_price
	var max_health := member.effective_max_health()
	var max_energy := member.effective_max_energy()
	var reason := ""
	if price <= 0 or price > ItemPriceService.MAX_AMOUNT or not ExpeditionShopState._can_advance(shop):
		reason = "Отдых недоступен"
	elif member.health <= 0:
		reason = "Погибший герой не может отдыхать"
	elif member.health >= max_health and member.energy >= max_energy:
		reason = "Здоровье и Энергия полностью восстановлены"
	elif session.gold < price:
		reason = "Недостаточно золота. Не хватает %d монет" % (price - session.gold)
	return {"available": reason.is_empty(), "reason": reason, "price": price,
		"member_id": member_id, "health": member.health, "max_health": max_health,
		"energy": member.energy, "max_energy": max_energy,
		"expedition_id": _scope(session), "revision": _revision(session),
		"shop_seed": shop.seed, "trade_revision": int(shop.get("trade_revision", 0))}


static func rest(session: GameSession, expected: Dictionary) -> bool:
	var quote := rest_quote(session, str(expected.get("member_id", "")))
	if quote.is_empty() or not quote.available or quote != expected:
		return false
	var member := _rest_member(session, quote.member_id)
	var shop := _shop(session)
	shop["trade_revision"] = int(shop.get("trade_revision", 0)) + 1
	member.restore_health(quote.max_health - member.health)
	member.energy = quote.max_energy
	session.gold -= int(quote.price)
	_set_shop(session, shop)
	session.checkpoint()
	return true


static func _rest_member(session: GameSession, member_id: String) -> HeroState:
	if member_id.is_empty():
		return null
	for member in session.party:
		if member != null and member.instance_id == member_id:
			return member
	return null


static func repair_quote(session: GameSession, instance_id: String) -> Dictionary:
	return _repair_quote(session, "item", instance_id)


static func repair_all_quote(session: GameSession, member_id: String) -> Dictionary:
	return _repair_quote(session, "equipment", member_id)


static func _repair_owner(session: GameSession, instance_id: String) -> Dictionary:
	if instance_id.is_empty():
		return {}
	var instance := session.item_instance(instance_id)
	if instance == null or instance.instance_id != instance_id:
		return {}
	var owner := {}
	var bag := session.inventory_slot_ids()
	for index in session._bag_instance_ids.size():
		if session.inventory_instance_id(index) == instance_id:
			if not owner.is_empty() or bag[index] != instance.item_id:
				return {}
			owner = {"kind": "bag", "slot": index}
	for member in session.party:
		for slot in EquipmentSlotRules.SLOT_IDS:
			if session.equipment_instance_id(slot, member) != instance_id:
				continue
			if EquipmentSlotRules.equipped_item_id(member, slot) != instance.item_id:
				return {}
			if not owner.is_empty():
				if owner.get("member_id", "") != member.instance_id:
					return {}
				continue
			owner = {"kind": "equipment", "member_id": member.instance_id, "slot": slot}
	return owner


static func _repair_quote(session: GameSession, scope: String, target_id: String) -> Dictionary:
	var shop := _shop(session)
	if shop.is_empty() or service_profile(session) == null:
		return {}
	var profile := service_profile(session)
	var ids: Array[String] = []
	var member: HeroState
	if scope == "item":
		if _repair_owner(session, target_id).is_empty():
			return {}
		ids.append(target_id)
	elif scope == "equipment":
		member = _rest_member(session, target_id)
		if member == null:
			return {}
		for slot in EquipmentSlotRules.SLOT_IDS:
			var id := session.equipment_instance_id(slot, member)
			if not id.is_empty() and not ids.has(id):
				ids.append(id)
	else:
		return {}
	var result := {"available": false, "reason": "", "scope": scope, "target_id": target_id, "price": 0,
		"entries": [], "ownership": [], "expedition_id": _scope(session),
		"revision": _revision(session), "shop_seed": shop.seed, "trade_revision": int(shop.get("trade_revision", 0))}
	if not profile.repair_policy_valid() or not ExpeditionShopState._can_advance(shop):
		result.reason = "Ремонт недоступен"
		return result
	for id in ids:
		var owner := _repair_owner(session, id)
		if owner.is_empty() or (member != null and owner.get("member_id", "") != member.instance_id):
			result.reason = "Предмет недоступен для ремонта"
			return result
		var instance := session.item_instance(id)
		var plan := session.preview_item_repair(id)
		result.ownership.append({"instance": instance.to_dict(), "owner": owner, "plan": plan})
		if plan.status != ItemDurabilityService.RepairStatus.AVAILABLE:
			if scope == "item":
				result.reason = _repair_reason(plan.status)
			continue
		var priced := ItemPriceService.repair_quote(instance, profile.repair_value_percent, profile.repair_minimum_price)
		if not priced.valid or int(result.price) > ItemPriceService.MAX_AMOUNT - int(priced.get("price", 0)):
			result.reason = "Стоимость ремонта недоступна"
			return result
		result.entries.append(priced)
		result.price += int(priced.price)
	if result.entries.is_empty():
		if str(result.reason).is_empty():
			result.reason = "Нет снаряжения, которое можно отремонтировать"
	elif session.gold < int(result.price):
		result.reason = "Недостаточно золота. Не хватает %d монет" % (int(result.price) - session.gold)
	else:
		result.available = true
	return result


static func _repair_reason(status: int) -> String:
	match status:
		ItemDurabilityService.RepairStatus.FULL:
			return "Предмет не нуждается в ремонте"
		ItemDurabilityService.RepairStatus.NO_GAIN:
			return "Ремонт не увеличит текущую прочность"
		ItemDurabilityService.RepairStatus.EXHAUSTED:
			return "Предел ремонта исчерпан"
		_:
			return "Предмет не подлежит ремонту"


static func repair(session: GameSession, expected: Dictionary) -> bool:
	var quote := _repair_quote(session, str(expected.get("scope", "")), str(expected.get("target_id", "")))
	if quote.is_empty() or not quote.available or quote != expected or not ExpeditionFlow._shop_disjoint(session, _shop(session)):
		return false
	var shop := _shop(session)
	shop["trade_revision"] = int(shop.get("trade_revision", 0)) + 1
	var repaired_ids: Array[String] = []
	for entry: Dictionary in quote.entries:
		var id := str(entry.before.instance_id)
		var instance := session.item_instance(id)
		instance.durability_limit = int(entry.after.durability_limit)
		instance.durability = int(entry.after.durability)
		repaired_ids.append(id)
	for id in repaired_ids:
		session._refresh_equipped_durability(id)
	session.gold -= int(quote.price)
	if session.expedition != null:
		AdventureExpeditionStatistics.add_context(session.expedition._statistics_context, "repair_spent", int(quote.price))
	_set_shop(session, shop)
	session.checkpoint()
	for id in repaired_ids:
		session.item_durability_changed.emit(id)
	return true
