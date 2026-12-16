extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(MonsterTierIcon.overlay(0) == null)
	assert(MonsterTierIcon.compose(null) == null)
	for tier in [1, 2, 3, 5, 10]:
		var rects := MonsterTierIcon.badge_rects(tier)
		assert(rects.size() == tier)
		var overlay := MonsterTierIcon.overlay(tier)
		assert(overlay == MonsterTierIcon.overlay(tier))
		var image := overlay.get_image()
		var used := image.get_used_rect()
		assert(used.position.y >= 0)
		assert(used.position.y < image.get_height() * 0.12)
		assert(used.end.y < image.get_height() * 0.35)
		assert(absf(used.get_center().x - image.get_width() * 0.5) <= 2.0)
		for index in range(rects.size()):
			var rect := rects[index]
			assert(Rect2i(Vector2i.ZERO, image.get_size()).encloses(rect))
			assert(image.get_region(rect).get_used_rect().has_area())
			if index > 0:
				assert(rects[index - 1].end.x <= rect.position.x)
	for id in MonsterCatalog.list_ids():
		var monster := MonsterCatalog.definition(id)
		var original := monster.icon
		var texture := MonsterTierIcon.compose(monster)
		assert(texture != null and texture != original)
		assert(texture == MonsterTierIcon.compose(monster))
		assert(monster.icon == original)
	var definition := MonsterCatalog.definition("skeleton").duplicate() as MonsterDefinition
	var first := MonsterTierIcon.compose(definition)
	definition.tier = 3
	var third := MonsterTierIcon.compose(definition)
	assert(first != third and first.get_image().get_data() != third.get_image().get_data())
	definition.tier = 1
	assert(first == MonsterTierIcon.compose(definition))
	var boss_asset_exists := ResourceLoader.exists(MonsterTierIcon.BOSS_BADGE_PATH, "Texture2D")
	for tier in [1, 2, 3, 5, 10]:
		var regular := MonsterTierIcon.overlay(tier)
		var boss := MonsterTierIcon.overlay(tier, true)
		assert(boss != null and boss == MonsterTierIcon.overlay(tier, true))
		assert((boss != regular) == boss_asset_exists)
		var rects := MonsterTierIcon.badge_rects(tier, true)
		assert(rects.size() == tier)
		var used := boss.get_image().get_used_rect()
		assert(absf(used.get_center().x - MonsterTierIcon.ICON_SIZE.x * 0.5) <= 2.0)
		for rect in rects:
			assert(boss.get_image().get_region(rect).get_used_rect().has_area())
	definition.rank = MonsterDefinition.Rank.BOSS
	var boss_icon := MonsterTierIcon.compose(definition)
	assert((boss_icon != first) == boss_asset_exists)
	assert(boss_icon == MonsterTierIcon.compose(definition))
	definition.rank = MonsterDefinition.Rank.COMMON
	assert(first == MonsterTierIcon.compose(definition))
	var form := DungeonPopulationSettingsForm.new()
	root.add_child(form)
	for id in MonsterCatalog.list_placeable_ids():
		var expected := MonsterTierIcon.compose(MonsterCatalog.definition(id))
		var found := false
		for button in form.find_children("*", "CheckBox", true, false):
			if button.icon == expected:
				found = true
				break
		assert(found, id)
	form.queue_free()
	await process_frame
	print("Monster tier icons: OK")
	quit()
