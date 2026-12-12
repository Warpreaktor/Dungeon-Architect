extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var original: Array[String] = ["varg", "petushan", "burolom", "luma"]
	var slots := PartyFormation.slots(original)
	PartyFormation.swap(slots, 0, 3)
	assert(slots == ["luma", "petushan", "burolom", "varg"])
	PartyFormation.swap(slots, 0, 2)
	assert(slots == ["burolom", "petushan", "luma", "varg"])
	PartyFormation.swap(slots, 0, 2)
	PartyFormation.swap(slots, 0, 1)
	assert(slots == ["petushan", "luma", "burolom", "varg"])
	var sparse: Array[String] = ["", "", "", "varg"]
	assert(PartyFormation.first_free(sparse) == 0)
	assert(PartyFormation.members(sparse) == ["varg"])
	assert(PartyFormation.occupied_slots(sparse) == sparse)
	var picker := load("res://scenes/hero_selection.tscn").instantiate() as HeroSelection
	root.add_child(picker)
	picker._catalog.hero_add_requested.emit("varg")
	picker._catalog.hero_add_requested.emit("petushan")
	assert(picker.selected_party() == ["varg", "petushan"])
	picker._move_to_party("varg", 3)
	assert(picker.selected_party() == ["", "petushan", "", "varg"])
	assert(picker._party_bar.portraits[3].texture == HeroCatalog.get_hero("varg").portrait)
	picker._move_to_party("varg", 1)
	assert(picker.selected_party() == ["", "varg", "", "petushan"])
	picker.queue_free()
	var editor := EditorTestHeroPanel.new()
	root.add_child(editor)
	editor.select_party(sparse)
	assert(editor.selected_party() == sparse)
	assert(editor._party_portraits[0].texture == null)
	assert(editor._party_portraits[3].texture == HeroCatalog.get_hero("varg").portrait)
	editor._swap_party(3, 0)
	assert(editor.selected_party() == ["varg"])
	editor._swap_party(0, 3)
	assert(editor.selected_party() == sparse)
	editor.queue_free()
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(dungeon, sparse)
	assert(session != null and session.party.size() == 1)
	assert(session.party[0].formation_slot == 3)
	assert(session.hero == session.party[0])
	var shell := GameSession._forecast_shell()
	assert(shell.restore_party_state(session.party_state_snapshot()))
	assert(shell.party[0].formation_slot == 3)
	var chosen: Array[String] = ["", "petushan", "", "varg"]
	var group := GameSession.start_for_party(dungeon, chosen)
	assert(group != null and group.party.size() == 2)
	assert(group.party[0].formation_slot == 1 and group.party[1].formation_slot == 3)
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), group.hero, null, 123, group.party_members())
	var view := load("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, group.hero)
	await process_frame
	await process_frame
	var cards: Array[Control] = []
	for child in view._hero_party.get_children():
		if child is PanelContainer:
			cards.append(child)
	assert(cards.size() == 4)
	assert(cards[1] == view._hero_party.get_node("HeroCard"))
	assert(cards[3] == view._extra_hero_views["hero_2"])
	assert(not cards[0].visible and not cards[2].visible)
	view.queue_free()
	await process_frame
	print("Party formation slots: OK")
	quit()
