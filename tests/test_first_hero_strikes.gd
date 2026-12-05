extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	_test_wolf_lunge()
	_test_wolf_weapon_requirement()
	_test_peck()
	_test_peck_weapon_requirement()
	_test_control_pass()
	_test_control_pass_weapon_requirement()
	_test_wandering_spark()
	_test_spark_equipment()
	_test_spark_blindness()
	_test_spark_round_clock()
	_test_equipment()
	_test_damage_sources()
	_test_intercepted_strike()
	_test_round_arsenal_matrix()
	_test_normal_strike_no_pierce()
	print("First hero strikes: OK")
	quit()


func _hero(id: String) -> BattleParticipant:
	return BattleParticipant.from_hero(HeroState.new(HeroCatalog.get_hero(id)))


func _enemy(id: String = "hunter") -> BattleParticipant:
	var target := BattleParticipant.from_monster(MonsterCatalog.get_monster(id))
	target.max_health = 100
	target._base_max_health = 100
	target.health = 100
	target.defense = 0
	return target


func _preview(actor: BattleParticipant, target: BattleParticipant = null) -> int:
	var ability := AbilityCatalog.get_ability(actor.personal_ability_ids[0])
	return AbilityExecutor.preview_damage(actor, ability, ability.effects[0], target)


func _strike(actor: BattleParticipant, target: BattleParticipant) -> Dictionary:
	var ability_id: String = actor.personal_ability_ids[0]
	var expected := _preview(actor, target)
	var energy := actor.current_energy()
	var outcome := AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": target}), "hero", "enemy", ability_id)
	assert(outcome.success, str(outcome))
	var hits: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(hits.size() == 1)
	assert(hits[0].raw_damage == expected)
	assert(actor.current_energy() == energy - 1)
	return hits[0]


func _test_wolf_lunge() -> void:
	var source := HeroState.new(HeroCatalog.get_hero("volcha"))
	assert(source.equip_item(ItemCatalog.get_item("dagger")))
	var actor := BattleParticipant.from_hero(source)
	actor.strength = 18
	var target := _enemy()
	target.defense = 2
	target.block_armor = 10
	var ability := AbilityCatalog.get_ability(actor.personal_ability_ids[0])
	assert(ability.effects[0].armor_pierce_fraction == 0.5)
	assert(ability.get_description().contains("50%"))
	var hit := _strike(actor, target)
	assert(hit.raw_damage == 10 and hit.hp_damage == 5)
	assert(hit.armor_absorbed == 2 and hit.block_absorbed == 3)
	var shield_source := HeroState.new(HeroCatalog.get_hero("petushan"))
	var shield := ItemCatalog.get_item("spiked_shield")
	shield_source.register_shield(shield)
	assert(shield_source.equip_item(shield))
	var guarded := BattleParticipant.from_hero(shield_source, "enemy")
	guarded.team_id = "enemies"
	guarded.defense = 2
	guarded.prepare_block(2)
	hit = _strike(actor, guarded)
	assert(hit.raw_damage == 10 and hit.hp_damage == 5)
	assert(hit.armor_absorbed == 2 and hit.shield_blocked == 3)


func _test_peck() -> void:
	var source := HeroState.new(HeroCatalog.get_hero("petushan"))
	assert(source.equip_item(ItemCatalog.get_item("dagger")))
	var actor := BattleParticipant.from_hero(source)
	actor.strength = 14
	var ability := AbilityCatalog.get_ability(actor.personal_ability_ids[0])
	assert(ability.get_description().contains("50%") and ability.get_description().contains("25%"))
	for hp in [51, 50, 49]:
		var target := _enemy()
		target.health = hp
		var expected: int = 10 if hp < 50 else 8
		assert(_preview(actor, target) == expected)
		assert(_strike(actor, target).raw_damage == expected)
		assert(target.health == hp - expected)
	var odd := _enemy()
	odd.max_health = 101
	odd.health = 51
	assert(_preview(actor, odd) == 8)
	odd.health = 50
	assert(_preview(actor, odd) == 10)


