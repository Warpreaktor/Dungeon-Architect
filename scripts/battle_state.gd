class_name BattleState
extends RefCounted

const SUPPORT_ENEMY_ID: String = "enemy_support"

class EnemyRuntime:
	var definition: MonsterDefinition
	var initial_chain: Array[String] = []
	var profile_id: String = ""
	var intermission_usage: Dictionary = {}

## Независимое от сцены состояние боя. Не управляет камерой и кнопками.
## Фазы управляются BattleFlow, участники адресуются только через ID.
var participants: Dictionary = {}
var positions: Dictionary = {}
var formation_slots: Dictionary = {}
var hero_id: String = "hero"
var party_hero_ids: Array[String] = []
var enemy_id: String = "enemy"
var support_enemy_id: String = SUPPORT_ENEMY_ID
var _enemy_runtime: Dictionary = {}
var enemy_definition: MonsterDefinition:
	get:
		return _runtime_for(enemy_id).definition
	set(value):
		_runtime_for(enemy_id).definition = value
var current_enemy_profile_id: String:
	get:
		return _runtime_for(enemy_id).profile_id
	set(value):
		_runtime_for(enemy_id).profile_id = value
var initial_enemy_chain: Array[String]:
	get:
		return _runtime_for(enemy_id).initial_chain
	set(value):
		_runtime_for(enemy_id).initial_chain = value
var enemy_intermission_usage: Dictionary:
	get:
		return _runtime_for(enemy_id).intermission_usage
	set(value):
		_runtime_for(enemy_id).intermission_usage = value
var support_enemy_definition: MonsterDefinition:
	get:
		return _runtime_for(support_enemy_id).definition
	set(value):
		_runtime_for(support_enemy_id).definition = value
var support_initial_chain: Array[String]:
	get:
		return _runtime_for(support_enemy_id).initial_chain
	set(value):
		_runtime_for(support_enemy_id).initial_chain = value
var support_profile_id: String:
	get:
		return _runtime_for(support_enemy_id).profile_id
	set(value):
		_runtime_for(support_enemy_id).profile_id = value
var support_intermission_usage: Dictionary:
	get:
		return _runtime_for(support_enemy_id).intermission_usage
	set(value):
		_runtime_for(support_enemy_id).intermission_usage = value
var locked_hero_arsenal: Array[String] = []
var manual_combat_active: bool = false
var manual_used_slots: Array[int] = []
var _manual_phase_start: int = 0
var battle_bond: BattleBondDefinition
var bond_guardian_id: String = ""
var bond_commander_id: String = ""
var bond_mounted: bool = false
var bond_marked_target_id: String = ""
var intercept_targets: Dictionary = {}
var is_victory: bool = false
var is_defeat: bool = false
var last_counter_damage: int = 0
var last_blocked_damage: int = 0
var turn_index: int = 0
var events: Array[Dictionary] = []
var flow: BattleFlow = BattleFlow.new()
var tick_policy: BattleTurnPolicy = BattleTurnPolicy.new()
var next_enemy_clash_cursor: int = 0
var round_number: int = 0
var round_order: Array[String] = []
var round_cursor: int = 0
var round_tie_order: Dictionary = {}
var round_turn_count: int = 0
var round_combat_active: bool = false
var _prepared_turn_actor: String = ""
var _prepared_turn_event_start: int = 0
var last_phase_events: Array[Dictionary] = []
## One RNG for reproducible combat decisions.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func begin(monster: MonsterDefinition, hero: HeroState = null, rng_seed: int = -1) -> BattleState:
	var heroes: Array[HeroState] = []
	if hero != null:
		heroes.append(hero)
	return begin_for_party(monster, heroes, rng_seed)


static func begin_for_party(monster: MonsterDefinition, heroes: Array[HeroState], rng_seed: int = -1) -> BattleState:
	var state := BattleState.new()
	if rng_seed < 0:
		state.rng.randomize()
	else:
		state.rng.seed = rng_seed
	state._register_enemy(monster, state.enemy_id)
	for index in range(heroes.size()):
		var member: HeroState = heroes[index]
		if member == null:
			continue
		var participant_id: String = state.hero_id if index == 0 else "hero_%d" % (index + 1)
		var fighter: BattleParticipant = BattleParticipant.from_hero(member, participant_id)
		fighter.action_chain = member.get_saved_action_slots()
		state.participants[participant_id] = fighter
		state.party_hero_ids.append(participant_id)
		state.formation_slots[participant_id] = member.formation_slot
	return state


static func encounter_members(monsters: Array[MonsterDefinition]) -> Array[MonsterDefinition]:
	if not MonsterCatalog.valid_encounter(monsters):
		return []
	var bond: BattleBondDefinition = monsters[0].battle_bond
	if bond != null:
		return [MonsterCatalog.get_monster(bond.companion_monster_id), monsters[0]]
	return monsters.duplicate()


static func begin_for_encounter(monsters: Array[MonsterDefinition], heroes: Array[HeroState], rng_seed: int = -1) -> BattleState:
	var members := encounter_members(monsters)
	if members.is_empty():
		return null
	var bond: BattleBondDefinition = monsters[0].battle_bond
	var state: BattleState = begin_for_party(members[0], heroes, rng_seed)
	if bond != null:
		state._register_enemy(members[1], state.support_enemy_id)
		state.configure_bond(bond, state.enemy_id, state.support_enemy_id)
	else:
		for index in range(1, members.size()):
			state.add_enemy(members[index])
	return state


func _runtime_for(actor_id: String) -> EnemyRuntime:
	if not _enemy_runtime.has(actor_id):
		_enemy_runtime[actor_id] = EnemyRuntime.new()
	return _enemy_runtime[actor_id] as EnemyRuntime


func enemy_definition_for(actor_id: String) -> MonsterDefinition:
	return _runtime_for(actor_id).definition if _enemy_runtime.has(actor_id) else null


func _register_enemy(definition: MonsterDefinition, actor_id: String) -> BattleParticipant:
	if definition == null or participants.has(actor_id):
		return null
	definition = MonsterVariantFactory.roll(definition, rng)
	var actor: BattleParticipant = BattleParticipant.from_monster(definition, actor_id)
	var drawn := MonsterCardDraw.draw(definition, actor, rng)
	actor.personal_ability_ids = drawn.duplicate()
	if definition.uses_tiered_loadout():
		actor.learned_ability_ids.clear()
	actor.monster_loadout_selected = true
	actor.action_chain = drawn if MonsterAiPlanner.uses_round_selection(definition) else drawn.slice(0, actor.action_slot_capacity)
	participants[actor_id] = actor
	var runtime: EnemyRuntime = _runtime_for(actor_id)
	runtime.definition = definition
	runtime.initial_chain = actor.action_chain.duplicate()
	return actor


