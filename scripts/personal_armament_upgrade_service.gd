class_name PersonalArmamentUpgradeService
extends RefCounted


static func quote(session: GameSession, member_id: String, upgrade_id: String) -> Dictionary:
	var shop: Dictionary = ShopTradeService._shop(session)
	if shop.is_empty():
		return {}
	var member: HeroState = ShopTradeService._rest_member(session, member_id)
	if member == null or member.personal_armament == null or member.personal_armament.definition == null:
		return {}
	var armament: PersonalArmamentState = member.personal_armament
	var upgrade: PersonalArmamentUpgradeDefinition = armament.definition.upgrade_by_id(upgrade_id)
	if upgrade == null:
		return {}
	var current_level: int = int(armament.upgrade_levels.get(upgrade_id, 0))
	var next_level: int = current_level + 1
	var tier: PersonalArmamentUpgradeLevelDefinition = upgrade.level_definition(next_level)
	var reason := ""
	if tier == null:
		reason = "Все уровни улучшения приобретены"
	elif not tier.validation_error().is_empty():
		reason = "Улучшение недоступно"
	elif member.health <= 0 or session.is_party_defeated():
		reason = "Герой недоступен"
	elif not ExpeditionShopState._can_advance(shop):
		reason = "Модернизация недоступна"
	else:
		for prerequisite_id in tier.required_upgrade_levels:
			var required_level: int = tier.required_upgrade_levels[prerequisite_id]
			if armament.definition.upgrade_by_id(prerequisite_id) == null or int(armament.upgrade_levels.get(prerequisite_id, 0)) < required_level:
				reason = "Не выполнены требования улучшения"
				break
		if reason.is_empty() and session.gold < tier.gold_price:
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
	var offer: Dictionary = quote(session, str(expected.get("member_id", "")), str(expected.get("upgrade_id", "")))
	if offer.is_empty() or not offer.available or offer != expected:
		return false
	var shop: Dictionary = ShopTradeService._shop(session)
	if shop.is_empty() or not ExpeditionShopState._can_advance(shop) or not ExpeditionFlow._shop_disjoint(session, shop):
		return false
	var member: HeroState = ShopTradeService._rest_member(session, offer.member_id)
	if member == null or member.personal_armament == null or member.personal_armament.definition.armament_id != offer.armament_id:
		return false
	var price: int = int(offer.price)
	if price <= 0 or session.gold < price:
		return false
	if not member.personal_armament.set_upgrade_level(offer.upgrade_id, int(offer.next_level)):
		return false
	session.gold -= price
	shop["trade_revision"] = int(shop.get("trade_revision", 0)) + 1
	ShopTradeService._set_shop(session, shop)
	session._observe_adventure_wallet()
	session.checkpoint()
	return true
