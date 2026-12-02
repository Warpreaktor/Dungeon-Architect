extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	_test_wolf_lunge()
	_test_peck()
	_test_control_pass()
	_test_wandering_spark()
	_test_equipment()
	_test_intercepted_strike()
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
	var actor := _hero("volcha")
	actor.strength = 20
	var target := _enemy()
	target.defense = 2
	target.block_armor = 10
	var ability := AbilityCatalog.get_ability(actor.personal_ability_ids[0])
	assert(ability.effects[0].armor_pierce_fraction == 0.5)
	assert(ability.get_description().contains("50%"))
	var hit := _strike(actor, target)
	assert(hit.raw_damage == 10 and hit.hp_damage == 5)
	assert(hit.armor_absorbed == 2 and hit.block_absorbed == 3)


func _test_peck() -> void:
	var actor := _hero("petushan")
	actor.strength = 16
	var target := _enemy()
	var ability := AbilityCatalog.get_ability(actor.personal_ability_ids[0])
	assert(ability.get_description().contains("50%") and ability.get_description().contains("25%"))
	target.health = 51
	assert(_preview(actor, target) == 8)
	target.health = 50
	assert(_preview(actor, target) == 8)
	target.health = 49
	assert(_preview(actor, target) == 10)
	assert(_strike(actor, target).hp_damage == 10)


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
	assert(_strike(actor, guarded).shield_blocked > 0)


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
		assert(damage > baseline, id)
		assert(BattleAbilityTooltip.describe(ability, armed).contains("Урон: %d" % damage))
		assert(_strike(armed, _enemy()).raw_damage == damage)
		assert(session.damage_item_durability(instance_id, instance.durability) > 0)
		var broken := BattleParticipant.from_hero(source)
		assert(_preview(broken) == baseline)
		assert(session._receive_item("warhammer", 1) == 1)
		if source.equipped_weapon_id != "warhammer":
			assert(session.equip_item("warhammer"))
		var heavy := BattleParticipant.from_hero(source)
		assert(_preview(heavy) > damage)
		assert(_strike(heavy, _enemy()).raw_damage == _preview(heavy))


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
