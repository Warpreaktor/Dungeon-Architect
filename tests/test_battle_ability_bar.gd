extends SceneTree

const SLOT_SCENE := preload("res://scenes/battle_ability_slot.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scroll := ScrollContainer.new()
	scroll.size = Vector2(520, 200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var bar := BattleAbilityBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(bar)
	bar.fit_available(scroll.size.x, 170.0)
	assert(bar.panel_count() == 1)
	var ability := AbilityCatalog.get_ability("basic_strike")
	assert(ability != null)
	for index in range(8):
		var slot := SLOT_SCENE.instantiate() as BattleAbilitySlot
		bar.add_child(slot)
		slot.use_illustrated_cell()
		slot.configure(index, ability, true)
	assert(bar.panel_count() == 2)
	await process_frame
	await process_frame
	await process_frame
	assert(scroll.get_h_scroll_bar().visible)
	assert(bar.get_minimum_size().x > scroll.size.x)
	for index in range(bar.get_child_count()):
		var slot := bar.get_child(index) as BattleAbilitySlot
		assert(slot.slot_index == index)
		assert(slot.get_rect().is_equal_approx(bar.cell_rect(index)))
		assert(not slot.disabled and not slot.tooltip_text.is_empty())
		assert(slot._slot_icon.visible)
		assert(slot._info_button.get_rect().end.x <= slot.size.x + 0.1)
	var seventh := bar.get_child(6) as BattleAbilitySlot
	var chosen: Array[int] = []
	seventh.slot_selected.connect(func(index: int) -> void: chosen.append(index))
	seventh.pressed.emit()
	assert(chosen == [6])
	seventh.set_current(true)
	assert(seventh.get_theme_stylebox("normal") is StyleBoxFlat)
	seventh.set_current(false)
	assert(seventh.get_theme_stylebox("normal") is StyleBoxEmpty)
	for index in range(7, 1, -1):
		var slot := bar.get_child(index)
		bar.remove_child(slot)
		slot.free()
	bar.fit_available(270.0, 100.0)
	scroll.size = Vector2(270, 120)
	await process_frame
	await process_frame
	await process_frame
	assert(bar.panel_count() == 1 and bar.get_child_count() == 2)
	assert(not scroll.get_h_scroll_bar().visible)
	for index in range(bar.get_child_count()):
		var slot := bar.get_child(index) as BattleAbilitySlot
		assert(slot.get_rect().is_equal_approx(bar.cell_rect(index)))
		assert(Rect2(Vector2.ZERO, bar.size).encloses(slot.get_rect()))
	scroll.free()
	print("Battle ability bar: illustrated cells, overflow, selection and resizing OK")
	quit()
