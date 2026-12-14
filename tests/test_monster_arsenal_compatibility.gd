extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var skeleton: MonsterDefinition = MonsterCatalog.get_monster("skeleton")
	var armed := BattleParticipant.from_monster(skeleton)
	var basic := AbilityCatalog.get_ability(skeleton.basic_ability_id)
	assert(basic.requirements_met(armed))
	assert(armed.personal_armament_state().definition == skeleton.personal_armament)
	var natural_definition := skeleton.duplicate(true) as MonsterDefinition
	natural_definition.personal_armament = null
	var natural := BattleParticipant.from_monster(natural_definition)
	assert(not basic.requirements_met(natural))
	assert(natural.personal_armament_damage() == 0)
	assert(natural.preview_block_armor() == armed.preview_block_armor())
	for actor in [armed, natural]:
		actor.defense = 0
		actor.prepare_block(BattleMath.USE_DEFAULT_BLOCK_ARMOR)
		var protection: int = actor.block_armor
		var damage: int = protection + 1
		assert(actor.receive_damage(damage) == damage - protection)
		assert(actor.last_block_absorbed == protection and actor.block_armor == 0)
	assert(AbilityCatalog.get_ability("monster_weapon_sword") == null)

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
	print("Monster armaments, natural attacks, blocks, groups and boss forms OK")
	quit()
