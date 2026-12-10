extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	for hero_id in HeroCatalog.list_ids():
		var hero := HeroState.new(HeroCatalog.get_hero(hero_id))
		var saved: Array[String] = hero.get_saved_action_slots()
		var starter_ids: Array[String] = hero.definition.personal_ability_ids.slice(0, hero.definition.unlocked_personal_ability_count)
		var weapon_ids: Array[String] = ItemCatalog.equipment_ids()
		weapon_ids.append_array(ItemCatalog.STARTER_ONLY_EQUIPMENT_IDS)
		for item_id in weapon_ids:
			var weapon: ItemDefinition = ItemCatalog.get_item(item_id)
			if weapon.equipment_slot != ItemDefinition.EquipmentSlot.WEAPON:
				continue
			if hero.equipped_weapon_id != item_id:
				assert(hero.equip_item(weapon))
			var state := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 42)
			var actor: BattleParticipant = state.get_hero()
			var strike_id: String = MonsterWeaponStrike.ability_id(item_id)
			var strike: AbilityDefinition = AbilityCatalog.get_ability(strike_id)
			assert(strike != null and strike.validation_error().is_empty())
			assert(strike.icon == (weapon.monster_attack_icon if weapon.monster_attack_icon != null else weapon.icon))
			assert(AbilityCatalog.round_hero_ability_ids(actor) == starter_ids + [strike_id])
			assert(AbilityCatalog.can_prepare(actor, strike_id))
			assert(not AbilityCatalog.uses_hero_action_slot(strike_id))
			assert(not hero.can_select_action(strike_id))
			assert(hero.get_saved_action_slots() == saved)
			assert(not hero.learned_ability_ids.has(strike_id))
			var expected: int = actor.ranged_attack() if weapon.weapon_kind == ItemDefinition.WeaponKind.RANGED else actor.melee_attack()
			assert(AbilityExecutor.preview_damage(actor, strike, strike.effects[0]) == expected)
			assert(AbilityExecutor.execute(state.create_context(), "hero", "enemy", strike_id).success)
			for id in hero.definition.personal_ability_ids.slice(hero.definition.unlocked_personal_ability_count):
				assert(not AbilityCatalog.round_hero_ability_ids(actor).has(id))
		assert(hero.unequip_item(hero.equipped_weapon_id))
		var unarmed := BattleParticipant.from_hero(hero)
		assert(AbilityCatalog.equipped_weapon_ability_id(unarmed).is_empty())
		assert(AbilityCatalog.known_ability_ids(unarmed).all(func(id: String) -> bool: return not MonsterWeaponStrike.is_weapon_strike(id)))

	var wolf := HeroState.new(HeroCatalog.get_hero("volcha"))
	wolf.agility = 100
	assert(wolf.equip_item(ItemCatalog.get_item("sword")))
	var rooster := HeroState.new(HeroCatalog.get_hero("petushan"))
	assert(rooster.equip_item(ItemCatalog.get_item("dagger")))
	var sword_id: String = MonsterWeaponStrike.ability_id("sword")
	var dagger_id: String = MonsterWeaponStrike.ability_id("dagger")
	var party: Array[HeroState] = [wolf, rooster]
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), wolf, null, 42, party)
	var state: BattleState = combat.battle_state
	var actor: BattleParticipant = state.get_hero()
	var other: BattleParticipant = state.get_participant("hero_2")
	assert(AbilityCatalog.round_hero_ability_ids(actor).has(sword_id))
	assert(not AbilityCatalog.round_hero_ability_ids(actor).has(dagger_id))
	assert(AbilityCatalog.round_hero_ability_ids(other).has(dagger_id))
	assert(not AbilityCatalog.round_hero_ability_ids(other).has(sword_id))
	var view := (load("res://scenes/battle_view.tscn") as PackedScene).instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, wolf)
	var index: int = view._hero_chain.find(sword_id)
	assert(index >= 0)
	var slot: BattleAbilitySlot = view._sequence_slots.get_child(index) as BattleAbilitySlot
	assert(not slot.disabled and not slot._slot_number.visible)
	assert(state.prepare_next_round() == "hero")
	assert(not state.run_round_turn("enemy", dagger_id).success)
	assert(state.run_round_turn("enemy", sword_id).success)
	view.queue_free()

	assert(wolf.equip_item(ItemCatalog.get_item("battle_axe")))
	var next := BattleState.begin(MonsterCatalog.get_monster("skeleton"), wolf, 42)
	var next_actor: BattleParticipant = next.get_hero()
	var axe_id: String = MonsterWeaponStrike.ability_id("battle_axe")
	next_actor.learned_ability_ids.append(sword_id)
	assert(not AbilityCatalog.knows_ability(next_actor, sword_id))
	assert(not AbilityExecutor.execute(next.create_context(), "hero", "enemy", sword_id).success)
	assert(AbilityCatalog.round_hero_ability_ids(next_actor).has(axe_id))
	var profile := BattleArsenalView.new()
	root.add_child(profile)
	profile.open_for(wolf)
	var found: bool = false
	for child in profile._skills_grid.get_children():
		var card := child as BattleAbilitySlot
		if card._slot_name.text == AbilityCatalog.get_ability(axe_id).display_name:
			found = true
			assert(not card._slot_number.visible)
	assert(found)
	profile.queue_free()
	await _test_round_equipment_requirements("volcha", "volcha_wolf_lunge", "dagger", "sword")
	await _test_round_equipment_requirements("burolom", "burolom_control_pass", "warhammer", "sword")
	await _test_round_equipment_requirements("petushan", "petushan_peck_while_hot", "dagger", "warhammer")
	await _test_spark_round_equipment()
	quit()


