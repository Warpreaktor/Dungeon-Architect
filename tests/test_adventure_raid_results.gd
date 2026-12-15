extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _summary() -> Dictionary:
	var ids := HeroCatalog.list_ids()
	var members: Array[HeroState] = [HeroState.new(HeroCatalog.get_hero(ids[0])), HeroState.new(HeroCatalog.get_hero(ids[1]))]
	var data := AdventureRaidStatistics.begin("awards", members, 0)
	AdventureRaidStatistics.add_hero(data, members[0], "damage_dealt", 123)
	AdventureRaidStatistics.add_hero(data, members[1], "damage_dealt", 123)
	AdventureRaidStatistics.add_hero(data, members[0], "dodges", 7)
	AdventureRaidStatistics.add_hero(data, members[1], "block_absorbed", 40)
	AdventureRaidStatistics.add_hero(data, members[1], "kills", 3)
	AdventureRaidStatistics.add_gold(data, 25)
	data.monsters_defeated = 3
	var map_ref := DungeonMap.create_blank(8, 8)
	map_ref.display_name = "Катакомбы награждения"
	var living: Array[HeroState] = [members[0]]
	var fallen: Array[HeroState] = [members[1]]
	members[1].health = 0
	return AdventureRaidStatistics.summary(data, map_ref, {"revealed": [[true, false]]}, living, fallen, 3, "tier_1", {})


func _run() -> void:
	var summary := _summary()
	assert(AdventureRaidStatistics.valid_summary(summary))
	var catalog := load("res://data/adventure/raid_awards.tres") as AdventureRaidAwards
	var results := catalog.evaluate(summary)
	assert(results.size() == 4)
	assert(results[0].title == "Мощь подземелья" and results[0].value == 123 and results[0].winners.size() == 2)
	assert(results[1].counter == "dodges" and not results[1].winners[0].fallen)
	assert(results[2].counter == "kills" and results[2].winners[0].fallen)
	assert(results[3].counter == "block_absorbed" and results[3].winners[0].fallen)
	var reversed := summary.duplicate(true)
	reversed.heroes.clear()
	var keys: Array = summary.heroes.keys()
	keys.reverse()
	for id in keys:
		reversed.heroes[id] = summary.heroes[id]
	assert(catalog.evaluate(reversed) == results)
	var seen_heroes := {}
	var seen_counters := {}
	for raid in range(1, 101):
		var selected := catalog.select_for_raid(summary, raid)
		assert(selected.winners.size() == 1)
		assert(catalog.select_for_raid(reversed, raid) == selected)
		assert(catalog.select_for_raid(JSON.parse_string(JSON.stringify(summary)), raid) == selected)
		var eligible := false
		for nomination in results:
			if nomination.counter == selected.counter and nomination.winners.has(selected.winners[0]):
				eligible = true
		assert(eligible)
		seen_heroes[selected.winners[0].instance_id] = true
		seen_counters[selected.counter] = true
	assert(seen_heroes.size() == 2 and seen_counters.size() == results.size())
	var solo := summary.duplicate(true)
	for id in solo.heroes.keys():
		if solo.heroes[id].fallen:
			solo.heroes.erase(id)
	solo.heroes_lost = 0
	assert(AdventureRaidStatistics.valid_summary(solo))
	assert(catalog.evaluate(solo).is_empty() and catalog.select_for_raid(solo, 7).is_empty())
	var empty := summary.duplicate(true)
	for entry in empty.heroes.values():
		for counter in AdventureRaidStatistics.HERO_COUNTERS:
			entry[counter] = 0
	assert(catalog.evaluate(empty).is_empty() and catalog.evaluate({}).is_empty())
	var view := (load("res://scenes/adventure_raid_results.tscn") as PackedScene).instantiate() as AdventureRaidResults
	root.add_child(view)
	view.present(7, summary, null)
	assert(view.visible and view._heading.text.contains("7"))
	assert(view._metrics.get_child_count() == 4 and view._awards_grid.get_child_count() == 1)
	assert(view._awards_heading.visible and view._awards_grid.visible)
	var captions: Array[String] = []
	for panel in view._metrics.get_children():
		captions.append(panel.get_child(0).get_child(1).text)
	assert(captions == ["Исследовано клеток", "Побеждено противников", "Обезврежено ловушек", "Погибло героев"])
	var selected := catalog.select_for_raid(summary, 7)
	assert(view._awards_grid.get_child(0).get_child(0).get_child(0).text == selected.title)
	assert(view._awards_grid.get_child(0).get_child(0).get_child_count() == 3)
	assert(not view._partial.visible and not view._error.visible)
	for dimensions in [Vector2i(1280, 800), Vector2i(640, 360), Vector2i(360, 640), Vector2i(600, 900)]:
		root.size = dimensions
		view.size = Vector2(dimensions)
		await process_frame
		await process_frame
		assert(view._footer.get_global_rect().end.y <= view.size.y + 1)
		assert(view._footer.get_global_rect().end.x <= view.size.x + 1)
		assert(view._scroll.size.y > 0)
		assert(view._metrics.columns == (2 if view.size.x >= 480 else 1))
		assert(view._awards_grid.columns == 1)
		assert(view._continue.size.x > 0 and view._leave.size.x > 0)
	view.present(8, solo, null)
	assert(view._metrics.get_child_count() == 4 and not view._awards_heading.visible and not view._awards_grid.visible)
	assert(view._awards_grid.get_child_count() == 0)
	view.present(8, empty, null)
	assert(not view._awards_heading.visible and view._awards_grid.get_child_count() == 0)
	empty.partial = true
	view.present(8, empty, null)
	assert(view._partial.visible)
	view.present(8, {}, DungeonMap.create_blank(8, 8))
	assert(view._metrics.get_child_count() == 0 and view._partial.visible and not view._awards_heading.visible)
	view.present_expedition({"statistics": {"achievement_ids": ["first_raid"], "gold_found": 25}})
	assert(view._awards_heading.visible and view._awards_grid.visible and view._awards_grid.get_child_count() == 1)
	assert(view._history_heading.visible and not view._continue.visible)
	view.present(7, summary, null)
	assert(not view._history_heading.visible and view._continue.visible)
	assert(view._awards_grid.get_child(0).get_child(0).get_child(0).text == selected.title)
	view.queue_free()
	await process_frame
	print("Adventure raid results: single random award, solo and tied heroes, stable selection, metrics and responsive layout OK")
	quit()
