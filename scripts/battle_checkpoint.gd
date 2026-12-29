class_name BattleCheckpoint
extends RefCounted

const STATE_FIELDS := ["positions", "locked_hero_arsenal", "manual_combat_active", "manual_used_slots", "_manual_phase_start", "bond_guardian_id", "bond_commander_id", "bond_mounted", "bond_marked_target_id", "intercept_targets", "is_victory", "is_defeat", "last_counter_damage", "last_blocked_damage", "turn_index", "events", "next_enemy_clash_cursor", "round_number", "round_order", "round_cursor", "round_tie_order", "round_turn_count", "round_combat_active", "_prepared_turn_actor", "_prepared_turn_event_start", "last_phase_events"]
const ACTOR_FIELDS := ["is_targetable", "is_passive", "max_health", "_base_max_health", "health", "strength", "agility", "defense", "base_dodge_percent", "accuracy_bonus", "effects", "personal_ability_ids", "learned_ability_ids", "action_chain", "action_cursor", "action_slot_capacity", "tactic_changes_remaining", "block_armor", "block_attack_bonus_percent", "block_duration_turns", "last_physical_contact", "last_armor_contact", "last_armor_absorbed", "last_block_absorbed", "statuses", "completed_phases", "fury_gained_this_round", "fury_guard_armed", "resource_amounts", "max_energy", "energy_enabled", "energy_barrier_hp", "energy_meditation_pending", "energy_delayed_attacks", "energy_resonance_charges", "energy_resonance_turns", "energy_resonance_restore", "energy_cooldowns"]
const RUNTIME_FIELDS := ["initial_chain", "profile_id", "intermission_usage"]
const MEMORY_FIELDS := ["data", "action_count", "last_decision", "last_result"]
const FLOW_FIELDS := ["stage", "phase_number", "completed_ticks"]


static func _capture(object: Object, fields: Array) -> Dictionary:
	var result := {}
	for field in fields:
		result[field] = object.get(field)
	return result.duplicate(true)


static func _apply(object: Object, fields: Array, data: Variant) -> bool:
	if not data is Dictionary or data.size() != fields.size():
		return false
	for field in fields:
		if not data.has(field) or typeof(data[field]) != typeof(object.get(field)):
			return false
		if data[field] is Array and not (data[field] as Array).is_same_typed(object.get(field)):
			return false
	for field in fields:
		object.set(field, data[field])
	return true


