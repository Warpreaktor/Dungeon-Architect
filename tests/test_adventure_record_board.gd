extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _record(difficulty: String, count: int, width: int, kills: int) -> Dictionary:
	var id := PlaythroughIdentity.create("expedition_")
	var history: Array[Dictionary] = []
	for index in range(count):
		history.append({"raid_number": index + 1, "map_id": "map_%d" % index, "difficulty_id": difficulty,
			"statistics": {"width": width, "height": 8, "map_name": "Архив %d" % index, "tier_id": "tier_1"}})
	return {"record_version": 1, "expedition_id": id, "expedition_name": "Орден дырявого щита", "stage": ExpeditionState.RESULT,
		"completed_count": count, "history": history, "difficulty_id": difficulty, "selected_difficulty_id": difficulty,
		"ended_at": 1700000000, "statistics": {"monsters_defeated": kills, "achievement_ids": ["first_raid"]}}


func _write(store: ProgressSaveStore, record: Dictionary) -> void:
	var file := FileAccess.open(store.adventure_result_path(record.expedition_id), FileAccess.WRITE)
	assert(file != null)
	file.store_string(ProgressSaveStore.serialize_checked(record))
	file.close()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var store := ProgressSaveStore.new("user://record_board_%d" % Time.get_ticks_usec())
	assert(DirAccess.make_dir_recursive_absolute(store.directory.path_join(ProgressSaveStore.RESULTS_DIRECTORY)) == OK)
	var difficulties := AdventureProfile.default_profile().difficulty_settings.profiles
	var difficulty := difficulties[0].difficulty_id
	var best := _record(difficulty, 3, 8, 0)
	var area := _record(difficulty, 2, 32, 0)
	var kills := _record(difficulty, 2, 16, 50)
	var tie := _record(difficulty, 2, 16, 50)
	var worse := _record(difficulty, 2, 16, 49)
	if kills.expedition_id < tie.expedition_id:
		kills.ended_at = 1800000000
		tie.ended_at = 1600000000
	else:
		kills.ended_at = 1600000000
		tie.ended_at = 1800000000
	for record in [best, area, kills, tie, worse]:
		_write(store, record)
	for index in range(32):
		_write(store, _record(difficulty, 1, 8, index))
	for index in range(1, difficulties.size()):
		_write(store, _record(difficulties[index].difficulty_id, 100, 8, 1000))
	var mixed := _record(difficulty, 1, 8, 0)
	mixed.selected_difficulty_id = difficulties[1].difficulty_id
	_write(store, mixed)
	var active := GameSession.create_adventure(null, 123, difficulty)
	assert(store.save_game(active, {}, 1))
	var rows := store.list_adventure_results()
	var ranked := AdventureRecordRanking.category(rows, difficulty)
	assert(ranked.size() == 37 and ranked[0].expedition_id == best.expedition_id and ranked[1].expedition_id == area.expedition_id)
	assert(ranked[2].place == 3 and ranked[3].place == 3 and ranked[4].place == 5)
	assert(ranked[4].expedition_id == worse.expedition_id and ranked[2].expedition_id < ranked[3].expedition_id)
	assert(AdventureRecordRanking.compare(ranked[2], ranked[3]) == 0)
	assert(ranked[2].ended_at > ranked[3].ended_at)
	rows.reverse()
	assert(AdventureRecordRanking.category(rows, difficulty) == ranked)
	assert(not rows[0].has("place"))
	assert(AdventureRecordRanking.category(rows, "")[0].place == 0)
	var menu := load("res://scenes/main_menu.tscn").instantiate() as MainMenu
	menu._save_store = store
	root.add_child(menu)
	await menu.transition_finished
	menu._open_mode_menu(PlaythroughCategory.CAMPAIGN)
	assert(not menu.get_node("%RecordsButton").visible)
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	assert(menu.get_node("%RecordsButton").visible)
	menu.get_node("%RecordsButton").pressed.emit()
	var board := menu._record_board
	assert(board.visible and not menu._safe_area.visible and board._filter.item_count == difficulties.size() + 1)
	assert(board._rows.get_child_count() == board.PAGE_SIZE and board._ranked.size() == 37)
	board._next.pressed.emit()
	assert(board._page == 1 and board._rows.get_child_count() == 7)
	board._previous.pressed.emit()
	board._rows.get_child(0).pressed.emit()
	assert(board._details.visible and not board._layout.visible)
	assert(board._details._map_name.text == best.expedition_name and board._details._history_text.text.contains("Архив 2"))
	assert(board._details._awards_grid.get_child_count() == 1 and not board._details._continue.visible)
	assert(board._details._awards_grid.get_child(0).get_child(0).get_child(0).text == AdventureExpeditionStatistics.AWARDS.definition("first_raid").title)
	for dimensions in [Vector2i(640, 360), Vector2i(360, 640), Vector2i(1280, 800)]:
		root.size = dimensions
		for frame in range(5):
			await process_frame
		assert(board._details._scroll.size.y > 0)
		assert(Rect2(Vector2.ZERO, Vector2(dimensions)).grow(1.0).encloses(board._details._leave.get_global_rect()))
	board._details._leave.pressed.emit()
	for dimensions in [Vector2i(640, 360), Vector2i(360, 640), Vector2i(1280, 800)]:
		root.size = dimensions
		for frame in range(5):
			await process_frame
		assert(board._scroll.size.y > 0)
		assert(Rect2(Vector2.ZERO, Vector2(dimensions)).grow(1.0).encloses(board._back.get_global_rect()))
	assert(board._layout.visible and not board._details.visible and board._page == 0)
	for index in range(1, difficulties.size()):
		board._filter.select(index)
		board._filter.item_selected.emit(index)
		assert(board._ranked.size() == 1 and board._ranked[0].place == 1)
	board._rows.get_child(0).pressed.emit()
	assert(board._details._history_text.text.contains("Архив 99"))
	board._details._leave.pressed.emit()
	board._filter.select(difficulties.size())
	board._filter.item_selected.emit(difficulties.size())
	assert(board._ranked.size() == 1 and board._ranked[0].place == 0)
	board._back.pressed.emit()
	assert(not board.visible and menu._safe_area.visible)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await create_timer(0.25).timeout
	print("Expedition ranking, ties, categories, pagination, archive, details and responsive menu OK")
	quit()