func add_enemy(definition: MonsterDefinition) -> BattleParticipant:
	if round_combat_active or manual_combat_active or flow.stage != BattleFlow.Stage.PREPARATION or is_victory or is_defeat:
		return null
	var ids: Array[String] = enemy_ids()
	var definitions: Array[MonsterDefinition] = []
	for actor_id in ids:
		definitions.append(enemy_definition_for(actor_id))
	definitions.append(definition)
	if not MonsterCatalog.valid_encounter(definitions):
		return null
	for index in range(MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS):
		var actor_id: String = enemy_id if index == 0 else (support_enemy_id if index == 1 else "enemy_%d" % (index + 1))
		if not participants.has(actor_id):
			return _register_enemy(definition, actor_id)
	return null


func visible_enemy_ids() -> Array[String]:
	var result: Array[String] = []
	for actor_id in enemy_ids():
		var actor: BattleParticipant = get_participant(actor_id)
		if actor.is_alive() and actor.is_targetable:
			result.append(actor_id)
	return result


func start_round_combat() -> Dictionary:
	if round_combat_active or manual_combat_active or flow.stage == BattleFlow.Stage.FINISHED or is_victory or is_defeat:
		return {"success": false, "reason": "Бой уже запущен или завершён"}
	for actor_id in enemy_ids():
		var actor: BattleParticipant = get_participant(actor_id)
		if actor == null or not actor.is_alive():
			continue
		if actor.action_chain.is_empty() and not MonsterAiPlanner.uses_round_selection(enemy_definition_for(actor_id)):
			return {"success": false, "reason": "Нет приёмов противника"}
	round_combat_active = true
	round_number = 0
	round_cursor = 0
	round_turn_count = 0
	round_order.clear()
	round_tie_order.clear()
	_prepared_turn_actor = ""
	return {"success": true}


func next_round_actor_id() -> String:
	if not round_combat_active or is_victory or is_defeat:
		return ""
	if round_order.is_empty() or round_cursor >= round_order.size():
		return ""
	for index in range(round_cursor, round_order.size()):
		var actor: BattleParticipant = get_participant(round_order[index])
		if actor != null and actor.is_alive():
			return round_order[index]
	return ""


func combat_item_actor_id() -> String:
	if is_victory or is_defeat or flow.stage == BattleFlow.Stage.FINISHED:
		return ""
	var actor_id: String = hero_id
	if round_combat_active:
		actor_id = _prepared_turn_actor
		if actor_id.is_empty() or actor_id != next_round_actor_id():
			return ""
	elif not flow.can_use_item():
		return ""
	var actor: BattleParticipant = get_participant(actor_id)
	return actor_id if actor_id in hero_ids() and actor != null and actor.is_alive() and not create_context().action_blocked(actor_id) else ""


func prepare_next_round() -> String:
	if not round_combat_active or is_victory or is_defeat:
		return ""
	var event_start: int = events.size()
	while not (is_victory or is_defeat):
		var actor_id: String = next_round_actor_id()
		if actor_id.is_empty():
			_open_round()
			actor_id = next_round_actor_id()
		if actor_id.is_empty():
			return ""
		if _prepared_turn_actor == actor_id:
			return actor_id
		_prepared_turn_event_start = event_start
		_prepared_turn_actor = actor_id
		var actor: BattleParticipant = get_participant(actor_id)
		_advance_round_status_clocks(actor_id)
		events.append_array(EnergyAbilityResolver.at_turn_start(create_context(), actor))
		update_outcome()
		if is_victory or is_defeat:
			_prepared_turn_actor = ""
			round_combat_active = false
			return ""
		if actor.is_alive():
			return actor_id
		round_cursor = round_order.find(actor_id) + 1
		_prepared_turn_actor = ""
	return ""


func _open_round() -> void:
	var active: Array[String] = []
	for id in hero_ids() + enemy_ids():
		var actor: BattleParticipant = get_participant(id)
		if actor != null and actor.is_alive():
			active.append(id)
	active.sort()
	for index in range(active.size() - 1, 0, -1):
		var position: int = rng.randi_range(0, index) if round_number == 0 else index
		if round_number == 0:
			var other_id: String = active[position]
			active[position] = active[index]
			active[index] = other_id
	if round_number == 0:
		for index in range(active.size()):
			round_tie_order[active[index]] = index
	round_order = BattleClashPlanner.ordered_actors(participants, active, round_tie_order)
	round_cursor = 0
	round_number += 1
	for actor in participants.values():
		if actor != null:
			(actor as BattleParticipant).fury_gained_this_round = 0
	events.append({"type": "round_started", "round": round_number, "order": round_order.duplicate()})


func skip_round_turn() -> Dictionary:
	return run_round_turn("", "", true)


