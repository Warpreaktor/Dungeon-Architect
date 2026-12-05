extends SceneTree

const ARMOR_ITEMS := {
	"body": "armor_iron_cuirass", "head": "helmet_iron_shishak",
	"gloves": "gloves_cloth_wraps", "boots": "boots_bast_shoes", "belt": "belt_rope"
}
const HERO_IDS: Array[String] = ["petushan", "volcha", "burolom", "luma"]
const TRIALS_PER_HERO := 8


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_lifetime()
	_test_encounters()
	print("Armor wear simulation: lifetime, seeded encounters and persistent durability OK")
	quit()


func _session(ids: Array[String]) -> GameSession:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "armor_wear_simulation"
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ids)
	assert(session != null)
	for slot_id in ARMOR_ITEMS:
		var item_id: String = ARMOR_ITEMS[slot_id]
		assert(session._receive_item(item_id, ids.size()) == ids.size())
		for member in session.party:
			if not session.equipment_instance_id(slot_id, member).is_empty():
				continue
			session.inventory_member = member
			assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find(item_id), "equipment", slot_id))
		session.inventory_member = null
	return session


func _test_lifetime() -> void:
	var profile := BattleMath.RULES.hit_zones
	var weight_sum := 0
	var totals: Dictionary = {}
	for zone in profile.zones:
		weight_sum += zone.weight
		totals[zone.zone_id] = {"warning": 0, "broken": 0, "expected_warning": 0.0, "expected_broken": 0.0}
	assert(weight_sum > 0)
	var contacts := 0
	var trials := 0
	for hero_id in HERO_IDS:
		for trial in range(TRIALS_PER_HERO):
			var session := _session([hero_id])
			var combat := CombatSession.for_encounter([MonsterCatalog.get_monster("skeleton")], session.hero, 428800 + trials)
			assert(combat != null)
			session.active_combat = combat
			var attacker := combat.battle_state.get_enemy()
			var target := combat.battle_state.get_hero()
			var rng := combat.battle_state.rng
			var expected: Dictionary = {}
			var warnings: Dictionary = {}
			var breaks: Dictionary = {}
			var instance_ids: Dictionary = {}
			var wear_amounts: Dictionary = {}
			var maxima: Dictionary = {}
			for zone in profile.zones:
				assert(zone.weight > 0)
				var id := session.equipment_instance_id(zone.equipment_slot_id)
				var instance := session.item_instance(id)
				var item := ItemCatalog.get_item(instance.item_id)
				var maximum := ItemDurabilityService.maximum(item, instance)
				var wear := item.durability_profile.wear_damage
				assert(maximum > 0 and wear > 0 and instance.durability == maximum)
				var boundary := ceili(float(maximum) * ItemDurabilityService.RULES.critical_percent / 100.0)
				var required_warning := ceili(float(maximum - boundary + 1) / wear)
				var required_break := ceili(float(maximum) / wear)
				totals[zone.zone_id].expected_warning += float(required_warning * weight_sum) / zone.weight
				totals[zone.zone_id].expected_broken += float(required_break * weight_sum) / zone.weight
				instance_ids[zone.zone_id] = id
				expected[id] = maximum
				maxima[id] = maximum
				wear_amounts[id] = wear
			var emitted: Array[String] = []
			session.item_durability_changed.connect(func(id: String) -> void: emitted.append(id))
			var hits := 0
			while breaks.size() < profile.zones.size() and hits < 10000:
				hits += 1
				var hit := AbilityExecutor.apply_damage(attacker, target, 1, "basic_strike", rng, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
				assert(hit.physical_contact and hit.armor_contact and instance_ids.has(hit.hit_zone_id))
				var id: String = instance_ids[hit.hit_zone_id]
				var before: int = expected[id]
				var loss := mini(before, int(wear_amounts[id]))
				expected[id] = before - loss
				assert(hit.has("armor_wear") == (loss > 0))
				if loss > 0:
					assert(hit.armor_wear.instance_id == id and hit.armor_wear.amount == loss)
					assert(hit.armor_wear.durability_after == expected[id])
				assert(session.item_instance(id).durability == before)
				emitted.clear()
				combat.sync_hero_results()
				combat.sync_hero_results()
				assert(emitted == ([id] if loss > 0 else []))
				for expected_id in expected:
					assert(session.item_instance(expected_id).durability == expected[expected_id])
				var critical: Array[Dictionary] = session.hero.critical_equipment()
				var warned := critical.any(func(record: Dictionary) -> bool: return record.instance_id == id)
				assert(warned == (int(expected[id]) == 0 or int(expected[id]) * 100 < int(maxima[id]) * ItemDurabilityService.RULES.critical_percent))
				if warned and not warnings.has(hit.hit_zone_id):
					warnings[hit.hit_zone_id] = hits
				if int(expected[id]) == 0 and not breaks.has(hit.hit_zone_id):
					breaks[hit.hit_zone_id] = hits
				target.restore_health(target.max_health)
			assert(breaks.size() == profile.zones.size() and warnings.size() == breaks.size())
			for zone in profile.zones:
				assert(warnings[zone.zone_id] <= breaks[zone.zone_id])
				totals[zone.zone_id].warning += warnings[zone.zone_id]
				totals[zone.zone_id].broken += breaks[zone.zone_id]
			contacts += hits
			trials += 1
			session.active_combat = null
			var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
			var loaded := GameSession.from_progress_snapshot(snapshot, {session.map_data.map_id: session.map_data})
			assert(loaded != null and loaded.hero.critical_equipment() == session.hero.critical_equipment())
			for id in expected:
				assert(loaded.item_instance(id).to_dict() == session.item_instance(id).to_dict())
				assert(loaded.repair_item_durability(id) > 0)
			assert(loaded.hero.critical_equipment().is_empty())
	for zone in profile.zones:
		var row: Dictionary = totals[zone.zone_id]
		var warning_mean := float(row.warning) / trials
		var broken_mean := float(row.broken) / trials
		assert(absf(warning_mean / (float(row.expected_warning) / trials) - 1.0) < 0.25)
		assert(absf(broken_mean / (float(row.expected_broken) / trials) - 1.0) < 0.25)
		print("Armor lifetime %s: warning %.1f, break %.1f contacts (expected %.1f / %.1f)" % [zone.zone_id, warning_mean, broken_mean, float(row.expected_warning) / trials, float(row.expected_broken) / trials])
	print("Armor lifetime: %d trials, %d confirmed physical contacts" % [trials, contacts])


func _test_encounters() -> void:
	var contacts := 0
	var wear := 0
	var turns := 0
	var victories := 0
	var defeats := 0
	var runs := 0
	for seed_value in range(42880, 42888):
		for enemy_count in [1, 4]:
			var first := _encounter(seed_value, enemy_count)
			assert(first == _encounter(seed_value, enemy_count))
			runs += 2
			contacts += int(first.contacts) * 2
			wear += int(first.wear) * 2
			turns += int(first.turns) * 2
			victories += 2 if first.victory else 0
			defeats += 2 if first.defeat else 0
	assert(contacts > 0 and wear > 0)
	print("Equipped encounters: %d runs, %d turns, %d armor contacts, %d durability lost, %d victories, %d defeats" % [runs, turns, contacts, wear, victories, defeats])


func _encounter(seed_value: int, enemy_count: int) -> Dictionary:
	var session := _session(HERO_IDS)
	var enemies: Array[MonsterDefinition] = []
	for index in range(enemy_count):
		enemies.append(MonsterCatalog.get_monster("skeleton"))
	var combat := CombatSession.for_encounter(enemies, session.hero, seed_value, session.party)
	assert(combat != null and combat.prepare_round_combat().success)
	session.active_combat = combat
	var battle := combat.battle_state
	var expected: Dictionary = {}
	for member in session.party:
		for slot_id in ARMOR_ITEMS:
			var id := session.equipment_instance_id(slot_id, member)
			assert(not expected.has(id))
			expected[id] = session.item_instance(id).durability
	var trace: Array[Dictionary] = []
	var contacts := 0
	var wear := 0
	var emitted: Array[String] = []
	session.item_durability_changed.connect(func(id: String) -> void: emitted.append(id))
	while not battle.is_victory and not battle.is_defeat and trace.size() < 200:
		var actor_id := battle.prepare_next_round()
		assert(not actor_id.is_empty())
		var result: Dictionary
		emitted.clear()
		if actor_id in battle.hero_ids():
			var actor := battle.get_participant(actor_id)
			var chosen := ""
			var target_id := ""
			for ability_id in AbilityCatalog.round_hero_ability_ids(actor):
				if AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty():
					target_id = battle.create_context().default_target_id(actor_id, AbilityCatalog.get_ability(ability_id))
					if not target_id.is_empty():
						chosen = ability_id
						break
			result = combat.play_round_turn(target_id, chosen)
		else:
			result = combat.play_round_turn()
		assert(result.success)
		var changed: Dictionary = {}
		for event in result.events:
			if event.get("type") != "attack" or not event.get("target_id") in battle.hero_ids():
				continue
			if event.get("armor_contact", false):
				contacts += 1
			if not event.has("armor_wear"):
				continue
			var record: Dictionary = event.armor_wear
			assert(event.armor_contact and expected.has(record.instance_id))
			var member: HeroState = combat.hero_sources[event.target_id]
			assert(session.equipment_instance_id(record.slot, member) == record.instance_id)
			assert(BattleMath.RULES.hit_zones.zone_for_id(event.hit_zone_id).equipment_slot_id == record.slot)
			expected[record.instance_id] -= int(record.amount)
			assert(expected[record.instance_id] == record.durability_after)
			changed[record.instance_id] = true
			wear += int(record.amount)
		combat.sync_hero_results()
		assert(emitted.size() == changed.size())
		for id in emitted:
			assert(changed.has(id))
		for id in expected:
			assert(session.item_instance(id).durability == expected[id])
		trace.append(result)
	assert(battle.is_victory or battle.is_defeat)
	session.active_combat = null
	return {"trace": trace, "contacts": contacts, "wear": wear, "turns": trace.size(), "victory": battle.is_victory, "defeat": battle.is_defeat, "durability": expected}
