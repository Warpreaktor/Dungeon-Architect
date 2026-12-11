extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var skeleton: MonsterDefinition = MonsterCatalog.get_monster("skeleton")
	var weapon: ItemDefinition = ItemCatalog.get_item("sword")
	var shield: ItemDefinition = ItemCatalog.get_item("shield")
	assert(weapon != null and shield != null)
	assert(ItemCatalog.equipment_ids().has(weapon.item_id))
	assert(ItemCatalog.equipment_ids().has(shield.item_id))
	assert(MonsterWeaponStrike.weapon_pool().has(weapon.item_id))

	var armed: BattleParticipant = BattleParticipant.from_monster(skeleton)
	armed.equipped_weapon_id = weapon.item_id
	var weapon_ability_id := MonsterWeaponStrike.ability_id(weapon.item_id)
	var strike: AbilityDefinition = AbilityCatalog.get_ability(weapon_ability_id)
	assert(strike != null and strike.validation_error().is_empty())
	assert(strike.requirements_met(armed))
	assert(AbilityExecutor.preview_damage(armed, strike, strike.effects[0]) > 0)
	armed.equipped_weapon_id = ""
	assert(not strike.requirements_met(armed))
	assert(armed.weapon_damage(ItemDefinition.WeaponKind.MELEE) == 0)

	var shielded_definition: MonsterDefinition = skeleton.duplicate(true) as MonsterDefinition
	shielded_definition.weapon_spawn_chance_percent = 0
	shielded_definition.shield_item_id = shield.item_id
	var shielded: BattleParticipant = BattleParticipant.from_monster(shielded_definition)
	assert(shielded.equipped_shield_id == shield.item_id)
	assert(shielded.has_serviceable_shield())
	shielded.prepare_block()
	assert(shielded.block_armor == shield.defense_bonus)
	var blocked: int = shielded.receive_damage(shield.defense_bonus + 5)
	assert(blocked == 5)
	assert(shielded.last_shield_blocked == shield.defense_bonus)
	assert(shielded.last_shield_broken.is_empty())
	assert(shielded.has_serviceable_shield())
	assert(shielded.preview_block_armor() == shield.defense_bonus)

	var no_shield: BattleParticipant = BattleParticipant.from_monster(skeleton)
	assert(not no_shield.has_serviceable_shield())
	no_shield.prepare_block()
	assert(no_shield.block_armor == BattleMath.RULES.unarmed_block_armor)

	var guarded: BattleState = BattleState.begin(shielded_definition, null, 1982)
	assert(guarded.get_enemy().has_serviceable_shield())
	assert(guarded.get_enemy().equipped_shield_id == shield.item_id)
	assert(guarded.get_enemy().personal_ability_ids.has("skeleton_rusty_slash"))
	assert(guarded.get_enemy().action_chain.has("skeleton_rusty_slash"))

	var forced: MonsterDefinition = skeleton.duplicate(true) as MonsterDefinition
	forced.weapon_spawn_chance_percent = 100
	forced.shield_item_id = shield.item_id
	for seed in range(20):
		var state := BattleState.begin(forced, null, seed)
		var actor: BattleParticipant = state.get_enemy()
		assert(not actor.equipped_weapon_id.is_empty())
		var drawn_weapon: ItemDefinition = ItemCatalog.get_item(actor.equipped_weapon_id)
		assert(drawn_weapon != null)
		assert(actor.has_serviceable_shield() == not drawn_weapon.two_handed)
		assert(actor.action_chain.has(MonsterWeaponStrike.ability_id(drawn_weapon.item_id)))

	var unarmed_definition: MonsterDefinition = skeleton.duplicate(true) as MonsterDefinition
	unarmed_definition.personal_ability_ids.clear()
	unarmed_definition.guaranteed_card_ids.clear()
	unarmed_definition.weapon_spawn_chance_percent = 0
	var natural: BattleState = BattleState.begin(unarmed_definition, null, 44)
	assert(natural.get_enemy().equipped_weapon_id.is_empty())
	assert(natural.get_enemy().action_chain.has("basic_strike"))
	assert(AbilityCatalog.known_ability_ids(natural.get_enemy()).has("basic_strike"))

	var party: Array[MonsterDefinition] = [skeleton, skeleton]
	var group: BattleState = BattleState.begin_for_encounter(party, [], 511)
	assert(group != null)
	assert(group.enemy_ids().size() == 2)
	for actor_id in group.enemy_ids():
		var participant: BattleParticipant = group.get_participant(actor_id)
		assert(participant != null)
		assert(participant.monster_loadout_selected)
		assert(not participant.action_chain.is_empty())
	assert(group.get_participant(group.enemy_ids()[0]) != group.get_participant(group.enemy_ids()[1]))

	var boss: MonsterDefinition = MonsterCatalog.get_monster("rabbit_symbiont")
	var encounter: BattleState = BattleState.begin_for_encounter([boss], [], 511)
	assert(encounter != null and encounter.battle_bond != null)
	assert(encounter.enemy_ids().size() == 2)
	var companion: BattleParticipant = encounter.get_participant(encounter.bond_guardian_id)
	var commander: BattleParticipant = encounter.get_participant(encounter.bond_commander_id)
	assert(companion != null and commander != null)
	assert(encounter.bond_mounted and not commander.is_targetable)
	var initial: Array[String] = commander.action_chain.duplicate()
	encounter._bond_change_form(false)
	assert(not encounter.bond_mounted and commander.is_targetable)
	assert(not commander.action_chain.is_empty())
	encounter._bond_change_form(true)
	assert(encounter.bond_mounted and not commander.is_targetable)
	assert(commander.action_chain == initial)
	assert(companion.monster_loadout_selected and commander.monster_loadout_selected)
	print("DA-4.27.6: monster weapons, shields, natural attacks, groups and boss forms OK")
	quit()
