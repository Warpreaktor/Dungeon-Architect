extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var blade := PersonalArmamentComponentDefinition.new()
	blade.component_id = "aux_blade"
	blade.slot_id = "auxiliary"
	blade.physical_damage = 2
	blade.enables_parry = true
	var shield := PersonalArmamentComponentDefinition.new()
	shield.component_id = "guard_plate"
	shield.slot_id = "defense"
	shield.protection = 3
	shield.enables_block = true
	var definition := PersonalArmamentDefinition.new()
	definition.armament_id = "personal_pair"
	definition.physical_source = PersonalArmamentDefinition.PhysicalSource.MELEE
	definition.physical_damage = 4
	definition.magical_damage = 6
	definition.component_slots = PackedStringArray(["auxiliary", "defense"])
	definition.allowed_components = [blade, shield]
	var hero_definition := HeroDefinition.new()
	hero_definition.hero_id = "custom_hero"
	hero_definition.max_health = 12
	hero_definition.personal_armament = definition
	var first := HeroState.new(hero_definition)
	var second := HeroState.new(hero_definition)
	assert(first.personal_armament != null and second.personal_armament != null)
	assert(first.personal_armament != second.personal_armament)
	assert(first.personal_armament.install_component("auxiliary", "aux_blade"))
	assert(first.personal_armament.install_component("defense", "guard_plate"))
	assert(not first.personal_armament.install_component("defense", "aux_blade"))
	assert(first.personal_armament.set_upgrade_level("reinforcement", 2))
	assert(definition.physical_damage_with_components(first.personal_armament.installed_components) == 6)
	assert(definition.magical_damage_with_components(first.personal_armament.installed_components) == 6)
	assert(definition.protection_with_components(first.personal_armament.installed_components) == 3)
	assert(definition.can_block_with_components(first.personal_armament.installed_components))
	assert(definition.can_parry_with_components(first.personal_armament.installed_components))
	assert(second.personal_armament.installed_components.is_empty())
	var battle_copy := first.copy_for_battle()
	assert(battle_copy.personal_armament != first.personal_armament)
	assert(battle_copy.personal_armament.installed_components == first.personal_armament.installed_components)
	assert(battle_copy.personal_armament.set_upgrade_level("reinforcement", 3))
	assert(first.personal_armament.upgrade_levels["reinforcement"] == 2)
	assert(not battle_copy.personal_armament.has_method("remove_component"))
	var restored := PersonalArmamentState.new(definition)
	assert(restored.restore_snapshot(first.personal_armament.to_snapshot()))
	assert(restored.upgrade_levels == first.personal_armament.upgrade_levels)
	assert(restored.installed_components == first.personal_armament.installed_components)
	assert(not restored.restore_snapshot({"armament_id": "wrong"}))
	assert(not restored.restore_snapshot({"armament_id": "personal_pair", "upgrade_levels": {"a": -1}}))
	assert(not restored.restore_snapshot({"armament_id": "personal_pair", "installed_components": {"defense": "aux_blade"}}))
	print("DA-4.27.2: personal armament resource, components, hero state OK")
	quit()
