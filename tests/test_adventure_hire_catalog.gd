extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null)
	var ids := HeroCatalog.list_ids()
	assert(ids.size() >= 4 and profile.available_hero_ids() == ids)
	assert(not profile.is_hero_available("unknown_hero"))
	assert(profile.hire_price("unknown_hero") == -1)
	for id in ids:
		assert(profile.is_hero_available(id))
		assert(profile.hire_price(id) == 100)
		_test_starting_state(profile, id)
	_test_restrictions(profile, ids)
	print("Adventure hire catalog OK")
	quit()


func _test_starting_state(profile: AdventureProfile, id: String) -> void:
	var definition := HeroCatalog.get_hero(id)
	var starting_weapon := definition.starting_weapon_id
	var session := GameSession.create_adventure(profile, 42, "quiet_descent")
	assert(session.add_party_member(id))
	var member := session.hero
	assert(member.definition == definition)
	assert(member.health == member.max_health and member.energy == definition.max_energy)
	assert(member.equipped_weapon_id.is_empty() and member.equipped_shield_id.is_empty())
	assert(member.equipped_accessories.is_empty() and member.equipped_instance_ids.is_empty())
	assert(member.item_instances.is_empty() and session.carried_items.is_empty())
	assert(member.personal_armament != null and member.personal_armament.definition == definition.personal_armament)
	assert(member.get_saved_action_slots() == HeroState.new(definition).get_saved_action_slots())
	var participant := BattleParticipant.from_hero(member)
	assert(AbilityCatalog.round_hero_ability_ids(participant).has(AbilityCatalog.UNARMED_ABILITY_ID))
	assert(AbilityCatalog.round_hero_unavailable_reason(participant, AbilityCatalog.UNARMED_ABILITY_ID).is_empty())
	var snapshot := session.progress_snapshot()
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {})
	assert(restored != null and restored.hero.instance_id == member.instance_id)
	assert(restored.hero.equipped_weapon_id.is_empty() and restored.carried_items.is_empty())
	assert(restored.hero.personal_armament.definition == definition.personal_armament)
	var map_ref := DungeonMap.create_blank(8, 8)
	assert(map_ref.place_entity("player_spawn", 2, 2))
	var campaign := GameSession.start_for(map_ref, id)
	assert(campaign.hero.equipped_weapon_id == starting_weapon)
	assert(definition.starting_weapon_id == starting_weapon)


func _test_restrictions(profile: AdventureProfile, ids: Array[String]) -> void:
	var custom := profile.duplicate() as AdventureProfile
	custom.default_hire_price = 145
	custom.hero_hire_prices = {}
	custom.hero_hire_prices[ids[0]] = 210
	custom.unavailable_hero_ids = [ids[1]]
	assert(custom.validation_error().is_empty())
	assert(custom.hire_price(ids[0]) == 210 and custom.hire_price(ids[1]) == 145)
	var expected := ids.duplicate()
	expected.erase(ids[1])
	assert(custom.available_hero_ids() == expected)
	var available := custom.available_hero_ids()
	available.clear()
	assert(custom.available_hero_ids() == expected)
	var path := "user://hire_catalog.tres"
	assert(ResourceSaver.save(custom, path) == OK)
	var reloaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AdventureProfile
	assert(reloaded != null and reloaded.validation_error().is_empty())
	assert(reloaded.available_hero_ids() == expected and reloaded.hire_price(ids[0]) == 210)
	var session := GameSession.create_adventure(reloaded, 43, "quiet_descent")
	var before := session.party_state_snapshot()
	assert(not session.add_party_member(ids[1]) and not session.add_party_member("unknown_hero"))
	assert(session.party_state_snapshot() == before)
	assert(not session.add_party_member(ids[0]))
	assert(session.party_state_snapshot() == before)
	session.gold = reloaded.hire_price(ids[0])
	assert(session.add_party_member(ids[0]))
	assert(session.gold == 0)
	assert(reloaded.hire_price(ids[0]) == 210)
	assert(not session.add_party_member(ids[0]))
	assert(profile.available_hero_ids() == ids and profile.hire_price(ids[0]) == 100)
	custom.unavailable_hero_ids = [ids[1], ids[1]]
	assert(custom.validation_error() == "invalid_hero_availability")
	custom.unavailable_hero_ids = ["unknown_hero"]
	assert(custom.validation_error() == "invalid_hero_availability")
	custom.unavailable_hero_ids = ids.duplicate()
	assert(custom.validation_error() == "no_available_heroes")
	assert(GameSession.create_adventure(custom, 44, "quiet_descent") == null)