func _test_peck_weapon_requirement() -> void:
	var ability := AbilityCatalog.get_ability("petushan_peck_while_hot")
	assert(ability.damage_source == AbilityDefinition.DamageSource.WEAPON)
	assert(ability.get_description().contains("одноручное оружие"))
	var source := HeroState.new(HeroCatalog.get_hero("petushan"))
	var saved := source.get_saved_action_slots()
	var weapons: Array[String] = ["", "dagger", "sword", "hatchet", "battle_axe", "mace", "flail", "pickaxe", "spear", "greatsword", "halberd", "warhammer", "burolom_drill"]
	for id in weapons:
		if not source.equipped_weapon_id.is_empty():
			assert(source.unequip_item(source.equipped_weapon_id))
		var weapon := ItemCatalog.get_item(id) if not id.is_empty() else null
		if weapon != null:
			assert(source.equip_item(weapon))
		var actor := BattleParticipant.from_hero(source)
		var target := _enemy()
		var allowed: bool = weapon != null and not weapon.two_handed
		assert(ability.requirements_met(actor) == allowed, id)
		assert(AbilityCatalog.can_prepare(actor, ability.ability_id) == allowed, id)
		assert(source.get_saved_action_slots() == saved)
		if allowed:
			var ordinary := AbilityCatalog.get_ability(MonsterWeaponStrike.ability_id(id))
			assert(_preview(actor, target) == AbilityExecutor.preview_damage(actor, ordinary, ordinary.effects[0], target))
			_strike(actor, target)
		else:
			var energy := actor.current_energy()
			var hp := target.health
			var result := AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": target}), "hero", "enemy", ability.ability_id)
			assert(not result.success and result.events.is_empty())
			assert(actor.current_energy() == energy and target.health == hp)
	var dagger := ItemCatalog.get_item("dagger")
	assert(source.equip_item(dagger))
	var shield := ItemCatalog.get_item("shield")
	source.register_shield(shield)
	assert(source.equip_item(shield))
	var instance := ItemInstance.create("peck_dagger", dagger)
	source.item_instances[instance.instance_id] = instance
	source.equipped_instance_ids["main_hand"] = instance.instance_id
	assert(ability.requirements_met(BattleParticipant.from_hero(source)))
	instance.durability = 0
	var broken := BattleParticipant.from_hero(source)
	var target := _enemy()
	var energy := broken.current_energy()
	assert(not ability.requirements_met(broken))
	var result := AbilityExecutor.execute(BattleContext.new({"hero": broken, "enemy": target}), "hero", "enemy", ability.ability_id)
	assert(not result.success and result.events.is_empty())
	assert(broken.current_energy() == energy and target.health == target.max_health)
	instance.durability = dagger.base_durability()
	assert(ability.requirements_met(BattleParticipant.from_hero(source)))
	var cache: Dictionary = ResourceCatalog._resources_by_directory[ItemCatalog.ITEM_DIRECTORY]
	var knife := dagger.duplicate(true) as ItemDefinition
	knife.item_id = "test_peck_knife"
	cache[knife.item_id] = knife
	var new_source := HeroState.new(HeroCatalog.get_hero("petushan"))
	assert(new_source.equip_item(knife))
	var new_actor := BattleParticipant.from_hero(new_source)
	assert(ability.requirements_met(new_actor))
	assert(_strike(new_actor, _enemy()).raw_damage == new_actor.melee_attack())
	cache.erase(knife.item_id)


func _test_control_pass() -> void:
	var actor := _hero("burolom")
	actor.strength = 20
	var target := _enemy()
	assert(_preview(actor, target) == 7)
	target.block_armor = 2
	assert(_preview(actor, target) == 7)
	target.block_armor = 0
	target.defense = 2
	assert(_preview(actor, target) == 12)
	assert(_strike(actor, target).raw_damage == 12)
	var source := HeroState.new(HeroCatalog.get_hero("volcha"))
	var shield := ItemCatalog.get_item("shield")
	source.register_shield(shield)
	assert(source.equip_item(shield))
	var guarded := BattleParticipant.from_hero(source, "enemy")
	guarded.team_id = "enemies"
	assert(_preview(actor, guarded) == 7)
	guarded.prepare_block(2)
	assert(_preview(actor, guarded) == 12)
	guarded.defense = 2
	assert(_preview(actor, guarded) == 12)
	var hit := _strike(actor, guarded)
	assert(hit.raw_damage == 12 and hit.shield_blocked > 0 and hit.armor_absorbed == 2)