func run_round_turn(selected_target_id: String = "", selected_ability_id: String = "", voluntary_skip: bool = false) -> Dictionary:
	if voluntary_skip and (not selected_target_id.is_empty() or not selected_ability_id.is_empty()):
		return {"success": false, "reason": "Пропуск хода не требует цели или приёма", "events": []}
	if not round_combat_active or is_victory or is_defeat:
		return {"success": false, "reason": "Бой не активен", "events": []}
	var actor_id: String = prepare_next_round()
	if actor_id.is_empty():
		return {"success": false, "reason": "Нет живых участников", "events": []}
	var actor: BattleParticipant = get_participant(actor_id)
	var is_hero: bool = actor_id in hero_ids()
	if voluntary_skip and (not is_hero or actor == null or not actor.is_alive()):
		return {"success": false, "reason": "Пропуск доступен только живому герою в его ход", "events": []}
	var ability_id: String = selected_ability_id
	var slot_index: int = -1
	var skipped: bool = false
	var enemy_target_id: String = ""
	var dynamic_enemy: bool = not is_hero and MonsterAiPlanner.uses_round_selection(enemy_definition_for(actor_id))
	if create_context().action_blocked(actor_id):
		skipped = true
	elif is_hero:
		if voluntary_skip:
			skipped = true
		elif ability_id.is_empty():
			if AbilityCatalog.has_round_action(actor, create_context()):
				return {"success": false, "reason": "Выберите приём", "events": []}
			skipped = true
		else:
			var problem: String = AbilityCatalog.round_hero_unavailable_reason(actor, ability_id)
			if not problem.is_empty():
				return {"success": false, "reason": problem, "events": []}
			var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
			if not create_context().target_ids(actor_id, ability).has(selected_target_id):
				return {"success": false, "reason": "Выберите допустимую цель", "events": []}
			slot_index = AbilityCatalog.round_hero_ability_ids(actor).find(ability_id)
	elif dynamic_enemy:
		var decision: Dictionary = MonsterAiPlanner.choose_round_action(enemy_definition_for(actor_id), create_context(), actor_id, round_number)
		skipped = decision.is_empty()
		ability_id = str(decision.get("ability_id", ""))
		enemy_target_id = str(decision.get("target_id", ""))
	else:
		if actor.action_chain.is_empty():
			return {"success": false, "reason": "Нет приёмов противника", "events": []}
		if actor.action_cursor >= actor.action_chain.size():
			actor.action_cursor = 0
		if actor.action_cursor == 0:
			_prepare_round_enemy(actor_id)
		slot_index = actor.action_cursor
		ability_id = actor.action_chain[slot_index]
		actor.action_cursor = (actor.action_cursor + 1) % actor.action_chain.size()
		var enemy_ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
		if enemy_ability == null or not AbilityCatalog.can_prepare(actor, ability_id) or create_context().target_ids(actor_id, enemy_ability).is_empty():
			var available: Array[String] = []
			var attacks: Array[String] = []
			for known_id in AbilityCatalog.known_ability_ids(actor):
				var candidate: AbilityDefinition = AbilityCatalog.get_ability(known_id)
				if candidate != null and not candidate.passive and candidate.unavailable_reason(actor).is_empty() and not create_context().target_ids(actor_id, candidate).is_empty():
					available.append(known_id)
					if candidate.category == AbilityDefinition.Category.ATTACK:
						attacks.append(known_id)
			if available.is_empty():
				skipped = true
				slot_index = -1
			else:
				ability_id = attacks[0] if not attacks.is_empty() else available[0]
	var start_event: int = _prepared_turn_event_start
	var tick: int = round_turn_count + 1
	round_turn_count = tick
	round_cursor = round_order.find(actor_id) + 1
	events.append({"type": "turn", "round": round_number, "tick": tick, "actor_id": actor_id,
		"slot_index": slot_index})
	if skipped:
		events.append({"type": "turn_skipped", "actor_id": actor_id, "tick": tick,
			"voluntary": voluntary_skip and is_hero})
		_consume_grip_turn(actor_id)
	else:
		events.append({"type": "action_start", "actor_id": actor_id,
			"ability_id": ability_id, "slot_index": slot_index, "tick": tick})
		var target_id: String = selected_target_id
		if not is_hero:
			var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
			if dynamic_enemy:
				target_id = enemy_target_id
			elif ability != null and ability.validation_error().is_empty() and ability.unavailable_reason(actor).is_empty() and AbilityCatalog.knows_ability(actor, ability_id):
				target_id = create_context().choose_target_id(actor_id, ability)
			if not target_id.is_empty():
				events.append({"type": "enemy_target_selected", "actor_id": actor_id,
					"target_id": target_id, "ability_id": ability_id, "round": round_number, "tick": tick})
		var outcome: Dictionary = execute_ability(actor_id, target_id, ability_id)
		if dynamic_enemy:
			MonsterAiPlanner.after_round_action(enemy_definition_for(actor_id), create_context(), actor_id, {"ability_id": ability_id, "target_id": str(outcome.get("target_id", target_id))}, outcome, round_number)
		if not bool(outcome.get("success", false)):
			events.append({"type": "failed", "actor_id": actor_id, "ability_id": ability_id,
				"slot_index": slot_index, "tick": tick,
				"reason": outcome.get("reason", "Недоступно")})
	if not skipped and not is_hero and not dynamic_enemy and actor.action_cursor == 0:
		events.append({"type": "cycle_completed", "actor_id": actor_id, "tick": tick})
	return _complete_round_turn(actor_id, tick, start_event)


func complete_round_item_turn(actor_id: String, item: ItemDefinition, message: String) -> Dictionary:
	if not round_combat_active or actor_id != combat_item_actor_id() or actor_id.is_empty() or item == null:
		return {"success": false, "events": []}
	var start_event: int = _prepared_turn_event_start
	var tick: int = round_turn_count + 1
	round_turn_count = tick
	round_cursor = round_order.find(actor_id) + 1
	events.append({"type": "turn", "round": round_number, "tick": tick, "actor_id": actor_id, "slot_index": -1})
	record_combat_item(actor_id, item, message, tick)
	return _complete_round_turn(actor_id, tick, start_event, item.consumable_effect)


func record_combat_item(actor_id: String, item: ItemDefinition, message: String, tick: int, prepared: bool = false) -> void:
	var actor := get_participant(actor_id)
	events.append({"type": "item_used", "actor_id": actor_id, "target_id": actor_id, "tick": tick,
		"item_id": item.item_id, "message": message, "hp_after": actor.health, "hp_max": actor.max_health,
		"energy_after": actor.current_energy(), "prepared": prepared})


func _complete_round_turn(actor_id: String, tick: int, start_event: int, applied_consumable: int = ItemDefinition.ConsumableEffect.NONE) -> Dictionary:
	_prepared_turn_actor = ""
	if not (is_victory or is_defeat):
		_advance_round_owner_clocks(actor_id, tick, applied_consumable)
	var round_finished: bool = round_cursor >= round_order.size() or is_victory or is_defeat
	if not round_finished:
		round_finished = next_round_actor_id().is_empty()
	if round_finished:
		events.append({"type": "round_finished", "round": round_number, "tick": tick})
	if is_victory or is_defeat:
		round_combat_active = false
	return {"success": true, "actor_id": actor_id, "round": round_number,
		"round_finished": round_finished, "finished": is_victory or is_defeat,
		"events": events.slice(start_event)}


func _advance_round_status_clocks(actor_id: String) -> void:
	var actor: BattleParticipant = get_participant(actor_id)
	if actor == null:
		return
	for status_id in actor.advance_status_clock(AbilityEffectDefinition.Clock.ROUND, round_number):
		events.append({"type": "status_removed", "actor_id": actor_id,
			"target_id": actor_id, "status_id": status_id, "removed": true})


