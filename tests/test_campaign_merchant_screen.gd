extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not predicate.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true


func _edit(canvas: DungeonCanvas, cell: Vector2i) -> void:
	canvas._edit_at(canvas.camera_offset + (Vector2(cell) + Vector2(0.5, 0.5)) * DungeonCanvas.TILE_SIZE * canvas.zoom, false)
	canvas.finish_edit_stroke()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Control = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var data := DungeonMap.create_blank(8, 8)
	data.map_id = "merchant_screen"
	assert(data.place_entity("player_spawn", 2, 2))
	assert(data.place_entity("stairs_down", 5, 2))
	editor._set_map(data)
	var canvas: DungeonCanvas = editor._canvas
	var button: Button = editor._palette_buttons["merchant"]
	assert(button.icon == DungeonCanvas.MERCHANT_TEXTURE)
	button.pressed.emit()
	assert(canvas.selected_tool == "merchant")
	_edit(canvas, Vector2i(3, 2))
	assert(editor.map_data.find_entity_position("merchant") == Vector2i(3, 2))
	_edit(canvas, Vector2i(4, 4))
	assert(editor.map_data.entities_at(4, 4).is_empty())
	editor._undo_edit()
	assert(editor.map_data.find_entity_position("merchant") == Vector2i(-1, -1))
	editor._redo_edit()
	assert(editor.map_data.find_entity_position("merchant") == Vector2i(3, 2))
	data = editor.map_data
	var original := JSON.stringify(data.to_dict())
	editor._start_play_mode()
	assert(editor.is_play_mode and editor.game_session.is_editor_test)
	editor.game_session.gold = 5000
	editor._try_move_player(1, 0)
	assert(await _until(func() -> bool: return editor._game_dialogue.visible))
	editor._game_dialogue._confirmation.get_ok_button().pressed.emit()
	assert(await _until(func() -> bool: return (is_instance_valid(editor._inventory_view) and editor._inventory_view.visible)))
	assert(editor.game_session._autosave == null)
	var test_offer: Dictionary = editor.game_session._merchant_shop.stock[0]
	var test_quote := ShopTradeService.buy_quote(editor.game_session, "stock", test_offer.id)
	assert(test_quote.available)
	editor._inventory_view._buy_offer("stock", test_offer.id)
	assert(editor.game_session.gold == 5000 - test_quote.price)
	editor._inventory_view._close_button.pressed.emit()
	editor._stop_play_mode()
	assert(not editor.is_play_mode and editor.game_session == null and JSON.stringify(data.to_dict()) == original)
	editor.queue_free()
	await process_frame
	var session := GameSession.start_for(data)
	session.gold = 5000
	var game: Control = load("res://scenes/editor.tscn").instantiate()
	storage.configure(game)
	assert(game.configure_for_resume(session))
	root.add_child(game)
	await process_frame
	game._try_move_player(1, 0)
	assert(await _until(func() -> bool: return game._game_dialogue.visible))
	var dialogue: GameDialogueView = game._game_dialogue
	assert(dialogue._text.text == "Хотите посетить магазин?")
	assert(dialogue._enter_portal_button.text == "Да" and dialogue._cancel_button.text == "Нет")
	dialogue._confirmation.get_close_button().pressed.emit()
	assert(not dialogue.visible and not (is_instance_valid(game._inventory_view) and game._inventory_view.visible) and not session.merchant_shop_open)
	assert(session.player_pos == Vector2i(3, 2))
	game._try_move_player(-1, 0)
	assert(await _until(func() -> bool: return session.player_pos == Vector2i(2, 2) and not game._canvas.is_player_moving()))
	game._try_move_player(1, 0)
	assert(await _until(func() -> bool: return dialogue.visible))
	dialogue._confirmation.get_ok_button().pressed.emit()
	assert(await _until(func() -> bool: return (is_instance_valid(game._inventory_view) and game._inventory_view.visible)))
	var view: InventoryView = game._inventory_view
	assert(view._shop_mode and not view._shop_footer.visible and view._close_button.text == "Выйти")
	assert(not game._movement_input_allowed() and session.merchant_shop_open)
	for dimensions in [Vector2i(640, 360), Vector2i(360, 640), Vector2i(600, 900), Vector2i(1280, 800), Vector2i(1920, 1080)]:
		root.size = dimensions
		for frame in range(5):
			await process_frame
		assert(root.get_visible_rect().grow(1).encloses(view._card.get_global_rect()))
		assert(root.get_visible_rect().grow(1).encloses(view._close_button.get_global_rect()))
	var offer: Dictionary = session._merchant_shop.stock[0]
	var quote := ShopTradeService.buy_quote(session, "stock", offer.id)
	var gold := session.gold
	assert(quote.available)
	view._buy_offer("stock", offer.id)
	assert(session.gold == gold - quote.price)
	view._close_button.pressed.emit()
	assert(not session.merchant_shop_open and not view.visible and not dialogue.visible)
	assert(session.player_pos == Vector2i(3, 2) and game._movement_input_allowed())
	game._try_move_player(1, 0)
	assert(await _until(func() -> bool: return session.player_pos == Vector2i(4, 2) and not game._canvas.is_player_moving()))
	assert(JSON.stringify(data.to_dict()) == original)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
		audio.stop_ambience(0.0)
	game.queue_free()
	for frame in range(5):
		await process_frame
	storage.cleanup()
	print("Campaign merchant screen: editor, undo/redo, dialogue, trade and return OK")
	quit()