func _test_round_equipment_requirements(hero_id: String, ability_id: String, compatible_weapon_id: String, incompatible_weapon_id: String) -> void:
	var ability := AbilityCatalog.get_ability(ability_id)
	assert(ability.damage_source == AbilityDefinition.DamageSource.WEAPON)
	assert(ability.requirements.size() == 1)
	var hero := HeroState.new(HeroCatalog.get_hero(hero_id))
	hero.agility = 100
	if not hero.equipped_weapon_id.is_empty():
		assert(hero.unequip_item(hero.equipped_weapon_id))
	var saved := hero.get_saved_action_slots()
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero, null, 4262)
	var view := (load("res://scenes/battle_view.tscn") as PackedScene).instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, hero)
	var state := combat.battle_state
	var actor := state.get_hero()
	assert(state.prepare_next_round() == "hero")
	await process_frame
	await process_frame
	var energy := actor.current_energy()
	var hp := state.get_enemy().health
	var event_count := state.events.size()
	var index := view._hero_chain.find(ability.ability_id)
	assert(index >= 0)
	assert((view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	view._on_slot_selected(index)
	assert(view._selected_round_ability_id.is_empty())
	assert(not state.run_round_turn("enemy", ability.ability_id).success)
	assert(not state.execute_ability("hero", "enemy", ability.ability_id).success)
	assert(state.events.size() == event_count and state.round_turn_count == 0)
	assert(actor.current_energy() == energy and state.get_enemy().health == hp)
	assert(hero.equip_item(ItemCatalog.get_item(compatible_weapon_id)))
	actor.sync_consumable_from_hero(hero)
	await process_frame
	index = view._hero_chain.find(ability.ability_id)
	assert(index >= 0 and not (view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	view._on_slot_selected(index)
	assert(view._selected_round_ability_id == ability.ability_id)
	assert((view._target_outlines["enemy"] as Panel).visible)
	assert(hero.equip_item(ItemCatalog.get_item(incompatible_weapon_id)))
	actor.sync_consumable_from_hero(hero)
	await process_frame
	assert(view._selected_round_ability_id.is_empty())
	assert(not (view._target_outlines["enemy"] as Panel).visible)
	assert((view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	assert(actor.action_chain == saved and hero.get_saved_action_slots() == saved)
	assert(hero.equip_item(ItemCatalog.get_item(compatible_weapon_id)))
	var weapon := ItemCatalog.get_item(compatible_weapon_id)
	var instance := ItemInstance.create("slot_test_weapon", weapon)
	hero.item_instances[instance.instance_id] = instance
	hero.equipped_instance_ids["main_hand"] = instance.instance_id
	actor.sync_consumable_from_hero(hero)
	await process_frame
	assert(not (view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	view._on_slot_selected(index)
	instance.durability = 0
	actor.refresh_from_hero()
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	view._on_target_portrait_input(tap, "enemy")
	await process_frame
	assert(view._selected_round_ability_id.is_empty())
	assert(not (view._target_outlines["enemy"] as Panel).visible)
	assert((view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	assert(view._hero_chain.has(AbilityCatalog.UNARMED_ABILITY_ID))
	var unarmed := AbilityCatalog.get_ability(AbilityCatalog.UNARMED_ABILITY_ID)
	assert(unarmed.icon != null and unarmed.icon.resource_path == "res://assets/abilities/common/basic_strike.png")
	assert(unarmed.icon != BattleAbilitySlot.ATTACK_ICON)
	var unarmed_slot := view._sequence_slots.get_child(view._hero_chain.find(AbilityCatalog.UNARMED_ABILITY_ID)) as BattleAbilitySlot
	assert(unarmed_slot._slot_icon.texture == unarmed.icon)
	assert(actor.current_energy() == energy and state.get_enemy().health == hp)
	assert(state.events.size() == event_count and state.round_turn_count == 0)
	instance.durability = weapon.base_durability()
	actor.refresh_from_hero()
	await process_frame
	assert(not (view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	actor.change_energy(-actor.current_energy())
	await process_frame
	assert((view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	actor.change_energy(energy)
	await process_frame
	assert(not (view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	assert(state.run_round_turn("enemy", ability.ability_id).success)
	assert(actor.current_energy() == energy - ability.resource_cost("energy", actor))
	view.free()
	print("Round equipment requirements passed")


func _test_spark_round_equipment() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("luma"))
	hero.agility = 100
	var ability := AbilityCatalog.get_ability("luma_wandering_spark")
	var shield := ItemCatalog.get_item("shield")
	hero.register_shield(shield)
	assert(hero.equip_item(ItemCatalog.get_item("sword")))
	var saved := hero.get_saved_action_slots()
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero, null, 4266)
	var view := (load("res://scenes/battle_view.tscn") as PackedScene).instantiate() as BattleView
	root.add_child(view)
	view.begin(combat, hero)
	var state := combat.battle_state
	var actor := state.get_hero()
	assert(state.prepare_next_round() == "hero")
	await process_frame
	await process_frame
	var index := view._hero_chain.find(ability.ability_id)
	assert(index >= 0 and not (view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	view._on_slot_selected(index)
	assert(view._selected_round_ability_id == ability.ability_id)
	var energy_before_tap := actor.current_energy()
	assert(hero.equip_item(shield))
	actor.sync_consumable_from_hero(hero)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	view._on_target_portrait_input(touch, "enemy")
	await process_frame
	assert(view._selected_round_ability_id.is_empty())
	assert(not (view._target_outlines["enemy"] as Panel).visible)
	assert((view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	var energy := actor.current_energy()
	assert(energy == energy_before_tap and state.round_turn_count == 0)
	var hp := state.get_enemy().health
	var event_count := state.events.size()
	assert(not state.run_round_turn("enemy", ability.ability_id).success)
	assert(state.events.size() == event_count and state.round_turn_count == 0)
	assert(actor.current_energy() == energy and state.get_enemy().health == hp)
	assert(hero.unequip_item(shield.item_id))
	actor.sync_consumable_from_hero(hero)
	await process_frame
	assert(not (view._sequence_slots.get_child(index) as BattleAbilitySlot).disabled)
	assert(hero.get_saved_action_slots() == saved and actor.action_chain == saved)
	assert(state.run_round_turn("enemy", ability.ability_id).success)
	assert(actor.current_energy() == energy - ability.resource_cost("energy", actor))
	view.free()
	print("Spark casting requirements in round view passed")