func _advance_round_owner_clocks(actor_id: String, tick: int, applied_consumable: int = ItemDefinition.ConsumableEffect.NONE) -> void:
	var actor: BattleParticipant = get_participant(actor_id)
	if actor == null or not actor.is_alive():
		return
	if actor.is_alive():
		events.append_array(actor.owner_phase_status_damage_events(actor_id, AbilityEffectDefinition.Clock.OWNER_PHASE, rng))
	var before_health: int = actor.health
	var before_maximum: int = actor.max_health
	for status_id in actor.advance_status_clock(AbilityEffectDefinition.Clock.OWNER_PHASE, tick):
		events.append({"type": "status_removed", "actor_id": actor_id,
			"target_id": actor_id, "status_id": status_id, "removed": true})
	if before_maximum != actor.max_health:
		events.append({"type": "hp_limit_changed", "actor_id": actor_id,
			"target_id": actor_id, "hp_after": actor.health, "hp_max": actor.max_health,
			"hp_difference": actor.health - before_health})
	actor.advance_consumable_phase(applied_consumable)
	if actor.advance_block_duration():
		events.append({"type": "block_expired", "actor_id": actor_id, "target_id": actor_id, "tick": tick})
	events.append_array(EnergyAbilityResolver.at_turn_end(actor))
	update_outcome()


func _prepare_round_enemy(actor_id: String) -> void:
	var actor: BattleParticipant = get_participant(actor_id)
	var runtime: EnemyRuntime = _runtime_for(actor_id)
	var definition: MonsterDefinition = runtime.definition
	if actor == null or definition == null or not actor.is_alive() or definition.ai_profiles.is_empty():
		return
	var previous_id: String = runtime.profile_id
	var profile: MonsterTacticProfile = MonsterAiPlanner.choose_profile(definition, actor, previous_id, rng)
	var profile_id: String = profile.profile_id if profile != null else ""
	if profile_id == previous_id and (profile == null or not definition.reconsider_tactics_each_phase):
		return
	var base_chain: Array[String] = runtime.initial_chain
	var planned: Array[String] = base_chain.duplicate() if profile == null else MonsterAiPlanner.planned_chain(profile, actor, rng)
	if planned.is_empty():
		return
	runtime.profile_id = profile_id
	if planned == actor.action_chain:
		return
	actor.action_chain = planned
	events.append({"type": "enemy_chain_changed", "actor_id": actor_id,
		"profile_id": profile_id, "chain_size": planned.size()})


func get_participant(participant_id: String) -> BattleParticipant:
	return participants.get(participant_id) as BattleParticipant


func get_enemy() -> BattleParticipant:
	return get_participant(enemy_id)


func get_hero() -> BattleParticipant:
	return get_participant(hero_id)


func hero_ids() -> Array[String]:
	if party_hero_ids.is_empty() and get_hero() != null:
		return [hero_id]
	return party_hero_ids.duplicate()


func living_hero_ids() -> Array[String]:
	var result: Array[String] = []
	for participant_id in hero_ids():
		var member: BattleParticipant = get_participant(participant_id)
		if member != null and member.is_alive():
			result.append(participant_id)
	return result


func add_support_enemy(definition: MonsterDefinition) -> BattleParticipant:
	var existing: BattleParticipant = get_participant(support_enemy_id)
	if existing != null:
		return existing if enemy_definition_for(support_enemy_id) == definition else null
	if enemy_ids().size() != 1:
		return null
	return add_enemy(definition)


func configure_bond(bond: BattleBondDefinition, guardian_id: String = "enemy", commander_id: String = SUPPORT_ENEMY_ID) -> void:
	if bond == null or guardian_id == commander_id or enemy_ids().size() != 2:
		return
	var guardian: BattleParticipant = get_participant(guardian_id)
	var commander_definition: MonsterDefinition = enemy_definition_for(commander_id)
	if guardian == null or guardian.definition_id != bond.companion_monster_id or commander_definition == null or commander_definition.battle_bond != bond:
		return
	battle_bond = bond
	bond_guardian_id = guardian_id if bond != null else ""
	bond_commander_id = commander_id if bond != null else ""
	bond_mounted = bond != null
	var commander: BattleParticipant = get_participant(bond_commander_id)
	if commander != null and bond_mounted:
		commander.is_targetable = false


func _bond_swap_cards(actor: BattleParticipant, from_ids: Array, to_ids: Array) -> void:
	for index in range(mini(from_ids.size(), to_ids.size())):
		var old_id: String = str(from_ids[index])
		var new_id: String = str(to_ids[index])
		var slot_index: int = actor.action_chain.find(old_id)
		if slot_index >= 0:
			actor.action_chain[slot_index] = new_id
		var original_chain: Array[String] = _runtime_for(actor.participant_id).initial_chain
		var original_slot: int = original_chain.find(old_id)
		if original_slot >= 0:
			original_chain[original_slot] = new_id
		actor.personal_ability_ids.erase(old_id)
		if not actor.personal_ability_ids.has(new_id):
			actor.personal_ability_ids.append(new_id)
	events.append({"type": "enemy_chain_changed", "actor_id": actor.participant_id,
		"chain_size": actor.action_chain.size()})


func _bond_change_form(mounted: bool) -> void:
	if battle_bond == null or bond_mounted == mounted:
		return
	var commander: BattleParticipant = get_participant(bond_commander_id)
	if commander == null or not commander.is_alive():
		return
	var guardian: BattleParticipant = get_participant(bond_guardian_id)
	if mounted:
		_bond_swap_cards(commander,
			[battle_bond.ranged_ability_id, battle_bond.rejoin_ability_id],
			[battle_bond.heal_ability_id, battle_bond.split_ability_id])
		if guardian != null:
			_bond_swap_cards(guardian, [battle_bond.solo_attack_ability_id], [battle_bond.mounted_attack_ability_id])
	else:
		_bond_swap_cards(commander,
			[battle_bond.heal_ability_id, battle_bond.split_ability_id],
			[battle_bond.ranged_ability_id, battle_bond.rejoin_ability_id])
		if guardian != null:
			_bond_swap_cards(guardian, [battle_bond.mounted_attack_ability_id], [battle_bond.solo_attack_ability_id])
	bond_mounted = mounted
	commander.is_targetable = not mounted
	events.append({"type": "bond_form_changed", "actor_id": commander.participant_id,
		"mounted": mounted})


func _bond_clear_mark() -> void:
	if battle_bond == null or bond_marked_target_id.is_empty():
		return
	var marked: BattleParticipant = get_participant(bond_marked_target_id)
	if marked != null:
		marked.statuses.erase(battle_bond.marked_status_id)
		events.append({"type": "status_removed", "actor_id": bond_commander_id,
			"target_id": bond_marked_target_id, "status_id": battle_bond.marked_status_id,
			"removed": true})
	bond_marked_target_id = ""


