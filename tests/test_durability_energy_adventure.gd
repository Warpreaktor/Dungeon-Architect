extends SceneTree

const HEROES: Array[String] = ["petushan", "volcha", "burolom", "luma"]
const SEEDS := 12
const TURN_LIMIT := 120


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String, uses: int) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(8, 8)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	assert(dungeon.set_monster_party(dungeon.entities_at(3, 2)[0].id, ["skeleton", "skeleton", "skeleton"]))
	assert(dungeon.set_monster_loot(dungeon.entities_at(3, 2)[0].id, ["gold"], 1, false))
	assert(dungeon.place_entity(EnergySourceCatalog.ENTITY_TYPE, 4, 2, {"recipient": "party", "uses": uses}))
	return dungeon


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "reload":
		_verify_restarted_process(args[1])
		return
	var first := _map("wear_upper", 1)
	var second := _map("wear_lower", 2)
	assert(first.place_entity("stairs_down", 5, 2))
	assert(first.set_stairs_target(first.entities_at(5, 2)[0].id, second.map_id))
	var maps := {first.map_id: first, second.map_id: second}
	_test_signatures(first)
	var originals := [JSON.stringify(first.to_dict()), JSON.stringify(second.to_dict())]
	var paths := ["res://data/durability/weapon.tres", "res://data/durability/armor.tres", "res://data/durability/shield.tres", "res://data/energy_sources/fountain.tres"]
	var hashes: Array[String] = []
	var profiles := _profile_values(paths)
	for path in paths:
		hashes.append(FileAccess.get_sha256(path))
	var totals := _metrics()
	for seed_value in range(SEEDS):
		var result := _route(maps, first, second, seed_value, seed_value == 0)
		assert(result == _route(maps, first, second, seed_value), "Non-deterministic route seed %d" % seed_value)
		for key in totals:
			totals[key] += result[key]
		assert(JSON.stringify(first.to_dict()) == originals[0] and JSON.stringify(second.to_dict()) == originals[1])
	_test_exhausted_route(first)
	assert(_profile_values(paths) == profiles)
	for index in paths.size():
		assert(FileAccess.get_sha256(paths[index]) == hashes[index])
	assert(totals.wins == SEEDS * 2)
	assert(totals.energy_spent > 0 and totals.energy_restored > 0 and totals.free_attacks > 0)
	print("Durability adventure (%d seeds, each replayed): %s" % [SEEDS, JSON.stringify(totals)])
	quit()


func _metrics() -> Dictionary:
	return {"wins": 0, "turns": 0, "weapon_loss": 0, "armor_loss": 0, "shield_loss": 0, "breaks": 0, "energy_spent": 0, "energy_restored": 0, "free_attacks": 0}


