extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var workshop := preload("res://scenes/ui/workshop/content_workshop.tscn").instantiate() as ContentWorkshop
	workshop.size = Vector2(1080, 760)
	root.add_child(workshop)
	await process_frame
	var greb := AbilityCatalog.get_ability("greb_peck_while_hot")
	workshop._show_detail(ContentCatalog.ABILITY, greb.ability_id, greb)
	assert(workshop._ability_preview == greb)
	assert(workshop._preview_owner.item_count >= 1)
	assert(workshop._preview_target.item_count == ContentCatalog.list_ids(ContentCatalog.MONSTER).size())
	assert(workshop._preview_mechanics.text.contains("строго ниже 50%"))
	var original := greb.effects[0].target_health_below_percent
	workshop._show_subresource("effect[0]", greb.effects[0])
	assert(workshop._ability_preview == greb)
	workshop._on_edit_changed("target_health_below_percent", 33, original)
	assert(workshop._preview_mechanics.text.contains("строго ниже 33%"))
	assert(workshop._preview_description.text.contains("33%"))
	assert(not workshop._preview_mechanics.text.contains("строго ниже 50%"))
	assert(greb.effects[0].target_health_below_percent == original)
	workshop._pending_edits.clear()
	workshop._show_detail(ContentCatalog.ABILITY, greb.ability_id, greb)
	workshop._preview_health.value = 1
	assert(workshop._preview_outcome.text.contains("Урон до защиты"))
	workshop._show_detail(ContentCatalog.EFFECT, ContentCatalog.effect_id(greb.ability_id, 0), greb.effects[0])
	assert(workshop._ability_preview == greb)
	var ally_ability := AbilityCatalog.get_ability("luma_life_thread")
	workshop._show_detail(ContentCatalog.ABILITY, ally_ability.ability_id, ally_ability)
	assert(workshop._preview_target.item_count == ContentCatalog.list_ids(ContentCatalog.HERO).size())
	workshop.size = Vector2(530, 770)
	workshop._update_layout()
	assert(workshop._split.vertical)
	assert(workshop._preview_owner.get_parent().vertical)
	workshop.queue_free()
	await process_frame
	assert(DeveloperMode.set_enabled(was_enabled))
	print("Content workshop preview UI: source, draft, target HP and narrow layout OK")
	quit()