func _bond_after_action(actor_id: String, target_id: String, ability_id: String) -> void:
	if battle_bond == null:
		return
	var guardian: BattleParticipant = get_participant(bond_guardian_id)
	var commander: BattleParticipant = get_participant(bond_commander_id)
	if guardian == null or commander == null:
		return
	if actor_id == bond_commander_id:
		if ability_id == battle_bond.command_ability_id:
			if bond_marked_target_id != target_id:
				_bond_clear_mark()
			bond_marked_target_id = target_id
			var marked: BattleParticipant = get_participant(target_id)
			if marked != null and not battle_bond.marked_status_id.is_empty():
				marked.statuses[battle_bond.marked_status_id] = {
					"stat": AbilityEffectDefinition.Stat.NONE, "modifier": 0, "stacks": 1,
					"clock": -1, "ticks": -1, "tick_damage": 0
				}
				events.append({"type": "status_applied", "actor_id": actor_id,
					"target_id": target_id, "ability_id": ability_id,
					"status_id": battle_bond.marked_status_id, "duration_ticks": -1,
					"accuracy_after": marked.accuracy_percent(), "dodge_after": marked.dodge_percent()})
			events.append({"type": "bond_marked", "actor_id": actor_id, "target_id": target_id})
		elif ability_id == battle_bond.split_ability_id:
			_bond_change_form(false)
		elif ability_id == battle_bond.rejoin_ability_id and guardian.is_alive():
			_bond_change_form(true)
	elif actor_id == bond_guardian_id and ability_id == battle_bond.protect_ability_id and commander.is_alive():
		intercept_targets[bond_commander_id] = bond_guardian_id
		events.append({"type": "bond_protected", "actor_id": actor_id, "target_id": bond_commander_id})


func _bond_sync_protect_status() -> void:
	if battle_bond == null or battle_bond.protect_ability_id.is_empty():
		return
	var guardian: BattleParticipant = get_participant(bond_guardian_id)
	var commander: BattleParticipant = get_participant(bond_commander_id)
	if guardian == null:
		return
	var protect_id: String = battle_bond.protect_ability_id
	var active: bool = commander != null and commander.is_alive() and str(intercept_targets.get(bond_commander_id, "")) == bond_guardian_id
	if active:
		if guardian.statuses.has(protect_id):
			return
		var ability: AbilityDefinition = AbilityCatalog.get_ability(protect_id)
		guardian.statuses[protect_id] = {
			"label": ability.display_name if ability != null else protect_id,
			"stat": AbilityEffectDefinition.Stat.NONE,
			"modifier": 0,
			"stacks": 1,
			"clock": -1,
			"ticks": -1,
			"tick_damage": 0,
			"ability_id": protect_id
		}
		events.append({"type": "status_applied", "actor_id": guardian.participant_id,
			"target_id": guardian.participant_id, "ability_id": protect_id,
			"status_id": protect_id, "duration_ticks": -1,
			"accuracy_after": guardian.accuracy_percent(), "dodge_after": guardian.dodge_percent()})
		return
	if not guardian.statuses.erase(protect_id):
		return
	events.append({"type": "status_removed", "actor_id": guardian.participant_id,
		"target_id": guardian.participant_id, "ability_id": protect_id,
		"status_id": protect_id, "removed": true})


func _bond_update_life() -> void:
	if battle_bond == null:
		return
	var guardian: BattleParticipant = get_participant(bond_guardian_id)
	var commander: BattleParticipant = get_participant(bond_commander_id)
	if commander == null or guardian == null:
		return
	if not commander.is_alive():
		if bond_mounted:
			_bond_swap_cards(guardian, [battle_bond.mounted_attack_ability_id], [battle_bond.solo_attack_ability_id])
		bond_mounted = false
		_bond_clear_mark()
		intercept_targets.clear()
	elif not guardian.is_alive():
		intercept_targets.clear()
		_bond_change_form(false)
	if not bond_marked_target_id.is_empty():
		var marked: BattleParticipant = get_participant(bond_marked_target_id)
		if marked == null or not marked.is_alive():
			_bond_clear_mark()


func enemy_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in participants:
		var actor: BattleParticipant = get_participant(str(id))
		if actor != null and actor.team_id == "enemies":
			ids.append(str(id))
	return ids


func _reconfigure_enemy_for_phase() -> void:
	for actor_id in enemy_ids():
		_reconfigure_enemy_for_actor(actor_id)


func _reconfigure_enemy_for_actor(actor_id: String) -> void:
	if flow.stage not in [BattleFlow.Stage.PREPARATION, BattleFlow.Stage.BETWEEN_PHASES]:
		return
	var actor: BattleParticipant = get_participant(actor_id)
	if actor == null or not actor.is_alive() or actor.action_cursor != 0:
		return
	var runtime: EnemyRuntime = _runtime_for(actor_id)
	var definition: MonsterDefinition = runtime.definition
	if definition == null:
		return
	var active_profile: String = runtime.profile_id
	var initial_chain: Array[String] = runtime.initial_chain
	var profile: MonsterTacticProfile = MonsterAiPlanner.choose_profile(definition, actor, active_profile, rng)
	var profile_id: String = profile.profile_id if profile != null else ""
	if profile_id == active_profile and (profile == null or not definition.reconsider_tactics_each_phase):
		return
	var planned: Array[String] = initial_chain.duplicate() if profile == null else MonsterAiPlanner.planned_chain(profile, actor, rng)
	if planned.is_empty():
		return
	runtime.profile_id = profile_id
	if planned == actor.action_chain:
		return
	actor.action_chain = planned
	actor.action_cursor = 0
	events.append({"type": "enemy_chain_changed", "actor_id": actor_id,
		"profile_id": profile_id, "chain_size": planned.size()})


func _run_enemy_intermission() -> void:
	for actor_id in enemy_ids():
		_run_enemy_intermission_for(actor_id)


