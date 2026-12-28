extends SceneTree

const STARTER := {
	"varg": "varg_wolf_lunge",
	"burolom": "burolom_control_pass",
	"greb": "greb_peck_while_hot",
	"luma": "luma_wandering_spark"
}


func _initialize() -> void:
	call_deferred("_run")


func _shop_session() -> GameSession:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.shop_profile = profile.shop_profile.duplicate() as AdventureShopProfile
	profile.shop_profile.armament_upgrade_first_raids = []
	var session := GameSession.create_adventure(profile, 42713, "quiet_descent")
	assert(session != null)
	session.gold = 10000
	for hero_id in STARTER:
		assert(session.adventure_hire(session.expedition.revision, hero_id))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	var request := session.expedition.offer_request()
	for index in range(int(request.count)):
		var map := DungeonMap.create_blank(int(request.min_size[0]), int(request.min_size[1]))
		map.map_id = "armament_upgrade_%d" % index
		assert(map.place_entity("player_spawn", 2, 2))
		assert(map.place_entity("stairs_down", 3, 2))
		maps.append(map)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	return session


func _run() -> void:
	var session := _shop_session()
	assert(not ShopTradeService._shop(session).is_empty())
	var heroes: Dictionary = {}
	var upgrades: Dictionary = {}
	for hero_id in STARTER:
		var member: HeroState
		for candidate: HeroState in session.party:
			if candidate.definition.hero_id == hero_id:
				member = candidate
				break
		assert(member != null)
		heroes[hero_id] = member
		var definition: PersonalArmamentDefinition = member.personal_armament.definition
		assert(definition.allowed_upgrades.size() == 1)
		var upgrade: PersonalArmamentUpgradeDefinition = definition.allowed_upgrades[0]
		assert(upgrade.level_limit() == 5 and upgrade.levels.size() == 5)
		var level: PersonalArmamentUpgradeLevelDefinition = upgrade.level_definition(1)
		assert(level.gold_price == 50)
		assert(level.physical_damage == (0 if hero_id == "luma" else 1))
		assert(level.magical_damage == (1 if hero_id == "luma" else 0))
		assert(level.validation_error().is_empty())
		assert(upgrade.level_definition(6) == null)
		var quote := PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id)
		assert(quote.available and quote.price == level.gold_price)
		assert(quote.armament_id == definition.armament_id)
		upgrades[hero_id] = upgrade.upgrade_id

	var initial_snapshot: Dictionary = session.party_state_snapshot()
	var before_gold: int = session.gold
	var first: HeroState = heroes["varg"]
	var first_quote: Dictionary = PersonalArmamentUpgradeService.quote(session, first.instance_id, upgrades["varg"])
	assert(first_quote.available)
	var tampered := first_quote.duplicate(true)
	tampered.price = 1
	assert(not PersonalArmamentUpgradeService.purchase(session, tampered))
	assert(session.party_state_snapshot() == initial_snapshot and session.gold == before_gold)
	session.gold = 49
	assert(not PersonalArmamentUpgradeService.quote(session, first.instance_id, upgrades["varg"]).available)
	assert(not PersonalArmamentUpgradeService.purchase(session, first_quote))
	assert(first.personal_armament.upgrade_levels.is_empty())
	session.gold = 200
	var stale: Dictionary = PersonalArmamentUpgradeService.quote(session, (heroes["burolom"] as HeroState).instance_id, upgrades["burolom"])
	for hero_id in STARTER:
		var member: HeroState = heroes[hero_id]
		var upgrade_id: String = upgrades[hero_id]
		var armament: PersonalArmamentDefinition = member.personal_armament.definition
		var basic: AbilityDefinition = AbilityCatalog.get_ability(STARTER[hero_id])
		var actor := BattleParticipant.from_hero(member)
		var predicted_before: int = AbilityExecutor.preview_damage(actor, basic, basic.effects[0])
		var physical_before: int = armament.physical_damage_with_components(member.personal_armament.installed_components, member.personal_armament.upgrade_levels)
		var magical_before: int = armament.magical_damage_with_components(member.personal_armament.installed_components, member.personal_armament.upgrade_levels)
		var wallet: int = session.gold
		var offer: Dictionary = PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade_id)
		assert(offer.available and offer.next_level == 1)
		assert(PersonalArmamentUpgradeService.purchase(session, offer))
		assert(session.gold == wallet - offer.price)
		assert(member.personal_armament.upgrade_levels[upgrade_id] == 1)
		assert(member.personal_armament.definition == armament)
		assert(member.equipped_instance_ids.is_empty())
		assert(armament.physical_damage_with_components(member.personal_armament.installed_components, member.personal_armament.upgrade_levels) == physical_before + (0 if hero_id == "luma" else 1))
		assert(armament.magical_damage_with_components(member.personal_armament.installed_components, member.personal_armament.upgrade_levels) == magical_before + (1 if hero_id == "luma" else 0))
		assert(AbilityExecutor.preview_damage(BattleParticipant.from_hero(member), basic, basic.effects[0]) >= predicted_before)
		assert(not PersonalArmamentUpgradeService.purchase(session, offer))
		assert(PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade_id).next_level == 2)
		assert(not member.personal_armament.set_upgrade_level(upgrade_id, 6))
		for other_id in STARTER:
			if other_id != hero_id and not (other_id in upgrades and (heroes[other_id] as HeroState).personal_armament.upgrade_levels.has(upgrades[other_id])):
				assert((heroes[other_id] as HeroState).personal_armament.upgrade_levels.is_empty())
	assert(session.gold == 0)
	assert(not PersonalArmamentUpgradeService.purchase(session, stale))
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {})
	assert(restored != null and restored.gold == 0)
	for member: HeroState in restored.party:
		assert(member.personal_armament.upgrade_levels.size() == 1)
		assert(member.personal_armament.upgrade_levels.has(upgrades[member.definition.hero_id]))
		assert(member.personal_armament.upgrade_levels[upgrades[member.definition.hero_id]] == 1)
	assert(session.carried_items.is_empty())
	_test_campaign_merchant_only()
	print("DA-4.27.13: four upgrades, gold, atomic validation, caps, stats and persistence OK")
	quit()


func _test_campaign_merchant_only() -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "armament_upgrade_merchant"
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("merchant", 3, 2))
	assert(map.place_entity("stairs_down", 5, 2))
	var session := GameSession.start_for(map, "luma")
	session.gold = 75
	var member: HeroState = session.hero
	var upgrade: PersonalArmamentUpgradeDefinition = member.personal_armament.definition.allowed_upgrades[0]
	assert(PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id).is_empty())
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id).is_empty())
	assert(session.execute(GameAction.choose(session.pending_interaction.id, "visit_shop")).accepted)
	var offer: Dictionary = PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id)
	assert(offer.available)
	assert(PersonalArmamentUpgradeService.purchase(session, offer))
	assert(session.gold == 25)
	assert(member.personal_armament.definition.magical_damage_with_components(member.personal_armament.installed_components, member.personal_armament.upgrade_levels) == 1)
	session.close_merchant_shop()
	assert(PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id).is_empty())
	assert(not PersonalArmamentUpgradeService.purchase(session, offer))
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot())), {map.map_id: map})
	assert(restored != null and restored.gold == 25)
	assert(restored.hero.personal_armament.upgrade_levels[upgrade.upgrade_id] == 1)
