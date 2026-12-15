extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var source := "res://abilities/heroes/greb/greb_peck_while_hot.tres"
	var fixture := "res://abilities/.content_workshop_edit_test.tres"
	assert(not FileAccess.file_exists(fixture))
	var output := FileAccess.open(fixture, FileAccess.WRITE)
	output.store_string(FileAccess.get_file_as_string(source))
	output.close()
	var ability := ResourceLoader.load(fixture, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
	assert(ability != null)
	var effect := ability.effects[0]
	assert(ContentWorkshopStore.can_edit(ability))
	assert(ContentWorkshopStore.can_edit(effect))
	var fields := ContentWorkshopStore.fields(effect)
	assert(fields.any(func(field: Dictionary) -> bool: return field["key"] == "target_health_below_percent"))
	var original := FileAccess.get_file_as_string(fixture)
	var prepare := ContentWorkshopStore.preview(effect, {"target_health_below_percent": 35, "vs_low_health_multiplier": 1.75})
	assert(prepare.get("ok", false))
	assert(effect.target_health_below_percent == 50)
	assert(FileAccess.get_file_as_string(fixture) == original)
	assert(not ContentWorkshopStore.preview(effect, {"target_health_below_percent": 130}).get("ok", false))
	assert(not ContentWorkshopStore.preview(effect, {"ability_id": "some_new_id"}).get("ok", false))
	assert(ContentWorkshopStore.save(effect, prepare).get("ok", false))
	assert(effect.target_health_below_percent == 35)
	assert(is_equal_approx(effect.vs_low_health_multiplier, 1.75))
	var contents := FileAccess.get_file_as_string(fixture)
	assert(contents.contains("target_health_below_percent = 35"))
	assert(contents.contains("vs_low_health_multiplier = 1.75"))
	assert(contents.contains('id="Effect0"'))
	assert(contents.contains('id="OneHandedWeaponRequirement"'))
	var fresh := ResourceLoader.load(fixture, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
	assert(fresh.effects[0].target_health_below_percent == 35)
	assert(fresh.effects[0].vs_low_health_multiplier == 1.75)
	assert(not ContentWorkshopStore.preview(ability, {"ability_id": "hijacked"}).get("ok", false))
	assert(not ContentWorkshopStore.preview(ability, {"effects": []}).get("ok", false))
	var description := "Описание: изменение параметра.\nВторая строка."
	prepare = ContentWorkshopStore.preview(ability, {"description": description, "resource_costs.energy": 5})
	assert(prepare.get("ok", false))
	assert(ContentWorkshopStore.save(ability, prepare).get("ok", false))
	fresh = ResourceLoader.load(fixture, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
	assert(fresh.description == description)
	assert(fresh.resource_costs["energy"] == 5)
	assert(ability.resource_costs["energy"] == 5)
	assert(FileAccess.get_file_as_string(fixture).contains("OneHandedWeaponRequirement"))
	prepare = ContentWorkshopStore.preview(effect, {"target_health_below_percent": 45})
	assert(prepare.get("ok", false))
	var file := FileAccess.open(fixture, FileAccess.READ_WRITE)
	file.seek_end()
	file.store_string("\n")
	file.close()
	assert(not ContentWorkshopStore.save(effect, prepare).get("ok", false))
	assert(effect.target_health_below_percent == 35)
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture)) == OK)
	assert(not FileAccess.file_exists(fixture))
	for record in [
		{"source": "res://heroes/greb.tres", "fixture": "res://heroes/.content_workshop_hero_test.tres", "changes": {"strength": 9, "base_action_slots": 4}, "expected": {"strength": 9, "base_action_slots": 4}},
		{"source": "res://items/amulets/amulet_bone_fang.tres", "fixture": "res://items/amulets/.content_workshop_item_test.tres", "changes": {"base_price": 12, "description": "Обновлённое описание"}, "expected": {"base_price": 12, "description": "Обновлённое описание"}},
		{"source": "res://monsters/skeleton.tres", "fixture": "res://monsters/.content_workshop_monster_test.tres", "changes": {"max_health": 8, "tier": 2}, "expected": {"max_health": 8, "tier": 2}}
	]:
		var copy := FileAccess.open(str(record["fixture"]), FileAccess.WRITE)
		copy.store_string(FileAccess.get_file_as_string(str(record["source"])))
		copy.close()
		var entry := ResourceLoader.load(str(record["fixture"]), "", ResourceLoader.CACHE_MODE_IGNORE) as Resource
		assert(entry != null)
		var prepared := ContentWorkshopStore.preview(entry, record["changes"])
		assert(prepared.get("ok", false))
		assert(ContentWorkshopStore.save(entry, prepared).get("ok", false))
		var reread := ResourceLoader.load(str(record["fixture"]), "", ResourceLoader.CACHE_MODE_IGNORE) as Resource
		for property in record["expected"]:
			assert(reread.get(property) == record["expected"][property])
			assert(entry.get(property) == record["expected"][property])
		assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(str(record["fixture"]))) == OK)
	assert(DeveloperMode.set_enabled(false))
	assert(not ContentWorkshopStore.can_edit(ability))
	assert(not ContentWorkshopStore.preview(ability, {"display_name": "Test"}).get("ok", false))
	assert(DeveloperMode.set_enabled(was_enabled))
	print("Content workshop editing: nested resources, dictionaries, preview, disk validation and cache OK")
	quit()