func _run_enemy_intermission_for(actor_id: String) -> void:
	if flow.stage != BattleFlow.Stage.BETWEEN_PHASES:
		return
	var runtime: EnemyRuntime = _runtime_for(actor_id)
	var definition: MonsterDefinition = runtime.definition
	var actor: BattleParticipant = get_participant(actor_id)
	if definition == null or actor == null or not actor.is_alive():
		return
	var usage: Dictionary = runtime.intermission_usage
	for _action_index in range(definition.max_intermission_actions):
		var action: MonsterIntermissionAction = MonsterAiPlanner.choose_intermission(definition, actor, usage, rng)
		if action == null:
			break
		var ability: AbilityDefinition = AbilityCatalog.get_ability(action.ability_id)
		var target_id: String = create_context().choose_target_id(actor_id, ability)
		if target_id.is_empty():
			break
		var outcome: Dictionary = execute_ability(actor_id, target_id, action.ability_id)
		if not bool(outcome.get("success", false)):
			break
		usage[action.identity()] = int(usage.get(action.identity(), 0)) + 1
		var result_events: Array = outcome.get("events", [])
		events.insert(events.size() - result_events.size(), {
			"type": "enemy_intermission_action", "actor_id": actor_id,
			"ability_id": action.ability_id, "target_id": target_id})
		if is_victory or is_defeat:
			break


func create_context() -> BattleContext:
	var context := BattleContext.new(participants, rng, round_turn_count if round_combat_active else flow.completed_ticks + 1, positions,
		intercept_targets, battle_bond.counter_multiplier if battle_bond != null else 0.0,
		battle_bond.protect_ability_id if battle_bond != null else "",
		bond_guardian_id if battle_bond != null else "", bond_marked_target_id,
		battle_bond.marked_accuracy_bonus if battle_bond != null else 0)
	context.formation_slots = formation_slots
	context.round_number = round_number
	context.battle_bond = battle_bond
	context.bond_guardian_id = bond_guardian_id
	context.bond_commander_id = bond_commander_id
	context.bond_mounted = bond_mounted
	return context


func execute_ability(actor_id: String, target_id: String, ability_id: String) -> Dictionary:
	if battle_bond != null and bond_mounted and actor_id == bond_commander_id and ability_id == battle_bond.ranged_ability_id:
		return {"success": false, "reason": "Приём недоступен в объединённой форме", "events": []}
	if is_victory or is_defeat:
		return {"success": false, "reason": "Бой уже завершён", "events": []}
	if round_combat_active and actor_id in hero_ids():
		var problem: String = AbilityCatalog.round_hero_unavailable_reason(get_participant(actor_id), ability_id)
		if not problem.is_empty():
			return {"success": false, "reason": problem, "events": []}
	var event_start := events.size()
	var outcome: Dictionary = _commit_action(AbilityExecutor.execute(create_context(), actor_id, target_id, ability_id))
	if bool(outcome.get("success", false)):
		_bond_after_action(actor_id, str(outcome.get("target_id", target_id)), ability_id)
		_bond_sync_protect_status()
		outcome["events"] = events.slice(event_start)
	return outcome


func execute_definition(actor_id: String, target_id: String, ability: AbilityDefinition) -> Dictionary:
	if is_victory or is_defeat:
		return {"success": false, "reason": "Бой уже завершён", "events": []}
	if round_combat_active and actor_id in hero_ids():
		if ability == null or not AbilityCatalog.round_hero_ability_ids(get_participant(actor_id)).has(ability.ability_id):
			return {"success": false, "reason": "Приём не подготовлен к бою", "events": []}
	return _commit_action(AbilityExecutor.execute_definition(create_context(), actor_id, target_id, ability))


func _commit_action(outcome: Dictionary) -> Dictionary:
	if bool(outcome.get("success", false)):
		var start := events.size()
		events.append_array(outcome.get("events", []))
		update_outcome()
		outcome["events"] = events.slice(start)
	return outcome


static func same_arsenal(first: Array[String], second: Array[String]) -> bool:
	if first.size() != second.size():
		return false
	var left: Array[String] = first.duplicate()
	var right: Array[String] = second.duplicate()
	left.sort()
	right.sort()
	return left == right


func configure_hero_chain(actions: Array[String]) -> Dictionary:
	if round_combat_active:
		return {"success": false, "reason": "Арсенал зафиксирован на весь бой"}
	if not (flow.stage in [BattleFlow.Stage.PREPARATION, BattleFlow.Stage.BETWEEN_PHASES]):
		return {"success": false, "reason": "Сейчас нельзя изменить тактику"}
	if get_hero() != null and actions.size() > BattleChainPlanner.capacity(get_hero()):
		return {"success": false, "reason": "Превышено число боевых слотов"}
	if flow.phase_number > 0 and not same_arsenal(actions, locked_hero_arsenal):
		return {"success": false, "reason": "Арсенал зафиксирован на весь бой. Можно менять только порядок приёмов."}
	var hero: BattleParticipant = get_hero()
	# Сохраняем цепочку между фазами даже при временной недоступности приёма.
	if flow.stage == BattleFlow.Stage.BETWEEN_PHASES and hero.action_chain == actions:
		return {"success": true, "reason": ""}
	if flow.phase_number == 0:
		var reason: String = BattleChainPlanner.validate(actions, hero, false)
		if not reason.is_empty():
			return {"success": false, "reason": reason}
	if flow.stage == BattleFlow.Stage.BETWEEN_PHASES and hero.action_chain != actions:
		hero.action_cursor = 0
	hero.action_chain = actions.duplicate()
	return {"success": true, "reason": ""}


func prepare_manual_combat(actions: Array[String]) -> Dictionary:
	if manual_combat_active or round_combat_active or flow.stage != BattleFlow.Stage.PREPARATION or flow.phase_number != 0:
		return {"success": false, "reason": "Подготовка уже завершена"}
	for actor_id in enemy_ids():
		var actor: BattleParticipant = get_participant(actor_id)
		if actor == null or not actor.is_alive():
			continue
		if actor.action_chain.is_empty() or actor.action_chain.size() > BattleChainPlanner.capacity(actor):
			return {"success": false, "reason": "Некорректная цепочка противника"}
	var configured: Dictionary = configure_hero_chain(actions)
	if not bool(configured.get("success", false)):
		return configured
	manual_combat_active = true
	manual_used_slots.clear()
	return {"success": true}


func manual_available_slots() -> Array[int]:
	var available: Array[int] = []
	if not manual_combat_active or flow.stage == BattleFlow.Stage.FINISHED or is_victory or is_defeat:
		return available
	var hero: BattleParticipant = get_hero()
	if hero == null:
		return available
	for slot in range(mini(hero.action_chain.size(), BattleChainPlanner.capacity(hero))):
		if not manual_used_slots.has(slot):
			available.append(slot)
	return available