func _test_wandering_spark() -> void:
	var actor := _hero("luma")
	var living := _enemy()
	assert(_preview(actor, living) == 2)
	assert(_strike(actor, living).raw_damage == 2)
	for id in ["skeleton", "lost_spirit", "fallen_hero", "kadavr", "rabbit_cadaver"]:
		var target := _enemy(id)
		assert(target.creature_type == MonsterDefinition.CreatureType.UNDEAD)
		assert(_preview(actor, target) == 3)
		assert(_strike(actor, target).raw_damage == 3)
	living.definition_id = "skeleton"
	assert(_preview(actor, living) == 2)


func _test_equipment() -> void:
	for id in HeroCatalog.list_ids():
		var map := DungeonMap.create_blank(8, 8)
		assert(map.place_entity("player_spawn", 2, 2))
		var session := GameSession.start_for_party(map, [id])
		var source := session.hero
		if not source.equipped_weapon_id.is_empty():
			assert(session.unequip_equipment_slot("main_hand"))
		var unarmed := BattleParticipant.from_hero(source)
		var ability := AbilityCatalog.get_ability(unarmed.personal_ability_ids[0])
		assert(DescriptionTemplate.unresolved_tokens(ability.get_description()).is_empty())
		var baseline := _preview(unarmed)
		assert(session._receive_item("sword", 1) == 1)
		if source.equipped_weapon_id != "sword":
			assert(session.equip_item("sword"))
		var instance_id := session.equipment_instance_id("main_hand")
		var instance := session.item_instance(instance_id)
		assert(instance != null and instance.item_id == "sword")
		var armed := BattleParticipant.from_hero(source)
		var damage := _preview(armed)
		assert(damage == baseline if id == "luma" else damage > baseline, id)
		assert(BattleAbilityTooltip.describe(ability, armed).contains("Урон: %d" % damage))
		if id not in ["volcha", "burolom"]:
			assert(_strike(armed, _enemy()).raw_damage == damage)
		else:
			assert(not ability.requirements_met(armed))
		assert(session.damage_item_durability(instance_id, instance.durability) > 0)
		var broken := BattleParticipant.from_hero(source)
		assert(_preview(broken) == baseline)
		assert(session._receive_item("warhammer", 1) == 1)
		if source.equipped_weapon_id != "warhammer":
			assert(session.equip_item("warhammer"))
		var heavy := BattleParticipant.from_hero(source)
		assert(_preview(heavy) == damage if id == "luma" else _preview(heavy) > damage)
		if id not in ["volcha", "luma", "petushan"]:
			assert(_strike(heavy, _enemy()).raw_damage == _preview(heavy))
		else:
			assert(not ability.requirements_met(heavy))


func _test_intercepted_strike() -> void:
	var actor := _hero("luma")
	var living := _enemy()
	var undead := _enemy("rabbit_cadaver")
	undead.participant_id = "protector"
	var context := BattleContext.new({"hero": actor, "enemy": living, "protector": undead}, null, 0, {}, {"enemy": "protector"})
	var outcome := AbilityExecutor.execute(context, "hero", "enemy", actor.personal_ability_ids[0])
	assert(outcome.success)
	var hits: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.type == "attack")
	assert(hits.size() == 1 and hits[0].target_id == "protector")
	assert(hits[0].raw_damage == 3)
	assert(undead.statuses.has("luma_spark_blindness") and not living.statuses.has("luma_spark_blindness"))


