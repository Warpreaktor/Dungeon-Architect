extends SceneTree


func _initialize() -> void:
	var first_id: String = "skeleton"
	var second_id: String = "hunter"
	var party: Array[String] = [first_id, second_id, first_id, "lobar"]
	var dungeon := DungeonMap.create_blank()
	var start := Vector2i(2, 2)
	var monster_cell := start + Vector2i.RIGHT
	assert(dungeon.place_entity("player_spawn", start.x, start.y))
	assert(dungeon.place_entity("monster", monster_cell.x, monster_cell.y, {"monster_id": first_id}))
	var entity: Dictionary = dungeon.entities_at(monster_cell.x, monster_cell.y)[0]
	var entity_id: String = str(entity["id"])
	assert(DungeonMap.monster_party_ids(entity) == [first_id])
	assert(not dungeon.set_monster_party(entity_id, []))
	assert(not dungeon.set_monster_party(entity_id, [first_id, "invalid_monster_id"]))
	assert(not dungeon.set_monster_party(entity_id, [first_id, second_id, first_id, second_id, first_id]))
	assert(not dungeon.set_monster_party(entity_id, [first_id, "rabbit_symbiont"]))
	assert(not dungeon.set_monster_party(entity_id, [first_id, "rabbit_cadaver"]))
	assert(dungeon.set_monster_party(entity_id, party))
	assert(not dungeon.set_monster_party(entity_id, party))
	assert(DungeonMap.monster_party_ids(entity) == party)
	assert(str(entity["properties"]["monster_id"]) == first_id)
	assert(dungeon.set_monster_loot(entity_id, ["gold"], 1))
	var loot: Array[String] = DungeonMap.monster_loot_contents(entity)
	var serialized: String = JSON.stringify(dungeon.to_dict())
	var restored: DungeonMap = DungeonMap.from_dict(JSON.parse_string(serialized))
	assert(restored != null)
	var restored_entity: Dictionary = restored.entities_at(monster_cell.x, monster_cell.y)[0]
	assert(DungeonMap.monster_party_ids(restored_entity) == party)
	assert(DungeonMap.monster_loot_contents(restored_entity) == loot)
	assert(DungeonMap.monster_item_quantities(restored_entity) == {"gold": 1})
	assert(DungeonMap.monster_gold_amount(restored_entity) == 1)
	var canonical := JSON.stringify(restored.to_dict())
	assert(JSON.parse_string(canonical) == JSON.parse_string(serialized))
	assert(JSON.stringify(DungeonMap.from_dict(JSON.parse_string(canonical)).to_dict()) == canonical)
	var play: GameSession = GameSession.start_for(restored)
	assert(not play.move_by(Vector2i.RIGHT.x, Vector2i.RIGHT.y))
	assert(play.has_pending_encounter())
	var definitions: Array[MonsterDefinition] = play.pending_monster_definitions()
	assert(definitions.size() == DungeonMap.monster_party_ids(restored_entity).size())
	assert(definitions[0].monster_id == first_id)
	assert(definitions[1].monster_id == second_id)
	assert(definitions[2].monster_id == first_id and definitions[3].monster_id == "lobar")
	var battle: CombatSession = CombatSession.for_encounter(definitions, play.hero)
	assert(battle != null)
	assert(battle.battle_state.enemy_ids().size() == definitions.size())
	assert(battle.battle_state.get_participant(battle.battle_state.support_enemy_id) != null)
	assert(dungeon.set_monster_party(entity_id, [first_id]))
	assert(not entity["properties"].has("monster_ids"))
	assert(DungeonMap.monster_party_ids(entity) == [first_id])
	var legacy: DungeonMap = DungeonMap.from_dict(JSON.parse_string(JSON.stringify(dungeon.to_dict())))
	assert(legacy != null)
	assert(DungeonMap.monster_party_ids(legacy.entities_at(monster_cell.x, monster_cell.y)[0]) == [first_id])
	_test_party_orders()
	print("Monster encounter party: OK")
	quit()


func _test_party_orders() -> void:
	var ids: Array[String] = ["skeleton", "fallen_hero", "lost_spirit", "hunter"]
	var tiers: Array[int] = [1, 2, 3, 1]
	var checked := 0
	for length in range(1, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS + 1):
		for code in range(int(pow(ids.size(), length))):
			var party: Array[String] = []
			var representative := ""
			var max_tier := 0
			var digits := code
			for _index in range(length):
				var digit := digits % ids.size()
				digits = floori(float(digits) / ids.size())
				party.append(ids[digit])
				if tiers[digit] > max_tier:
					max_tier = tiers[digit]
					representative = ids[digit]
			var before := party.duplicate()
			var chosen := MonsterCatalog.strongest_by_tier(party)
			assert(chosen.monster_id == representative, str(party))
			assert(chosen.tier == max_tier and party == before)
			var entity := {"properties": {"monster_id": party[0], "monster_ids": party.slice(1)}}
			assert(MonsterCatalog.map_representative(entity) == chosen)
			assert(DungeonMap.monster_party_ids(entity) == before)
			checked += 1
	assert(checked == 340)
	print("Monster party order combinations: ", checked)
