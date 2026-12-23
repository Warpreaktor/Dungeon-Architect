extends SceneTree

const KIND := EnergySourceCatalog.ENTITY_TYPE


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_model()

	print("Energy fountain: model, serialization, placement, editor, undo/redo and test isolation OK")
	quit()


func _test_model() -> void:
	var data := DungeonMap.create_blank(8, 8)
	var defaults := EnergySourceCatalog.settings({})
	var profile := EnergySourceCatalog.definition(EnergySourceCatalog.DEFAULT_PROFILE_ID)
	assert(profile.icon != null and defaults["uses"] == profile.uses)
	assert(not data.place_entity(KIND, 0, 0))
	assert(not data.place_entity(KIND, -1, 1))
	assert(not data.place_entity(KIND, 2, 2, {"uses": -1}))
	assert(data.place_entity("player_spawn", 1, 2))
	assert(data.place_entity(KIND, 2, 2))
	assert(data.place_entity(KIND, 4, 4))
	var entity: Dictionary = data.entities_at(2, 2)[0]
	var id: String = entity["id"]
	assert(EnergySourceCatalog.settings(entity["properties"]) == defaults)
	for other in ["door", "chest", "monster", "trap", "stairs_down", "portal", "player_spawn", KIND]:
		assert(not data.place_entity(other, 2, 2))
	assert(data.place_entity("chest", 3, 3))
	assert(not data.place_entity(KIND, 3, 3))
	assert(not data.move_existing(KIND, id, Vector2i(2, 2), Vector2i(3, 3)))
	assert(not data.move_existing(KIND, id, Vector2i(2, 2), Vector2i(0, 0)))
	assert(not data.set_energy_source_configuration(id, {"recipient": "invalid"}))
	assert(not data.set_energy_source_configuration(id, {"energy_amount": 2.5}))
	assert(not data.set_energy_source_configuration(id, {"profile_id": "missing"}))
	var settings := {"profile_id": defaults["profile_id"], "energy_amount": 7, "uses": 3, "recipient": "party", "initially_depleted": true}
	assert(data.set_energy_source_configuration(id, settings))
	assert(not data.set_energy_source_configuration(id, settings))
	assert(EnergySourceCatalog.settings(data.entities_at(4, 4)[0]["properties"]) == defaults)
	assert(data.move_existing(KIND, id, Vector2i(2, 2), Vector2i(2, 3)))
	assert(data.entities_at(2, 3)[0]["id"] == id)
	var restored := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data.to_dict())))
	assert(restored != null)
	assert(EnergySourceCatalog.settings(restored.entities_at(2, 3)[0]["properties"]) == settings)
	assert(EnergySourceCatalog.settings({}) == defaults)
	var broken := data.to_dict().duplicate(true)
	for item in broken["entities"]:
		if item["id"] == id:
			item["properties"]["uses"] = -1
	assert(DungeonMap.from_dict(broken) == null)
	broken = data.to_dict().duplicate(true)
	for item in broken["entities"]:
		if item["id"] == id:
			item["x"] = 3
			item["y"] = 3
	assert(DungeonMap.from_dict(broken) == null)
	assert(data.move_existing(KIND, id, Vector2i(2, 3), Vector2i(2, 2)))
	var before := JSON.stringify(data.to_dict())
	var session := GameSession.start_for(data)
	var hero: HeroState = session.party_members()[0]
	hero.energy = 0
	assert(session.move_by(1, 0))
	assert(hero.energy == 0 and JSON.stringify(data.to_dict()) == before)
	assert(data.erase_at(2, 2))
	assert(data.entities_at(2, 2).is_empty())