func _test_damage_sources() -> void:
	var basic := AbilityCatalog.get_ability(AbilityCatalog.UNARMED_ABILITY_ID)
	for id in ["volcha", "petushan", "burolom", "luma"]:
		var source := HeroState.new(HeroCatalog.get_hero(id))
		if not source.equipped_weapon_id.is_empty():
			assert(source.unequip_item(source.equipped_weapon_id))
		var unarmed := BattleParticipant.from_hero(source)
		var baseline := AbilityExecutor.preview_damage(unarmed, basic, basic.effects[0])
		var special := AbilityCatalog.get_ability(unarmed.personal_ability_ids[0]).duplicate(true) as AbilityDefinition
		if id != "luma":
			special.damage_source = AbilityDefinition.DamageSource.WEAPON
		var weapon := ItemCatalog.get_item("dagger" if id != "burolom" else "warhammer")
		assert(source.equip_item(weapon))
		var instance := ItemInstance.create("source_test_weapon", weapon)
		instance.quality_id = "masterwork"
		instance.affix_ids = ["edge"]
		instance.modifiers["weapon_damage"] = 2
		source.item_instances[instance.instance_id] = instance
		source.equipped_instance_ids["main_hand"] = instance.instance_id
		var actor := BattleParticipant.from_hero(source)
		var ordinary := AbilityCatalog.get_ability(MonsterWeaponStrike.ability_id(weapon.item_id))
		var actual_weapon := instance.stat("weapon_damage")
		assert(actual_weapon > weapon.weapon_damage)
		var power := BattleMath.melee_power(actual_weapon, 0, actor.effective_strength())
		assert(AbilityExecutor.preview_damage(actor, ordinary, ordinary.effects[0]) == floori(power))
		assert(AbilityExecutor.preview_damage(actor, basic, basic.effects[0]) == baseline)
		assert(not basic.uses_weapon_damage(actor))
		var expected := AbilityExecutor.preview_damage(actor, special, special.effects[0])
		if id == "luma":
			assert(expected == AbilityExecutor.preview_damage(unarmed, special, special.effects[0]))
			# Старые магические определения тоже не наследуют физический урон.
			special.damage_source = AbilityDefinition.DamageSource.LEGACY
			assert(AbilityExecutor.preview_damage(actor, special, special.effects[0]) == expected)
		else:
			assert(expected == floori(power * special.effects[0].effective_damage_multiplier()))
		assert(BattleAbilityTooltip.describe(special, actor).contains("Урон: %d" % expected))
		var result := AbilityExecutor.execute_definition(BattleContext.new({"hero": actor, "enemy": _enemy()}), "hero", "enemy", special)
		assert(result.success, str(result))
		var hits: Array = result.events.filter(func(e: Dictionary) -> bool: return e.type == "attack")
		assert(hits.size() == 1 and hits[0].raw_damage == expected)
		var broken := actor._hero_snapshot.item_instances[instance.instance_id] as ItemInstance
		broken.durability = 0
		assert(actor.weapon_damage(ItemDefinition.WeaponKind.MELEE) == 0)
		assert(not ordinary.requirements_met(actor))
		assert(AbilityExecutor.preview_damage(actor, basic, basic.effects[0]) == baseline)
	# Посох ещё не входит в каталог; проверяем независимый физический и магический источники на ресурсе с такими же свойствами.
	var staff := ItemCatalog.get_item("greatsword").duplicate(true) as ItemDefinition
	staff.weapon_traits = ["magic_focus"]
	var cache: Dictionary = ResourceCatalog._resources_by_directory[ItemCatalog.ITEM_DIRECTORY]
	var original: ItemDefinition = cache[staff.item_id]
	cache[staff.item_id] = staff
	for id in ["burolom", "luma"]:
		var source := HeroState.new(HeroCatalog.get_hero(id))
		var initial := BattleParticipant.from_hero(source)
		var spark := AbilityCatalog.get_ability("luma_wandering_spark")
		var magic_base := AbilityExecutor.preview_damage(initial, spark, spark.effects[0])
		assert(source.equip_item(staff))
		var actor := BattleParticipant.from_hero(source)
		var ordinary := AbilityCatalog.get_ability(MonsterWeaponStrike.ability_id(staff.item_id))
		assert(ordinary.requirements_met(actor))
		var physical := AbilityExecutor.preview_damage(actor, ordinary, ordinary.effects[0])
		assert(physical == floori(actor.melee_attack_value()))
		var result := AbilityExecutor.execute_definition(BattleContext.new({"hero": actor, "enemy": _enemy()}), "hero", "enemy", ordinary)
		assert(result.success, str(result))
		var hits: Array = result.events.filter(func(e: Dictionary) -> bool: return e.type == "attack")
		assert(hits.size() == 1 and hits[0].raw_damage == physical)
		assert(AbilityExecutor.preview_damage(actor, spark, spark.effects[0]) == magic_base)
	cache[staff.item_id] = original


