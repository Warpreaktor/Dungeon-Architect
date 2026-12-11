extends SceneTree

const PERSONAL_ARMAMENTS := {
	"volcha": "varg_dual_daggers",
	"burolom": "burolom_personal_drill",
	"luma": "luma_midnight_heart",
	"petushan": "greb_crimson_spur"
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var identifiers: Dictionary = {}
	for hero_id in PERSONAL_ARMAMENTS:
		var definition: HeroDefinition = HeroCatalog.get_hero(hero_id)
		var armament: PersonalArmamentDefinition = definition.personal_armament
		assert(armament != null)
		assert(armament.armament_id == PERSONAL_ARMAMENTS[hero_id])
		assert(not identifiers.has(armament.armament_id))
		identifiers[armament.armament_id] = true
		assert(not armament.display_name.is_empty())
		assert(armament.icon != null and armament.combat_icon != null)
		assert(armament.physical_source == PersonalArmamentDefinition.PhysicalSource.MELEE)
		assert(armament.physical_damage == 0 and armament.magical_damage == 0)
		assert(definition.starting_weapon_id.is_empty())

		var first := HeroState.new(definition)
		var second := HeroState.new(definition)
		assert(first.personal_armament != null and second.personal_armament != null)
		assert(first.personal_armament != second.personal_armament)
		assert(first.personal_armament.definition == armament)
		assert(first.equipped_weapon_id.is_empty() and first.equipped_shield_id.is_empty())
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
	for hero_id in PERSONAL_ARMAMENTS:
		assert(session.adventure_hire(session.expedition.revision, hero_id))
		var member: HeroState = session.party.back()
		assert(member.personal_armament.definition.armament_id == PERSONAL_ARMAMENTS[hero_id])
		assert(member.equipped_weapon_id.is_empty() and member.equipped_shield_id.is_empty())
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