func _route(maps: Dictionary, first: DungeonMap, second: DungeonMap, seed_value: int, restart: bool = false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var session := GameSession.start_for_party(first, HEROES, false, rng)
	assert(session != null and session.party.size() == HEROES.size())
	assert(session._receive_item("sword", 2) == 2)
	assert(session._receive_item("armor_iron_cuirass", 1) == 1)
	assert(session._receive_item("shield", 1) == 1)
	var weapon_id := session.equipment_instance_id("main_hand")
	var armor_id := session.equipment_instance_id("body")
	var spare_id := session.inventory_instance_id(session.inventory_slot_ids().find("sword"))
	assert(not weapon_id.is_empty() and not armor_id.is_empty() and not spare_id.is_empty())
	var spare_before := session.item_instance(spare_id).to_dict()
	var shield_id := session.equipment_instance_id("off_hand")
	var shield_before := session.item_instance(shield_id).durability
	var totals := _metrics()
	totals["trace"] = []
	for member in session.party:
		member.energy = 0 if member == session.party[0] else mini(1, member.definition.max_energy)
	_fight(session, totals)
	_restore(session, totals)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	if session.pending_interaction != null:
		assert(session.execute(GameAction.choose(session.pending_interaction.id, "cancel")).accepted)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).status == GameActionResult.Status.FLOOR_EXIT)
	assert(session.execute(GameAction.enter_floor(second)).accepted)
	var before := session.party_state_snapshot()
	var store := ProgressSaveStore.new("user://durability_route_%d" % Time.get_ticks_usec())
	assert(store.save_game(session, maps), store.last_error)
	session = store.load_game(maps)
	assert(session != null and JSON.parse_string(JSON.stringify(session.party_state_snapshot())) == JSON.parse_string(JSON.stringify(before)), store.last_error)
	_fight(session, totals)
	_restore(session, totals)
	assert(session.item_instance(spare_id).to_dict() == spare_before)
	totals.shield_loss = shield_before - session.item_instance(shield_id).durability
	var armor := session.item_instance(armor_id)
	if armor.durability > 0:
		var prior := armor.durability
		var hit := session.damage_equipped_armor(session.party[0], 1)
		assert(hit.instance_id == armor_id and armor.durability == prior - 1)
	var weapon := session.item_instance(weapon_id)
	if weapon.durability > 0:
		assert(session.damage_item_durability(weapon_id, weapon.durability) > 0)
	assert(session.item_instance(weapon_id).durability == 0)
	var spare_index := session.inventory_slot_ids().find("sword")
	assert(session.inventory_instance_id(spare_index) == spare_id)
	assert(session.transfer_inventory_item("bag", spare_index, "equipment", "main_hand"))
	assert(session.inventory_instance_id(spare_index) == weapon_id)
	var repair := session.preview_item_repair(weapon_id)
	assert(repair.restored > 0 and session.repair_item_durability(weapon_id) == repair.restored)
	assert(session.item_instance(weapon_id).durability_limit == repair.target_maximum)
	assert(session.enter_map(first))
	assert(session.energy_source_remaining(first.entities_at(4, 2)[0]) == 0)
	assert(session.enter_map(second))
	assert(session.energy_source_remaining(second.entities_at(4, 2)[0]) == 1)
	before = session.party_state_snapshot()
	assert(store.save_game(session, maps), store.last_error)
	var restored := store.load_game(maps)
	assert(restored != null and JSON.parse_string(JSON.stringify(restored.party_state_snapshot())) == JSON.parse_string(JSON.stringify(before)))
	assert(restored.energy_source_remaining(second.entities_at(4, 2)[0]) == 1)
	if restart:
		_check_restart(store, maps, restored.progress_snapshot())
	for file in [ProgressSaveStore.SAVE_FILE, ProgressSaveStore.BACKUP_FILE]:
		DirAccess.remove_absolute(store.directory.path_join(file))
	DirAccess.remove_absolute(store.directory)
	return totals


func _fight(session: GameSession, totals: Dictionary) -> void:
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).status == GameActionResult.Status.BATTLE_STARTED)
	var combat := session.active_combat
	assert(session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE)).accepted)
	for turn_index in range(TURN_LIMIT):
		var prepared := session.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT))
		if prepared.battle_finished:
			break
		var actor_id := prepared.battle_next_actor
		var state := combat.battle_state
		var actor := state.get_participant(actor_id)
		var ability_id := ""
		var target_id := ""
		if actor_id in state.hero_ids():
			var special: String = actor.personal_ability_ids[0]
			if AbilityCatalog.round_hero_unavailable_reason(actor, special).is_empty():
				ability_id = special
			else:
				ability_id = AbilityCatalog.equipped_weapon_ability_id(actor)
				if ability_id.is_empty():
					ability_id = AbilityCatalog.UNARMED_ABILITY_ID
				assert(AbilityCatalog.get_ability(ability_id).resource_cost("energy") == 0)
				totals.free_attacks += 1
			var targets := state.create_context().target_ids(actor_id, AbilityCatalog.get_ability(ability_id))
			assert(not targets.is_empty())
			target_id = targets[0]
		var result := session.execute(GameAction.battle_turn(target_id, ability_id))
		assert(result.accepted, str(result.battle_result))
		totals.turns += 1
		for event: Dictionary in result.battle_result.get("events", []):
			if event.get("actor_id", "") in state.hero_ids():
				if event.type == "weapon_wear":
					totals.weapon_loss += int(event.amount)
					if event.amount > 0 and event.durability_after == 0:
						totals.breaks += 1
				elif event.type == "resource_spent" and event.get("resource_id", "") == "energy":
					totals.energy_spent += int(event.amount)
			if event.type == "attack" and event.get("target_id", "") in state.hero_ids():
				var wear: Dictionary = event.get("armor_wear", {})
				totals.armor_loss += int(wear.get("amount", 0))
				if int(wear.get("amount", 0)) > 0 and wear.get("durability_after", -1) == 0:
					totals.breaks += 1
				if not str(event.get("shield_broken", "")).is_empty():
					totals.breaks += 1
		if result.battle_finished:
			break
	assert(combat.is_victory and session.party.size() == HEROES.size(), "Route combat failed or exceeded turn limit")
	totals.wins += 1
	totals.trace.append({"events": combat.battle_state.events.duplicate(true), "rng": combat.battle_state.rng.state})


