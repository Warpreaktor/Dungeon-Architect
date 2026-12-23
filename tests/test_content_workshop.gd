extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(DeveloperMode.is_available())
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var workshop := preload("res://scenes/ui/workshop/content_workshop.tscn").instantiate() as ContentWorkshop
	workshop.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	workshop.size = Vector2(1200, 780)
	root.add_child(workshop)
	await process_frame
	assert(workshop._category == ContentCatalog.HERO)
	assert(workshop._list.item_count == ContentCatalog.list_ids(ContentCatalog.HERO).size())
	assert(not workshop._split.vertical)
	var greb := ContentCatalog.get_resource(ContentCatalog.HERO, "greb") as HeroDefinition
	assert(greb != null)
	var greb_index := -1
	for index in workshop._entries.size():
		if workshop._entries[index]["id"] == greb.hero_id:
			greb_index = index
	assert(greb_index >= 0)
	workshop._list.select(greb_index)
	workshop._on_entry_selected(greb_index)
	assert(workshop._detail_items.find_children("AbilityCard_*", "PanelContainer", true, false).size() == greb.personal_ability_ids.size())
	assert(workshop._detail_items.find_children("*", "Button", true, false).size() >= greb.personal_ability_ids.size())
	var first_ability := ContentCatalog.get_resource(ContentCatalog.ABILITY, greb.personal_ability_ids[0]) as AbilityDefinition
	assert(first_ability != null)
	var first_card := workshop._detail_items.find_child("AbilityCard_" + first_ability.ability_id, true, false)
	assert(first_card != null)
	assert(_text_present(first_card, first_ability.get_description()))
	assert(_text_present(workshop._detail_items, "Закрыта") == (greb.unlocked_personal_ability_count < greb.personal_ability_ids.size()))

	workshop._show_detail(ContentCatalog.ABILITY, first_ability.ability_id, first_ability)
	assert(workshop._detail_items.find_children("*", "Button", true, false).size() >= first_ability.effects.size())
	workshop._set_category(ContentCatalog.MONSTER)
	var monster_filters := workshop._filter_keys
	assert(monster_filters.has("tier:1"))
	workshop._filter_picker.select(monster_filters.find("tier:1"))
	workshop._refresh_entries()
	for entry in workshop._entries:
		assert((entry["resource"] as MonsterDefinition).tier == 1)
	workshop._set_category(ContentCatalog.ITEM)
	assert(workshop._list.item_count == ContentCatalog.list_ids(ContentCatalog.ITEM).size())
	workshop._set_category(ContentCatalog.ABILITY)
	assert(workshop._list.item_count == ContentCatalog.list_ids(ContentCatalog.ABILITY).size())
	workshop._set_category(ContentCatalog.EFFECT)
	assert(workshop._list.item_count == ContentCatalog.list_ids(ContentCatalog.EFFECT).size())
	workshop._set_category(ContentCatalog.HERO)
	workshop._search.text = "greb"
	workshop._refresh_entries()
	assert(workshop._entries.size() == 1 and workshop._entries[0]["id"] == greb.hero_id)
	workshop.size = Vector2(610, 780)
	workshop._update_layout()
	assert(workshop._split.vertical)
	workshop.size = Vector2(1200, 780)
	workshop._update_layout()
	assert(not workshop._split.vertical)

	workshop.queue_free()
	await process_frame
	assert(DeveloperMode.set_enabled(was_enabled))
	print("Content workshop: filters, portraits, descriptions, abilities and layout OK")
	quit()


func _text_present(parent: Node, expected: String) -> bool:
	for child in parent.find_children("*", "Label", true, false):
		if (child as Label).text.contains(expected):
			return true
	return false