static func _items(instances: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for instance: ItemInstance in instances.values():
		result.append(instance.to_dict())
	return result


static func _restore_items(raw: Variant) -> Dictionary:
	if not raw is Array:
		return {}
	var result := {}
	for record in raw:
		if not record is Dictionary:
			return {}
		var instance := ItemInstance.from_dict(record)
		if instance == null or result.has(instance.instance_id):
			return {}
		result[instance.instance_id] = instance
	return result


static func encode(combat: CombatSession) -> Dictionary:
	var state := combat.battle_state
	var actors := {}
	for id in state.participants:
		var actor: BattleParticipant = state.participants[id]
		var entry := {"definition_id": actor.definition_id, "fields": _capture(actor, ACTOR_FIELDS),
			"wear": actor._equipment._pending_durability_wear.duplicate(true)}
		if actor._hero_snapshot != null:
			entry["hero"] = actor._hero_snapshot.to_snapshot()
			entry["hero_items"] = _items(actor._hero_snapshot.item_instances)
		elif actor.ai_memory != null:
			entry["memory"] = _capture(actor.ai_memory, MEMORY_FIELDS)
			entry["runtime"] = _capture(state._runtime_for(id), RUNTIME_FIELDS)
		actors[id] = entry
	return JSON.from_native({"state": _capture(state, STATE_FIELDS), "actors": actors,
		"flow": _capture(state.flow, FLOW_FIELDS), "rng_seed": state.rng.seed, "rng_state": state.rng.state,
		"raid_event_cursor": combat.raid_event_cursor, "monster_loadout_version": 3})


static func restore(raw: Variant, session: GameSession) -> CombatSession:
	if not raw is Dictionary:
		return null
	var data: Variant = ProgressSnapshotCodec.migrate_character_ids(JSON.to_native(raw, false))
	if not data is Dictionary or not data.get("actors") is Dictionary or not data.get("rng_seed") is int or not data.get("rng_state") is int:
		return null
	var monsters := MonsterCatalog.normalize_legacy_encounter(session.pending_monster_definitions())
	var combat := CombatSession.for_encounter(monsters, session.hero, 0, session.party)
	if combat == null:
		return null
	var entity: Dictionary = session._monster_entity(session.encounter_monster_id)
	if not entity.is_empty():
		combat.set_enemy_formation_slots(DungeonMap.monster_party_slots(entity))
	var state := combat.battle_state
	if data.actors.size() != state.participants.size() or not _apply(state, STATE_FIELDS, data.get("state")) or not _apply(state.flow, FLOW_FIELDS, data.get("flow")):
		return null
	if state.is_victory or state.is_defeat or state.round_cursor < 0 or state.round_cursor > state.round_order.size() or state.round_number < 0 or state.round_turn_count < 0 or state._prepared_turn_event_start < 0 or state._prepared_turn_event_start > state.events.size() or state.flow.stage < 0 or state.flow.stage > BattleFlow.Stage.FINISHED:
		return null
	_migrate_retired_armament_events(state.events)
	_migrate_retired_armament_events(state.last_phase_events)
	for id in state.round_order:
		if not state.participants.has(id):
			return null
	if not state._prepared_turn_actor.is_empty() and not state.participants.has(state._prepared_turn_actor):
		return null
	for id in state.participants:
		var actor: BattleParticipant = state.participants[id]
		var entry: Variant = data.actors.get(id)
		if not entry is Dictionary or entry.get("definition_id") != actor.definition_id:
			return null
		var fields: Variant = entry.get("fields", {})
		if fields is Dictionary:
			fields = fields.duplicate()
			for retired_field in ["equipped_weapon_id", "equipped_shield_id", "last_shield_blocked", "last_shield_broken"]:
				fields.erase(retired_field)
			if not fields.has("block_duration_turns"):
				fields["block_duration_turns"] = 0
		if not _apply(actor, ACTOR_FIELDS, fields):
			return null
		if actor.team_id == "enemies":
			actor.energy_enabled = false
			actor.max_energy = 0
			actor.resource_amounts.erase("energy")
			actor.energy_meditation_pending = 0
		if actor.health < 0 or actor.health > actor.max_health or actor.max_health < 1 or actor.action_cursor < 0 or actor.action_cursor > actor.action_chain.size():
			return null
		if not entry.get("wear") is Dictionary or (entry.has("monster_items") and not entry.monster_items is Array):
			return null
		actor._equipment._pending_durability_wear = entry.wear.duplicate(true) if actor._hero_snapshot != null else {}
		if actor._hero_snapshot != null:
			if not entry.get("hero") is Dictionary or not entry.get("hero_items") is Array:
				return null
			var member: HeroState = combat.hero_sources[id]
			var copy := HeroState.from_snapshot(entry.hero)
			if copy == null or copy.instance_id != member.instance_id or copy.definition != member.definition or copy.prepared_potions != member.prepared_potions or mini(actor.health, member.effective_max_health()) != member.health:
				return null
			var retained_items: Array = []
			var retired_instances := {}
			for record in entry.hero_items:
				if record is Dictionary and ItemCatalog.RETIRED_ITEM_IDS.has(record.get("item_id")):
					if not record.get("instance_id") is String or record.instance_id.is_empty() or retired_instances.has(record.instance_id):
						return null
					retired_instances[record.instance_id] = true
				else:
					retained_items.append(record)
			copy.item_instances = _restore_items(retained_items)
			if copy.item_instances.size() != retained_items.size():
				return null
			for instance_id in retired_instances:
				if copy.item_instances.has(instance_id):
					return null
				actor._equipment._pending_durability_wear.erase(instance_id)
			for slot in copy.equipped_instance_ids:
				var instance := copy.item_instances.get(copy.equipped_instance_ids[slot]) as ItemInstance
				if instance == null or instance.item_id != copy.equipped_accessories.get(slot, ""):
					return null
			copy._recalculate_equipment_stats()
			actor._hero_snapshot = copy
			actor._equipment.set_snapshot(copy)
			actor.action_slot_capacity = copy.action_slot_capacity()
			actor.max_energy = copy.effective_max_energy()
			actor.resource_amounts["energy"] = actor.current_energy()
			copy.energy = actor.current_energy()
			actor.action_chain = actor.action_chain.slice(0, BattleChainPlanner.MAX_HERO_ACTIONS)
			actor.action_cursor = mini(actor.action_cursor, actor.action_chain.size())
			if copy.has_migrated_equipment_affix():
				copy.health = actor.health
				actor.refresh_from_hero()
			elif not str(entry.hero.equipped_accessories.get("head", "")).is_empty():
				var stats := CharacterStats.hero_values(copy, false)
				actor._base_max_health = int(stats.max_health)
				actor.max_health = BattleStatusRules.health_limit(actor._base_max_health, actor.statuses)
				actor.health = mini(actor.health, actor.max_health)
				copy.health = actor.health
				actor.defense = int(stats.defense)
		elif not _apply(actor.ai_memory, MEMORY_FIELDS, entry.get("memory")) or not _apply(state._runtime_for(id), RUNTIME_FIELDS, entry.get("runtime")):
			return null
		var definition := state.enemy_definition_for(id) if actor.monster_loadout_selected else null
		var retired_weapon_cards: bool = false
		if definition != null:
			var runtime = state._runtime_for(id)
			var basic := MonsterAiPlanner._basic_ability_id(definition)
			for card in actor.personal_ability_ids + actor.action_chain + runtime.initial_chain:
				if card.begins_with("monster_weapon_"):
					retired_weapon_cards = true
					break
			actor.personal_ability_ids = _retire_weapon_cards(actor.personal_ability_ids, basic)
			actor.learned_ability_ids = _retire_weapon_cards(actor.learned_ability_ids, basic)
			actor.action_chain = _retire_weapon_cards(actor.action_chain, basic)
			runtime.initial_chain = _retire_weapon_cards(runtime.initial_chain, basic)
			actor.action_cursor = mini(actor.action_cursor, actor.action_chain.size())
		var loadout_version := int(data.get("monster_loadout_version", 0))
		if definition != null and definition.uses_tiered_loadout() and (loadout_version < 3 or retired_weapon_cards or not actor.personal_ability_ids.has(definition.basic_ability_id)):
			var runtime = state._runtime_for(id)
			var cards: Array[String] = runtime.initial_chain if loadout_version == 0 else actor.personal_ability_ids
			var migration_rng := RandomNumberGenerator.new()
			migration_rng.seed = hash([data.rng_seed, id, "tiered_loadout"])
			actor.personal_ability_ids = MonsterCardDraw.migrate_tiered(definition, cards, migration_rng)
			actor.learned_ability_ids.clear()
			actor.action_slot_capacity = definition.action_slot_capacity()
			actor.action_chain = actor.personal_ability_ids.duplicate()
			runtime.initial_chain = actor.action_chain.duplicate()
			actor.action_cursor = mini(actor.action_cursor, actor.action_chain.size())
		elif actor.monster_loadout_selected and loadout_version < 2:
			if definition != null:
				var runtime = state._runtime_for(id)
				var basic := MonsterAiPlanner._basic_ability_id(definition)
				if definition.random_card_count == 0 and not definition.guaranteed_card_ids.is_empty() and not actor.variant_loadout and definition.rank == MonsterDefinition.Rank.COMMON:
					actor.personal_ability_ids = definition.guaranteed_card_ids.duplicate()
					actor.action_chain = actor.personal_ability_ids.duplicate()
					runtime.initial_chain = actor.action_chain.duplicate()
				else:
					var cards: Array[String] = actor.personal_ability_ids
					if int(data.get("monster_loadout_version", 0)) == 0:
						cards = runtime.initial_chain
						if state.battle_bond != null and id == state.bond_commander_id and not state.bond_mounted:
							cards = actor.action_chain
					actor.personal_ability_ids = _current_monster_cards(cards, basic, actor)
					actor.action_chain = _current_monster_cards(actor.action_chain, basic, actor)
					runtime.initial_chain = _current_monster_cards(runtime.initial_chain, basic, actor)
				actor.learned_ability_ids = _current_monster_cards(actor.learned_ability_ids, "", actor)
				actor.action_cursor = mini(actor.action_cursor, actor.action_chain.size())
		while actor.personal_ability_ids.has(AbilityCatalog.UNARMED_ABILITY_ID):
			actor.personal_ability_ids.erase(AbilityCatalog.UNARMED_ABILITY_ID)
		while actor.learned_ability_ids.has(AbilityCatalog.UNARMED_ABILITY_ID):
			actor.learned_ability_ids.erase(AbilityCatalog.UNARMED_ABILITY_ID)
		var retained_cursor := actor.action_cursor
		for index in range(actor.action_chain.size() - 1, -1, -1):
			if actor.action_chain[index] == AbilityCatalog.UNARMED_ABILITY_ID:
				if index < actor.action_cursor:
					retained_cursor -= 1
				actor.action_chain.remove_at(index)
		actor.action_cursor = mini(retained_cursor, actor.action_chain.size())
		if definition != null:
			var runtime = state._runtime_for(id)
			while runtime.initial_chain.has(AbilityCatalog.UNARMED_ABILITY_ID):
				runtime.initial_chain.erase(AbilityCatalog.UNARMED_ABILITY_ID)
	state.locked_hero_arsenal = state.locked_hero_arsenal.slice(0, BattleChainPlanner.MAX_HERO_ACTIONS)
	var cursor: Variant = data.get("raid_event_cursor", 0)
	if not cursor is int or cursor < 0 or cursor > state.events.size():
		return null
	combat.raid_event_cursor = cursor
	state.rng.seed = data.rng_seed
	state.rng.state = data.rng_state
	return combat


static func _migrate_retired_armament_events(events: Array[Dictionary]) -> void:
	for event in events:
		if event.has("shield_blocked") and not event.has("block_absorbed"):
			event["block_absorbed"] = event.shield_blocked
		for key in ["shield_blocked", "shield_wear", "shield_durability_after", "shield_durability_max", "shield_broken"]:
			event.erase(key)


static func _current_monster_cards(cards: Array[String], basic: String, actor: BattleParticipant) -> Array[String]:
	var result: Array[String] = []
	for card in cards:
		var id := basic if card.begins_with("monster_weapon_") else card
		var ability := AbilityCatalog.get_ability(id)
		if ability == null:
			continue
		if ability.damage_source == AbilityDefinition.DamageSource.WEAPON and not ability.is_personal_armament_action(actor):
			id = basic
		if not id.is_empty() and not result.has(id):
			result.append(id)
	return result


static func _retire_weapon_cards(cards: Array[String], basic: String) -> Array[String]:
	var result: Array[String] = []
	for card in cards:
		if not card.begins_with("monster_weapon_"):
			result.append(card)
		elif not basic.is_empty() and not cards.has(basic) and not result.has(basic):
			result.append(basic)
	return result