func _test_wolf_weapon_requirement() -> void:
	var source := HeroState.new(HeroCatalog.get_hero("volcha"))
	var ability := AbilityCatalog.get_ability("volcha_wolf_lunge")
	assert(ability.damage_source == AbilityDefinition.DamageSource.WEAPON)
	assert(ability.get_description().contains("короткое оружие"))
	for weapon_id in ["", "sword", "warhammer", "dagger"]:
		if not source.equipped_weapon_id.is_empty():
			assert(source.unequip_item(source.equipped_weapon_id))
		if not weapon_id.is_empty():
			assert(source.equip_item(ItemCatalog.get_item(weapon_id)))
		var actor := BattleParticipant.from_hero(source)
		var target := _enemy()
		var context := BattleContext.new({"hero": actor, "enemy": target})
		var allowed: bool = weapon_id == "dagger"
		assert(ability.requirements_met(actor) == allowed)
		var energy := actor.current_energy()
		var hp := target.health
		if allowed:
			var ordinary := AbilityCatalog.get_ability(MonsterWeaponStrike.ability_id(weapon_id))
			assert(_preview(actor, target) == AbilityExecutor.preview_damage(actor, ordinary, ordinary.effects[0], target))
			var expected := _preview(actor, target)
			assert(_strike(actor, target).raw_damage == expected)
		else:
			var result := AbilityExecutor.execute(context, "hero", "enemy", ability.ability_id)
			assert(not result.success and result.events.is_empty())
			assert(actor.current_energy() == energy and target.health == hp)
	var dagger := ItemCatalog.get_item("dagger")
	var instance := ItemInstance.create("lunge_dagger", dagger)
	instance.durability = 0
	source.item_instances[instance.instance_id] = instance
	source.equipped_instance_ids["main_hand"] = instance.instance_id
	var broken := BattleParticipant.from_hero(source)
	assert(not ability.requirements_met(broken))
	var target := _enemy()
	var energy := broken.current_energy()
	var hp := target.health
	var result := AbilityExecutor.execute(BattleContext.new({"hero": broken, "enemy": target}), "hero", "enemy", ability.ability_id)
	assert(not result.success and result.events.is_empty())
	assert(broken.current_energy() == energy and target.health == hp)
	instance.durability = dagger.base_durability()
	assert(ability.requirements_met(BattleParticipant.from_hero(source)))
	var cache: Dictionary = ResourceCatalog._resources_by_directory[ItemCatalog.ITEM_DIRECTORY]
	var sword := ItemCatalog.get_item("sword")
	var alternative := sword.duplicate(true) as ItemDefinition
	alternative.weapon_type_id = "short_blade"
	alternative.weapon_traits = ["short"]
	cache[sword.item_id] = alternative
	var alternate_source := HeroState.new(HeroCatalog.get_hero("volcha"))
	assert(alternate_source.equip_item(alternative))
	assert(ability.requirements_met(BattleParticipant.from_hero(alternate_source)))
	alternative.weapon_traits = ["magic_focus"]
	alternative.two_handed = true
	alternative.weapon_type_id = "magic_staff"
	assert(not ability.requirements_met(BattleParticipant.from_hero(alternate_source)))
	cache[sword.item_id] = sword