func _restore(session: GameSession, totals: Dictionary) -> void:
	var fountain: Dictionary = session.map_data.entities_at(4, 2)[0]
	var before := session.energy_source_remaining(fountain)
	var total_energy := 0
	for member in session.party:
		total_energy += member.energy
	var request := session.execute(GameAction.interact_energy_source(fountain.id))
	assert(request.accepted)
	assert(session.execute(GameAction.choose(request.interaction_id, "restore_energy")).accepted)
	var restored := -total_energy
	for member in session.party:
		restored += member.energy
		assert(member.energy <= member.definition.max_energy)
	assert(restored > 0 and session.energy_source_remaining(fountain) == before - 1)
	totals.energy_restored += restored


func _check_restart(store: ProgressSaveStore, maps: Dictionary, expected: Dictionary) -> void:
	var fixture_path := store.directory.path_join("restart.json")
	var records: Array[Dictionary] = []
	for map in maps.values():
		records.append(map.to_dict())
	var fixture := FileAccess.open(fixture_path, FileAccess.WRITE)
	assert(fixture != null)
	fixture.store_string(JSON.stringify({"maps": records, "expected": expected}))
	fixture.close()
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--quit-after", "600", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_durability_energy_adventure.gd", "--", "reload", store.directory], output, true)
	DirAccess.remove_absolute(fixture_path)
	var log_text := "".join(output)
	assert(exit_code == 0 and log_text.contains("Restarted process: OK") and not log_text.contains("SCRIPT ERROR"), log_text)


func _verify_restarted_process(directory: String) -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("restart.json")))
	var maps := {}
	for record in fixture.maps:
		var dungeon := DungeonMap.from_dict(record)
		assert(dungeon != null)
		maps[dungeon.map_id] = dungeon
	var store := ProgressSaveStore.new(directory)
	var restored := store.load_game(maps)
	if restored == null:
		push_error(store.last_error)
		quit(1)
		return
	if JSON.parse_string(JSON.stringify(restored.progress_snapshot())) != fixture.expected:
		push_error("Restarted progress differs from saved state")
		quit(1)
		return
	print("Restarted process: OK")
	quit()


func _test_signatures(source: DungeonMap) -> void:
	var reloaded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(source.to_dict())))
	assert(reloaded != null)
	var signature := ProgressSnapshotCodec.map_signature(source)
	assert(signature == ProgressSnapshotCodec.map_signature(reloaded))
	var session := GameSession.start_for(source)
	var snapshot := session.progress_snapshot()
	for map in [source, reloaded]:
		var legacy := JSON.stringify({"width": map.width, "height": map.height, "terrain": map.terrain, "entities": map.entities}).sha256_text()
		assert(ProgressSnapshotCodec.matches_map_signature(source, legacy))
		assert(ProgressSnapshotCodec.matches_map_signature(reloaded, legacy))
		snapshot.floors[source.map_id].map_signature = legacy
		assert(GameSession.from_progress_snapshot(snapshot, {source.map_id: source}) != null)
		assert(GameSession.from_progress_snapshot(snapshot, {source.map_id: reloaded}) != null)
	var changed: Dictionary = reloaded.entities_at(4, 2)[0]
	changed.properties["uses"] = 7
	assert(not ProgressSnapshotCodec.matches_map_signature(reloaded, signature))
	snapshot.floors[source.map_id].map_signature = signature
	assert(GameSession.from_progress_snapshot(snapshot, {source.map_id: reloaded}) == null)


func _profile_values(paths: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for path in paths:
		var resource := load(path) as Resource
		var values := {}
		for property in resource.get_property_list():
			if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				values[property.name] = resource.get(property.name)
		result.append(values)
	return result


func _test_exhausted_route(dungeon: DungeonMap) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var session := GameSession.start_for_party(dungeon, HEROES, false, rng)
	for item_id in ["sword", "shield", "armor_iron_cuirass"]:
		assert(session._receive_item(item_id, 1) == 1)
	for slot_id in ["main_hand", "off_hand", "body"]:
		var id := session.equipment_instance_id(slot_id)
		var instance := session.item_instance(id)
		assert(session.damage_item_durability(id, instance.durability) > 0)
	for member in session.party:
		member.energy = 0
	var totals := _metrics()
	totals["trace"] = []
	_fight(session, totals)
	assert(totals.wins == 1 and totals.free_attacks > 0 and totals.energy_spent == 0)
	for member in session.party:
		assert(member.energy == 0)
	for slot_id in ["main_hand", "off_hand", "body"]:
		assert(session.item_instance(session.equipment_instance_id(slot_id)).durability == 0)
	_restore(session, totals)
	assert(totals.energy_restored > 0)
