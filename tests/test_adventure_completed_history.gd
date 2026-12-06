extends SceneTree


func _initialize() -> void:
	var state := ExpeditionState.create(512)
	assert(state._confirm_difficulty("quiet_descent"))
	var member := HeroState.new(HeroCatalog.get_hero(HeroCatalog.DEFAULT_HERO_ID), false)
	var members: Array[HeroState] = [member]
	var fallen: Array[HeroState] = []
	for number in range(1, 4):
		var dungeon := DungeonMap.create_blank(8 * number, 8)
		dungeon.map_id = "history_%d" % number
		dungeon.display_name = "Лабиринт %d" % number
		var mask: Array = []
		for y in range(dungeon.height):
			var row := []
			row.resize(dungeon.width)
			row.fill(false)
			mask.append(row)
		var summary := AdventureRaidStatistics.summary(AdventureRaidStatistics.begin(dungeon.map_id, members, 0), dungeon, {"revealed": mask}, members, fallen, 0, "tier_1", {"theme_id": "crypt", "architecture_id": "rooms"})
		state._stage = ExpeditionState.EXPLORATION
		state._selected_map = dungeon.to_dict()
		state._selected_difficulty_id = state.difficulty_id
		assert(state._credit(summary))
		assert(not state._credit(summary))
		state._compact_credit()
		assert(state._next_raid())
	var snapshot := state.to_snapshot()
	var restored := ExpeditionState.from_snapshot(JSON.parse_string(JSON.stringify(snapshot)))
	assert(restored != null and restored.completed_count == 3)
	var details := restored.completed_history()
	assert(details[2].map_id == "history_3" and details[2].map_name == "Лабиринт 3")
	assert(details[2].width == 24 and details[2].height == 8 and details[2].area == 192)
	assert(details[2].tier_id == "tier_1" and details[2].theme_id == "crypt" and details[2].architecture_id == "rooms")
	assert(details[2].result == "completed" and not details[2].has("difficulty_id"))
	assert(AdventureExpeditionStatistics.collect(restored).completed_area == 384)
	details[2].map_id = "changed"
	assert(restored.completed_history()[2].map_id == "history_3")
	var invalid := snapshot.duplicate(true)
	invalid.history[1].map_id = invalid.history[0].map_id
	assert(ExpeditionState.from_snapshot(invalid) == null)
	invalid = snapshot.duplicate(true)
	invalid.history[1].result = "defeated"
	assert(ExpeditionState.from_snapshot(invalid) == null)
	invalid = snapshot.duplicate(true)
	invalid.history[1].raid_number = 8
	assert(ExpeditionState.from_snapshot(invalid) == null)
	var legacy := snapshot.duplicate(true)
	legacy.history[0].erase("result")
	legacy.history[0].statistics = {"steps": 4}
	restored = ExpeditionState.from_snapshot(legacy)
	assert(restored != null and restored.completed_count == 3)
	assert(restored.completed_history()[0].statistics_partial and not restored.completed_history()[0].has("width"))
	assert(restored.history[0].result == "completed")
	print("Completed history: ordered records, metadata, isolation, migration and invalid record rejection OK")
	quit()