func manual_next_enemy_step() -> Dictionary:
	if not manual_combat_active or is_victory or is_defeat or flow.stage == BattleFlow.Stage.FINISHED:
		return {}
	var clash: Dictionary = BattleClashPlanner.next_opponent(participants, enemy_ids(), next_enemy_clash_cursor)
	var actor_id: String = str(clash.get("actor_id", ""))
	if actor_id.is_empty():
		return {}
	var opponent: BattleParticipant = get_participant(actor_id)
	var step: Dictionary = BattleChainPlanner.next_step(opponent.action_chain, opponent.action_cursor)
	return {"actor_id": actor_id, "action_id": step["action_id"],
		"slot_index": step["slot_index"]}


func _begin_manual_phase() -> void:
	_manual_phase_start = get_hero().completed_phases
	flow.start_phase()
	if flow.phase_number == 1:
		locked_hero_arsenal = get_hero().action_chain.duplicate()


func run_manual_tick(slot_index: int, target_id: String = "") -> Dictionary:
	if round_combat_active or not manual_combat_active or flow.stage == BattleFlow.Stage.FINISHED:
		return {"success": false, "reason": "Ручной бой не подготовлен", "events": []}
	if flow.stage not in [BattleFlow.Stage.PREPARATION, BattleFlow.Stage.BETWEEN_PHASES, BattleFlow.Stage.EXECUTING]:
		return {"success": false, "reason": "Сейчас нельзя выполнить такт", "events": []}
	var hero: BattleParticipant = get_hero()
	var enemy: BattleParticipant = get_enemy()
	if hero == null or enemy == null or not hero.is_alive() or is_defeat:
		return {"success": false, "reason": "Герой недоступен", "events": []}
	if is_victory or not manual_available_slots().has(slot_index):
		return {"success": false, "reason": "Карта уже использована или отсутствует", "events": []}
	var ability: AbilityDefinition = AbilityCatalog.get_ability(hero.action_chain[slot_index])
	var invalid_target: String = create_context().target_error(hero_id, target_id, ability)
	if not invalid_target.is_empty():
		return {"success": false, "reason": invalid_target, "events": []}
	var start_event: int = events.size()
	if flow.stage != BattleFlow.Stage.EXECUTING:
		_begin_manual_phase()
	var opponent_id: String = ""
	if not is_victory:
		var clash: Dictionary = BattleClashPlanner.next_opponent(participants, enemy_ids(), next_enemy_clash_cursor)
		opponent_id = str(clash.get("actor_id", ""))
		if opponent_id.is_empty():
			update_outcome()
			if not is_victory:
				return {"success": false, "reason": "Нет действующего противника", "events": []}
		else:
			next_enemy_clash_cursor = int(clash.get("next_cursor", next_enemy_clash_cursor))
	var steps: Dictionary = {}
	steps[hero_id] = {"action_id": hero.action_chain[slot_index], "slot_index": slot_index}
	if not opponent_id.is_empty():
		var opponent: BattleParticipant = get_participant(opponent_id)
		var enemy_step: Dictionary = BattleChainPlanner.next_step(opponent.action_chain, opponent.action_cursor)
		steps[opponent_id] = enemy_step
		opponent.action_cursor = int(enemy_step["next_cursor"])
	manual_used_slots.append(slot_index)
	hero.action_cursor = slot_index + 1
	var tick: int = flow.completed_ticks + 1
	_resolve_tick(steps, opponent_id, tick, target_id)
	flow.mark_tick()
	if not is_victory and not is_defeat and manual_available_slots().is_empty():
		hero.action_cursor = 0
		_complete_cycle(hero_id, tick)
	if hero.completed_phases > _manual_phase_start:
		end_phase()
		manual_used_slots.clear()
		if not is_victory and not is_defeat:
			flow.complete_phase()
	if is_defeat or is_victory:
		flow.finish_battle()
	last_phase_events = events.slice(start_event)
	return {"success": true, "events": last_phase_events,
		"finished": flow.stage == BattleFlow.Stage.FINISHED,
		"phase_number": flow.phase_number, "hero_hp": hero.health,
		"ticks": flow.completed_ticks, "available_slots": manual_available_slots(),
		"tick_performed": true}


func _resolve_tick(steps: Dictionary, opponent_id: String, tick: int, selected_target_id: String = "") -> void:
	var hero_step: Dictionary = steps.get(hero_id, {})
	var enemy_step: Dictionary = steps.get(enemy_id, {})
	var support_step: Dictionary = steps.get(support_enemy_id, {})
	events.append({"type": "tick", "tick": tick, "opponent_id": opponent_id,
		"hero_slot": int(hero_step.get("slot_index", -1)),
		"enemy_slot": int(enemy_step.get("slot_index", -1)),
		"support_slot": int(support_step.get("slot_index", -1))})
	var order: Array[String] = [hero_id]
	if not opponent_id.is_empty():
		order.append(opponent_id)
	for actor_id in order:
		if is_defeat or is_victory:
			break
		if not steps.has(actor_id) or not get_participant(actor_id).is_alive():
			continue
		if create_context().action_blocked(actor_id):
			events.append({"type": "turn_skipped", "actor_id": actor_id, "tick": tick})
			_consume_grip_turn(actor_id)
			continue
		var step: Dictionary = steps[actor_id]
		var action_id: String = str(step["action_id"])
		events.append({"type": "action_start", "actor_id": actor_id,
			"ability_id": action_id, "slot_index": int(step["slot_index"]), "tick": tick})
		var ability: AbilityDefinition = AbilityCatalog.get_ability(action_id)
		var context: BattleContext = create_context()
		var target_id: String = ""
		if actor_id == hero_id and not selected_target_id.is_empty():
			target_id = selected_target_id
		elif actor_id == hero_id and context.target_ids(actor_id, ability).has(opponent_id):
			target_id = opponent_id
		else:
			target_id = context.choose_target_id(actor_id, ability)
		var outcome: Dictionary = execute_ability(actor_id, target_id, action_id)
		if not bool(outcome.get("success", false)):
			events.append({"type": "failed", "actor_id": actor_id, "ability_id": action_id,
				"slot_index": int(step["slot_index"]), "tick": tick,
				"reason": outcome.get("reason", "Недоступно")})
		if actor_id != hero_id and get_participant(actor_id).action_cursor == 0 and not is_victory and not is_defeat:
			_complete_cycle(actor_id, tick)


func _complete_cycle(actor_id: String, tick: int) -> void:
	var actor: BattleParticipant = get_participant(actor_id)
	actor.completed_phases += 1
	events.append({"type": "cycle_completed", "actor_id": actor_id, "tick": tick})
	_advance_round_owner_clocks(actor_id, tick)