func _test_control_pass_weapon_requirement() -> void:
	var ability := AbilityCatalog.get_ability("burolom_control_pass")
	assert(ability.damage_source == AbilityDefinition.DamageSource.WEAPON)
	assert(ability.get_description().contains("двуручное оружие"))
	var source := HeroState.new(HeroCatalog.get_hero("burolom"))
	var compatible := ["burolom_drill", "greatsword", "halberd", "warhammer"]
	assert(ability.requirements_met(BattleParticipant.from_hero(source)))
	for weapon_id in ["", "dagger", "sword", "mace", "spear"] + compatible:
		if not source.equipped_weapon_id.is_empty():
			assert(source.unequip_item(source.equipped_weapon_id))
		if not weapon_id.is_empty():
			assert(source.equip_item(ItemCatalog.get_item(weapon_id)))
		var actor := BattleParticipant.from_hero(source)
		var target := _enemy()
		var allowed: bool = weapon_id in compatible
		assert(ability.requirements_met(actor) == allowed, weapon_id)
		var energy := actor.current_energy()
		var hp := target.health
		if allowed:
			var power := actor.melee_attack_value()
			assert(_preview(actor, target) == floori(power * ability.effects[0].damage_multiplier))
			target.defense = 2
			assert(_preview(actor, target) == floori(power * ability.effects[0].vs_protected_multiplier))
			assert(_strike(actor, target).raw_damage == floori(power * ability.effects[0].vs_protected_multiplier))
		else:
			var result := AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": target}), "hero", "enemy", ability.ability_id)
			assert(not result.success and result.events.is_empty())
			assert(actor.current_energy() == energy and target.health == hp)
	var hammer := ItemCatalog.get_item("warhammer")
	var instance := ItemInstance.create("control_pass_hammer", hammer)
	instance.durability = 0
	source.item_instances[instance.instance_id] = instance
	source.equipped_instance_ids["main_hand"] = instance.instance_id
	assert(not ability.requirements_met(BattleParticipant.from_hero(source)))
	instance.durability = hammer.base_durability()
	var repaired := BattleParticipant.from_hero(source)
	assert(ability.requirements_met(repaired))
	repaired.equipped_shield_id = "shield"
	assert(not ability.requirements_met(repaired))
	var cache: Dictionary = ResourceCatalog._resources_by_directory[ItemCatalog.ITEM_DIRECTORY]
	var alternative := hammer.duplicate(true) as ItemDefinition
	cache[hammer.item_id] = alternative
	alternative.weapon_type_id = "magic_staff"
	alternative.weapon_traits = ["magic_focus"]
	var staff_actor := BattleParticipant.from_hero(source)
	assert(not ability.requirements_met(staff_actor))
	var ordinary := AbilityCatalog.get_ability(MonsterWeaponStrike.ability_id(hammer.item_id))
	assert(ordinary.requirements_met(staff_actor))
	for kind in ["ranged_bow", "ranged_crossbow"]:
		alternative.weapon_type_id = kind
		alternative.weapon_traits = []
		alternative.weapon_kind = ItemDefinition.WeaponKind.RANGED
		assert(not ability.requirements_met(BattleParticipant.from_hero(source)))
	cache[hammer.item_id] = hammer


func _test_spark_equipment() -> void:
	var ability := AbilityCatalog.get_ability("luma_wandering_spark")
	var source := HeroState.new(HeroCatalog.get_hero("luma"))
	var baseline := _preview(BattleParticipant.from_hero(source))
	var shield := ItemCatalog.get_item("shield")
	source.register_shield(shield)
	for weapon_id in ["", "sword", "warhammer"]:
		if not source.equipped_weapon_id.is_empty():
			assert(source.unequip_item(source.equipped_weapon_id))
		if not weapon_id.is_empty():
			assert(source.equip_item(ItemCatalog.get_item(weapon_id)))
		for with_shield in [false, true]:
			if with_shield and weapon_id == "warhammer":
				continue
			if with_shield:
				assert(source.equip_item(shield))
			elif not source.equipped_shield_id.is_empty():
				assert(source.unequip_item(source.equipped_shield_id))
			var actor := BattleParticipant.from_hero(source)
			var allowed: bool = weapon_id != "warhammer" and (weapon_id.is_empty() or not with_shield)
			assert(ability.requirements_met(actor) == allowed)
			assert(_preview(actor) == baseline)
			var target := _enemy()
			var energy := actor.current_energy()
			var result := AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": target}), "hero", "enemy", ability.ability_id)
			assert(result.success == allowed)
			if not allowed:
				assert(result.events.is_empty() and actor.current_energy() == energy and target.health == target.max_health)
				assert(target.statuses.is_empty())
	var hammer := ItemCatalog.get_item("warhammer")
	var cache: Dictionary = ResourceCatalog._resources_by_directory[ItemCatalog.ITEM_DIRECTORY]
	var staff := hammer.duplicate(true) as ItemDefinition
	staff.weapon_type_id = "magic_staff"
	staff.weapon_traits = ["magic_focus"]
	cache[hammer.item_id] = staff
	var instance := ItemInstance.create("spark_staff", staff)
	source.item_instances[instance.instance_id] = instance
	source.equipped_instance_ids["main_hand"] = instance.instance_id
	var caster := BattleParticipant.from_hero(source)
	assert(caster.free_hand_count() == 0 and ability.requirements_met(caster))
	assert(_strike(caster, _enemy()).raw_damage == baseline)
	instance.durability = 0
	assert(not ability.requirements_met(BattleParticipant.from_hero(source)))
	cache[hammer.item_id] = hammer
	var other_spell := AbilityCatalog.get_ability("luma_star_spear")
	assert(other_spell.requirements_met(BattleParticipant.from_hero(source)))


