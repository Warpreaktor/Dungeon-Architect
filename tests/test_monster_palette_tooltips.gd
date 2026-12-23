extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _expected(definition: MonsterDefinition) -> String:
	var stats := MonsterVariantFactory.bounds(definition)
	return definition.display_name + "\nЗдоровье: %d–%d · Сила: %d–%d · Ловкость: %d–%d" % [stats.min_health, stats.max_health, stats.min_strength, stats.max_strength, stats.min_agility, stats.max_agility]


func _run() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var buttons: Dictionary = editor.get("_palette_buttons")
	for id in MonsterCatalog.list_placeable_ids():
		var button := buttons["monster:" + id] as MonsterPaletteButton
		assert(button != null and button._cached_revision == -1)
		assert(button._cached_definition == null)
	var skeleton := buttons["monster:skeleton"] as MonsterPaletteButton
	var fixed := skeleton.definition
	assert(skeleton.get_tooltip(Vector2.ZERO) == fixed.display_name + "\nЗдоровье: %d · Сила: %d · Ловкость: %d" % [fixed.max_health, fixed.strength, fixed.agility])
	assert(skeleton._cached_revision == -1)
	var variant := buttons["monster:giant_crab"] as MonsterPaletteButton
	var actual := variant.get_tooltip(Vector2.ZERO)
	assert(actual == _expected(variant.definition))
	assert(variant._cached_revision == ResourceCatalog.content_revision())
	assert(variant.get_tooltip(Vector2.ONE) == actual)
	assert(variant._cached_definition == variant.definition)
	var multiplier := variant.definition.variant_health_multiplier
	var old_revision := variant._cached_revision
	variant.definition.variant_health_multiplier = multiplier * 2.0
	variant.definition.emit_changed()
	assert(ResourceCatalog.content_revision() > old_revision)
	var updated := variant.get_tooltip(Vector2.ZERO)
	assert(updated != actual and updated == _expected(variant.definition))
	variant.definition.variant_health_multiplier = multiplier
	variant.definition.emit_changed()
	assert(variant.get_tooltip(Vector2.ZERO) == actual)
	var other := buttons["monster:hunter"] as MonsterPaletteButton
	assert(other._cached_revision == -1)
	var overlay: TouchInfoOverlay = editor.get("_touch_info")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	other.gui_input.emit(touch)
	for child in other.get_children():
		if child is Timer:
			child.stop()
			child.timeout.emit()
	assert(overlay.is_open())
	var expected := _expected(other.definition).split("\n", false, 1)
	assert(overlay._heading.text == expected[0])
	assert(overlay._description.text == expected[1])
	assert(other._cached_revision == ResourceCatalog.content_revision())
	assert(overlay.consume_long_press(other))
	overlay.hide_info()
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Monster palette: lazy mouse and touch tooltips, cache and content invalidation OK")
	quit()
