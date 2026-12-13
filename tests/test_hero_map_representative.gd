extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	var ids: Array[String] = ["varg", "petushan", "burolom", "luma"]
	var session := GameSession.start_for_party(map, ids)
	assert(session != null)
	assert(session.hero == session.party[0])
	assert(session.map_party_representative() == session.party[3])
	assert(PartyFormation.swap_members(session.party, 0, 3))
	assert(session.party[0].formation_slot == 3)
	assert(session.party[3].formation_slot == 0)
	assert(session.map_party_representative() == session.party[0])
	var canvas := DungeonCanvas.new()
	root.add_child(canvas)
	canvas.set_game_session(session)
	assert(canvas._player_rig_scene == session.party[0].definition.map_rig_scene)
	assert(PartyFormation.swap_members(session.party, 3, 2))
	assert(session.map_party_representative() == session.party[2])
	canvas._sync_player_animation()
	assert(canvas._player_rig_scene == session.party[2].definition.map_rig_scene)
	canvas.queue_free()
	await process_frame
	var solo := GameSession.start_for_party(map, ["", "", "", "varg"])
	assert(solo != null)
	assert(solo.map_party_representative() == solo.hero)
	assert(solo.hero.formation_slot == 3)
	assert(PartyFormation.swap_members(solo.party, 3, 0))
	assert(solo.map_party_representative() == solo.hero)
	assert(solo.hero.formation_slot == 0)
	print("Hero map representative: OK")
	quit()
