class_name PersonalArmamentUpgradeService
extends RefCounted


static func quote(session: GameSession, member_id: String, upgrade_id: String) -> Dictionary:
	var shop := ShopTradeService._shop(session)
	if shop.is_empty():
		return {}
	return _quote(session, shop, ShopTradeService._rest_member(session, member_id), upgrade_id)


static func _quote(session: GameSession, shop: Dictionary, member: HeroState, upgrade_id: String) -> Dictionary:
	if member == null or member.personal_armament == null or member.personal_armament.definition == null:
		return {}
	var armament: PersonalArmamentState = member.personal_armament
	var upgrade := armament.definition.upgrade_by_id(upgrade_id)
	if upgrade == null:
		return {}
	var status := armament.upgrade_status(upgrade_id)
	var current: Variant = armament.upgrade_levels.get(upgrade_id, 0)
	if not ProgressSnapshotCodec._is_integer(current):
		return {}
	var current_level := int(current)
	var next_level := current_level + 1
	var tier := upgrade.level_definition(next_level)
	if tier != null and session.expedition != null and not ShopTradeService.service_profile(session).armament_upgrade_available(next_level, session.expedition.next_raid_number):
		return {}
	var reason := ""
	match status:
		PersonalArmamentState.UpgradeStatus.INVALID:
			reason = "Улучшение недоступно"
		PersonalArmamentState.UpgradeStatus.COMPLETE:
			reason = "Все уровни улучшения приобретены"
		PersonalArmamentState.UpgradeStatus.REQUIREMENTS_NOT_MET:
			reason = "Не выполнены требования улучшения"
		PersonalArmamentState.UpgradeStatus.AVAILABLE:
			if member.health <= 0 or session.is_party_defeated():
				reason = "Герой недоступен"
			elif not ExpeditionShopState._can_advance(shop) or not ExpeditionFlow._shop_disjoint(session, shop):
				reason = "Модернизация недоступна"
			elif tier.gold_price > ItemPriceService.MAX_AMOUNT:
				reason = "Улучшение недоступно"
			elif session.gold < tier.gold_price:
				reason = "Недостаточно золота"
	return {
		"available": reason.is_empty(), "reason": reason,
		"member_id": member.instance_id, "armament_id": armament.definition.armament_id,
		"upgrade_id": upgrade_id, "level": current_level, "next_level": next_level,
		"price": tier.gold_price if tier != null else 0,
		"physical_damage": tier.physical_damage if tier != null else 0,
		"magical_damage": tier.magical_damage if tier != null else 0,
		"expedition_id": ShopTradeService._scope(session),
		"revision": ShopTradeService._revision(session),
		"shop_seed": shop.seed, "trade_revision": int(shop.get("trade_revision", 0))
	}


static func purchase(session: GameSession, expected: Dictionary) -> bool:
	var shop := ShopTradeService._shop(session)
	if shop.is_empty():
		return false
	var member := ShopTradeService._rest_member(session, str(expected.get("member_id", "")))
	var offer := _quote(session, shop, member, str(expected.get("upgrade_id", "")))
	if offer.is_empty() or not offer.available or offer != expected:
		return false
	var price: int = int(offer.price)
	if price <= 0 or session.gold < price:
		return false
	shop["trade_revision"] = int(shop.trade_revision) + 1
	if not member.personal_armament.advance_upgrade(offer.upgrade_id, int(offer.next_level)):
		return false
	session.gold -= price
	ShopTradeService._set_shop(session, shop)
	session._observe_adventure_wallet()
	session.checkpoint()
	return true