func _test_spark_blindness() -> void:
	var actor := _hero("luma")
	var target := _enemy()
	var ability := AbilityCatalog.get_ability("luma_wandering_spark")
	var blind := ability.effects[1]
	var stat := AbilityEffectDefinition.Stat.ACCURACY
	var clock := AbilityEffectDefinition.Clock.OWNER_PHASE
	var status_id := blind.status_id
	var initial_accuracy := target.accuracy_percent()
	assert(blind.requires_hit and blind.max_stacks == 3 and blind.duration_ticks == 3 and blind.effective_status_modifier() == -5)
	assert(DescriptionTemplate.unresolved_tokens(ability.get_description()).is_empty())
	var context := BattleContext.new({"hero": actor, "enemy": target}, null, 1)
	for index in range(4):
		context.current_tick = index + 1
		var result := AbilityExecutor.execute(context, "hero", "enemy", ability.ability_id)
		assert(result.success)
		var stacks := mini(index + 1, blind.max_stacks)
		assert(target.status_modifier(stat) == -5 * stacks)
		assert(target.accuracy_percent() == initial_accuracy - 5 * stacks)
		assert(result.events.filter(func(e: Dictionary) -> bool: return e.type == "status_applied").size() == int(index < 3))
		assert(target.statuses[status_id].instance_ticks.size() == stacks)
		if index < 2:
			target.advance_status_clock(clock, 10 + index)
	assert(target.statuses[status_id].instance_ticks.map(func(x: Dictionary) -> int: return x.ticks) == [1, 2, 3])
	var rooster_blind := AbilityCatalog.get_ability("petushan_not_in_brow_but_eye").effects[1]
	target.apply_status(rooster_blind, 20)
	assert(target.status_modifier(stat) == -15 + rooster_blind.effective_status_modifier())
	target.remove_status(rooster_blind.status_id)
	for remaining in [2, 1, 0]:
		target.advance_status_clock(clock, 30 + 2 - remaining)
		assert(target.status_modifier(stat) == -5 * remaining)
	assert(not target.statuses.has(status_id))
	# Броня поглощает HP-урон, но не отменяет попадание.
	target.defense = 100
	var hit := _strike(actor, target)
	assert(not hit.dodged and hit.hp_damage == 0)
	assert(target.status_modifier(stat) == -5)
	target.remove_status(status_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 601
	context.rng = rng
	actor.accuracy_bonus = -100
	target.base_dodge_percent = 100
	var missed := AbilityExecutor.execute(context, "hero", "enemy", ability.ability_id)
	assert(missed.success and missed.events.any(func(e: Dictionary) -> bool: return e.type == "attack" and e.dodged))
	assert(not target.statuses.has(status_id))


func _test_spark_round_clock() -> void:
	var source := HeroState.new(HeroCatalog.get_hero("luma"))
	source.agility = 100
	var battle := BattleState.begin(MonsterCatalog.get_monster("skeleton"), source, 612)
	var actor := battle.get_hero()
	actor.accuracy_bonus = 100
	var target := battle.get_enemy()
	target.health = 1000
	target.max_health = 1000
	target._base_max_health = 1000
	target.strength = 0
	actor.health = 1000
	actor.max_health = 1000
	actor._base_max_health = 1000
	assert(battle.start_round_combat().success)
	var ability := AbilityCatalog.get_ability("luma_wandering_spark")
	var status_id := ability.effects[1].status_id
	for round_index in range(5):
		assert(battle.prepare_next_round() == "hero")
		var selected := ability.ability_id if round_index < 3 else AbilityCatalog.UNARMED_ABILITY_ID
		assert(battle.run_round_turn("enemy", selected).success)
		assert(target.status_modifier(AbilityEffectDefinition.Stat.ACCURACY) == -5 * mini(round_index + 1, 5 - round_index))
		assert(battle.run_round_turn().success)
		var remaining := [1, 2, 2, 1, 0][round_index] as int
		assert(target.status_modifier(AbilityEffectDefinition.Stat.ACCURACY) == -5 * remaining)
	assert(not target.statuses.has(status_id))


func _test_round_arsenal_matrix() -> void:
	var cases := [
		["volcha", "dagger", "sword"],
		["burolom", "warhammer", "mace"],
		["luma", "sword", "warhammer"],
		["petushan", "dagger", "greatsword"],
	]
	for entry in cases:
		for prepared in [false, true]:
			for compatible in [false, true]:
				for enough_energy in [false, true]:
					var source := HeroState.new(HeroCatalog.get_hero(entry[0]))
					var ability_id: String = source.definition.personal_ability_ids[0]
					assert(source.equip_item(ItemCatalog.get_item(entry[1] if compatible else entry[2])))
					if not prepared:
						assert(source.save_action_slots(["", "", ""]))
					source.agility = 100
					var cost := AbilityCatalog.get_ability(ability_id).resource_cost("energy")
					source.energy = cost if enough_energy else 0
					var battle := BattleState.begin(MonsterCatalog.get_monster("skeleton"), source, 42610)
					var actor := battle.get_hero()
					var enemy := battle.get_enemy()
					enemy.max_health = 1000
					enemy._base_max_health = 1000
					enemy.health = 1000
					assert(battle.start_round_combat().success)
					assert(battle.prepare_next_round() == "hero")
					var allowed: bool = prepared and compatible and enough_energy
					assert(AbilityCatalog.round_hero_ability_ids(actor).has(ability_id) == prepared)
					assert(AbilityCatalog.round_hero_unavailable_reason(actor, ability_id).is_empty() == allowed)
					var energy := actor.current_energy()
					var hp := enemy.health
					var events := battle.events.size()
					var rng_state := battle.rng.state
					var slots := actor.action_chain.duplicate()
					var turn := battle.run_round_turn("enemy", ability_id)
					assert(turn.success == allowed, str([entry, prepared, compatible, enough_energy, turn]))
					assert(actor.action_chain == slots and source.get_saved_action_slots() == slots)
					if allowed:
						assert(actor.current_energy() == energy - cost and battle.round_turn_count == 1)
						assert(turn.events.filter(func(e: Dictionary) -> bool: return e.type == "resource_spent").size() == 1)
					else:
						assert(actor.current_energy() == energy and enemy.health == hp)
						assert(battle.events.size() == events and battle.round_turn_count == 0 and battle.rng.state == rng_state)
						assert(turn.events.is_empty())
						var ordinary := AbilityCatalog.equipped_weapon_ability_id(actor)
						assert(battle.run_round_turn("enemy", ordinary).success)
						assert(actor.current_energy() == energy and battle.round_turn_count == 1)


func _test_normal_strike_no_pierce() -> void:
	var source := HeroState.new(HeroCatalog.get_hero("volcha"))
	assert(source.equip_item(ItemCatalog.get_item("dagger")))
	var actor := BattleParticipant.from_hero(source)
	actor.strength = 18
	var ordinary := AbilityCatalog.get_ability(MonsterWeaponStrike.ability_id("dagger"))
	var guarded := _enemy()
	guarded.defense = 100
	guarded.block_armor = 10
	var hit := AbilityExecutor.execute(BattleContext.new({"hero": actor, "enemy": guarded}), "hero", "enemy", ordinary.ability_id)
	assert(hit.success)
	var attacks: Array = hit.events.filter(func(e: Dictionary) -> bool: return e.type == "attack")
	assert(attacks.size() == 1 and attacks[0].raw_damage == 10 and attacks[0].hp_damage == 0)
	assert(guarded.health == guarded.max_health)
	guarded.block_armor = 10
	var lunge := _strike(actor, guarded)
	assert(lunge.raw_damage == 10 and lunge.hp_damage == 5)
