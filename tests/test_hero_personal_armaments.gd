extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var identifiers: Dictionary = {}
	var invalid := HeroDefinition.new()
	assert(not invalid.validation_error().is_empty())
	for hero_id in ResourceCatalog.list_ids(HeroCatalog.HERO_DIRECTORY):
		assert(HeroCatalog.has(hero_id))
		var definition: HeroDefinition = HeroCatalog.get_hero(hero_id)
		var armament: PersonalArmamentDefinition = definition.personal_armament
		assert(armament != null)
		assert(definition.validation_error().is_empty())
		assert(not identifiers.has(armament.armament_id))
		identifiers[armament.armament_id] = true
		assert(not armament.display_name.is_empty())
		assert(armament.icon != null and armament.combat_icon != null)

		var first := HeroState.new(definition)
		var second := HeroState.new(definition)
		assert(first.personal_armament != null and second.personal_armament != null)
		assert(first.personal_armament != second.personal_armament)
		assert(first.personal_armament.definition == armament)
		assert(first.equipped_accessories.is_empty() and first.equipped_instance_ids.is_empty())
		assert(first.personal_armament.set_upgrade_level("trial", 1))
		assert(second.personal_armament.upgrade_levels.is_empty())
		var snapshot := first.to_snapshot()
		var restored := HeroState.from_snapshot(snapshot)
		assert(restored != null and restored.personal_armament.definition == armament)
		assert(restored.personal_armament.upgrade_levels == {"trial": 1})
		var old_snapshot := snapshot.duplicate(true)
		old_snapshot.erase("personal_armament")
		var restored_old := HeroState.from_snapshot(old_snapshot)
		assert(restored_old != null and restored_old.personal_armament != null)
		assert(restored_old.personal_armament.upgrade_levels.is_empty())

	var profile := AdventureProfile.default_profile()
	var session := GameSession.create_adventure(profile, 1472, "quiet_descent")
	assert(session != null)
	session.gold = 100000
	for hero_id in HeroCatalog.list_ids().slice(0, GameSession.MAX_PARTY_SIZE):
		assert(session.adventure_hire(session.expedition.revision, hero_id))
		var member: HeroState = session.party.back()
		assert(member.personal_armament.definition == HeroCatalog.get_hero(hero_id).personal_armament)
		assert(member.equipped_accessories.is_empty() and member.equipped_instance_ids.is_empty())
	assert(session.carried_items.is_empty())
	var before := session.party_state_snapshot()
	var restored_session := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})
	assert(restored_session != null)
	assert(restored_session.party_state_snapshot() == before)
	for index in range(session.party.size()):
		assert(restored_session.party[index].personal_armament != session.party[index].personal_armament)
		assert(restored_session.party[index].personal_armament.definition == session.party[index].personal_armament.definition)
	print("DA-4.27.3: four personal armaments, starting equipment, hiring and saves OK")
	quit()
