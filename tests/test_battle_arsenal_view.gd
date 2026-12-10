extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("petushan"))
	var view := BattleArsenalView.new()
	root.add_child(view)
	var initial: Array[String] = hero.get_saved_action_slots()
	assert(initial.size() == 3)
	assert(hero.definition.personal_ability_ids.size() == 10)
	view.open_for(hero)
	assert(view._profile_content.visible)
	assert(view._arsenal_content.visible)
	assert(view._skills_grid.get_child_count() == hero.definition.personal_ability_ids.size() + 1)
	assert(initial == ["petushan_peck_while_hot", "petushan_not_in_brow_but_eye", ""])
	for index in range(view._skills_grid.get_child_count()):
		var slot: BattleAbilitySlot = view._skills_grid.get_child(index) as BattleAbilitySlot
		assert(slot.disabled == (index >= hero.definition.unlocked_personal_ability_count))
		if index == hero.definition.personal_ability_ids.size():
			assert(not slot._slot_number.visible)
			assert(slot._slot_name.text == AbilityCatalog.get_ability(AbilityCatalog.UNARMED_ABILITY_ID).display_name)
		elif index >= hero.definition.unlocked_personal_ability_count:
			assert(slot.tooltip_text.contains("Приём заблокирован"))
		elif index == 0:
			assert(slot.tooltip_text.contains("Недоступно:"))
	view._toggle_ability("petushan_red_comb")
	view._toggle_ability("petushan_feathers_up")
	assert(hero.get_saved_action_slots() == initial)
	view._toggle_ability(initial[0])
	assert(hero.get_saved_action_slots() == ["petushan_not_in_brow_but_eye", "", ""])
	view.dismiss()
	view.open_for(hero)
	assert(view._skills_grid.get_child_count() == hero.definition.personal_ability_ids.size() + 1)
	assert(hero.get_saved_action_slots() == ["petushan_not_in_brow_but_eye", "", ""])
	view.dismiss()
	var second := HeroState.new(HeroCatalog.get_hero("petushan"))
	view.open_for(second)
	assert(second.get_saved_action_slots() == initial)
	view.dismiss()
	view.queue_free()
	quit()