func default_chain(participant_id: String) -> Array[String]:
	var participant: BattleParticipant = get_participant(participant_id)
	if participant == null:
		return []
	if participant_id in hero_ids():
		return AbilityCatalog.round_hero_ability_ids(participant)
	if participant_id in enemy_ids() and not participant.action_chain.is_empty():
		return participant.action_chain.duplicate()
	var defense_id: String = ""
	var attack_id: String = ""
	for action_id in AbilityCatalog.known_ability_ids(participant):
		if not AbilityCatalog.can_prepare(participant, action_id):
			continue
		var definition: AbilityDefinition = AbilityCatalog.get_ability(action_id)
		if definition.category == AbilityDefinition.Category.DEFENSE and defense_id.is_empty():
			defense_id = action_id
		if definition.category == AbilityDefinition.Category.ATTACK:
			attack_id = action_id
	if attack_id.is_empty():
		attack_id = "basic_strike" if AbilityCatalog.can_prepare(participant, "basic_strike") else ""
	if defense_id.is_empty():
		defense_id = attack_id
	if attack_id.is_empty():
		attack_id = defense_id
	if attack_id.is_empty():
		return []
	return [defense_id, attack_id]


func _consume_grip_turn(actor_id: String) -> void:
	var grip := create_context().active_grip(actor_id)
	if grip.is_empty() or grip.target_id != actor_id:
		return
	var actor := get_participant(actor_id)
	for status_id in actor.advance_status_clock(AbilityEffectDefinition.Clock.SKIPPED_TURN):
		events.append({"type": "status_removed", "actor_id": grip.source_id,
			"target_id": actor_id, "status_id": status_id, "removed": true,
			"immobilizes": true, "ability_id": grip.ability_id})


func _release_invalid_grips() -> void:
	for target in participants.values():
		for status_id in target.statuses.keys():
			var status: Dictionary = target.statuses[status_id]
			if not bool(status.get("immobilizes", false)):
				continue
			var source_id: String = str(status.get("source_id", ""))
			var source := get_participant(source_id)
			if not target.is_alive() or source == null or not source.is_alive() or is_victory or is_defeat:
				target.remove_status(str(status_id))
				events.append({"type": "status_removed", "actor_id": source_id,
					"target_id": target.participant_id, "status_id": str(status_id), "removed": true,
					"immobilizes": true, "ability_id": str(status.get("ability_id", status_id))})


func update_outcome() -> void:
	_bond_update_life()
	_bond_sync_protect_status()
	var ids: Array[String] = enemy_ids()
	var any_living_enemy: bool = false
	for actor_id in ids:
		if get_participant(actor_id).is_alive():
			any_living_enemy = true
			break
	is_defeat = not hero_ids().is_empty() and living_hero_ids().is_empty()
	is_victory = not ids.is_empty() and not any_living_enemy and not is_defeat
	_release_invalid_grips()


## Завершение фазы обрабатывает временные эффекты, но не сбрасывает бонус блока.
func end_phase() -> void:
	for participant in participants.values():
		(participant as BattleParticipant).end_phase()


## Совместимость прямых вызовов из старых тестов и режима карты.
## Оба урона рассчитываются тем же обработчиком, что и способности из .tres.
func perform_basic_attack(_legacy_attack_damage: int = 0) -> int:
	if is_victory or is_defeat or get_hero() == null:
		return 0
	last_counter_damage = 0
	last_blocked_damage = 0
	var attack_id: String = ""
	for id in AbilityCatalog.round_hero_ability_ids(get_hero()):
		var definition: AbilityDefinition = AbilityCatalog.get_ability(id)
		if definition != null and definition.category == AbilityDefinition.Category.ATTACK and AbilityCatalog.round_hero_unavailable_reason(get_hero(), id).is_empty():
			attack_id = id
			break
	if attack_id.is_empty():
		return 0
	var target_id: String = create_context().default_target_id(hero_id, AbilityCatalog.get_ability(attack_id))
	var result: Dictionary = execute_ability(hero_id, target_id, attack_id)
	if not bool(result.get("success", false)):
		return 0
	var damage: int = 0
	for event in result["events"]:
		if event["type"] == "attack":
			damage = int(event["damage"])
	turn_index += 1
	if not is_victory:
		_counterattack()
	return damage


## Временный совместимый ручной вызов блока.
func perform_guard() -> Dictionary:
	if is_victory or is_defeat:
		return {"success": false, "reason": "Бой завершён", "events": []}
	if not AbilityCatalog.round_hero_ability_ids(get_hero()).has("guard"):
		return {"success": false, "reason": "Блок не подготовлен", "events": []}
	var result: Dictionary = execute_ability(hero_id, hero_id, "guard")
	if not bool(result.get("success", false)):
		return result
	last_counter_damage = 0
	last_blocked_damage = 0
	turn_index += 1
	if not is_victory:
		_counterattack()
	return result


func _counterattack() -> void:
	var hero: BattleParticipant = get_hero()
	var enemy: BattleParticipant = create_context().opponent_for(hero_id)
	if hero == null or enemy == null or not hero.is_alive():
		return
	var definition := enemy_definition_for(enemy.participant_id)
	var candidates: Array[String] = []
	if definition != null:
		candidates = definition.base_ability_ids()
	candidates.append_array(AbilityCatalog.known_ability_ids(enemy))
	var ability: AbilityDefinition
	var damage_effect: AbilityEffectDefinition
	for id in candidates:
		if not AbilityCatalog.can_prepare(enemy, id):
			continue
		var candidate := AbilityCatalog.get_ability(id)
		for effect in candidate.effects:
			if effect.kind == AbilityEffectDefinition.Kind.DAMAGE and effect.recipient == AbilityEffectDefinition.Recipient.TARGET and not effect.equipment_damage_only:
				ability = candidate
				damage_effect = effect
				break
		if ability != null:
			break
	if ability == null:
		return
	var amount: int = AbilityExecutor.preview_damage_range(enemy, ability, damage_effect).roll(rng)
	enemy.block_attack_bonus_percent = 0
	var hit: Dictionary = AbilityExecutor.apply_damage(enemy, hero, amount, ability.ability_id, rng, 0.0, 0, ability.damage_delivery, false)
	hit["type"] = "counter"
	hit["turn"] = turn_index
	last_counter_damage = int(hit["damage"])
	last_blocked_damage = int(hit["blocked"])
	events.append(hit)
	update_outcome()
