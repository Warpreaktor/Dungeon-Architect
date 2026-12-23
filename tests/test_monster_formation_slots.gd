extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var entity: Dictionary = dungeon.entities_at(3, 2)[0]
	var entity_id: String = entity["id"]
	assert(DungeonMap.monster_party_slots(entity) == ["skeleton", "", "", ""])
	var positions: Array[String] = ["", "skeleton", "", "lost_spirit"]
	assert(dungeon.set_monster_party(entity_id, positions))
	assert(not dungeon.set_monster_party(entity_id, positions))
	assert(DungeonMap.monster_party_slots(entity) == positions)
	assert(DungeonMap.monster_party_ids(entity) == ["skeleton", "lost_spirit"])
	assert(MonsterCatalog.map_representative(entity).monster_id == "lost_spirit")
	var copy := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(dungeon.to_dict())))
	assert(copy != null)
	var stored: Dictionary = copy.entities_at(3, 2)[0]
	assert(DungeonMap.monster_party_slots(stored) == positions)
	var duplicate_slots: Array[String] = ["skeleton", "", "", "skeleton"]
	assert(dungeon.set_monster_party(entity_id, duplicate_slots))
	assert(DungeonMap.monster_party_ids(entity) == ["skeleton", "skeleton"])
	assert(DungeonMap.monster_party_slots(entity) == duplicate_slots)
	var popup: ChestContentsPopup = load("res://scenes/ui/editor/popups/chest_contents_popup.tscn").instantiate()
	root.add_child(popup)
	await process_frame
	popup.configure(entity_id, [], 0, true, true, false, {}, DungeonMap.monster_party_slots(entity), entity)
	assert(popup._monster_slot_ids == duplicate_slots)
	assert(popup._can_drop_monster(Vector2.ZERO, {"popup": popup, "source": 3}, 1))
	popup._drop_monster(Vector2.ZERO, {"popup": popup, "source": 3}, 1)
	assert(popup._monster_slot_ids == ["skeleton", "skeleton", "", ""])
	popup._drop_monster(Vector2.ZERO, {"popup": popup, "source": 0}, 3)
	assert(popup._monster_slot_ids == ["", "skeleton", "", "skeleton"])
	popup.queue_free()
	await process_frame
	assert(dungeon.set_monster_party(entity_id, positions))
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var monsters: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton"), MonsterCatalog.get_monster("lost_spirit")]
	var combat := CombatSession.for_encounter(monsters, hero, 42, [hero])
	combat.set_enemy_formation_slots(DungeonMap.monster_party_slots(entity))
	assert(combat.enemy_formation_positions == {"enemy": 1, "enemy_support": 3})
	var view: BattleView = load("res://scenes/ui/battle/battle_view.tscn").instantiate()
	root.add_child(view)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	var cards: Array[PanelContainer] = []
	for child in view._enemy_party.get_children():
		if child is PanelContainer:
			cards.append(child)
	assert(cards.size() == 4)
	assert(cards[1] == view._main_enemy_card and cards[3] == view._extra_enemy_views["enemy_support"])
	view.queue_free()
	await process_frame
	print("Monster formation slots: OK")
	quit()
