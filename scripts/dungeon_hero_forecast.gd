class_name DungeonHeroForecast
extends RefCounted

const DUNGEON_REWARD_VALUE := preload("res://scripts/dungeon_reward_value.gd")

static var PROFILE: DungeonHeroForecastProfile:
	get:
		return DungeonHeroForecastProfile.default_profile()


static func stages_for_route(map_data: DungeonMap, route: Array[Vector2i], rewards_by_cell: Dictionary = {}, initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> Array[DungeonHeroForecastStage]:
	var stages: Array[DungeonHeroForecastStage] = []
	if map_data == null or route.is_empty() or GenerationCancellation.requested(cancellation):
		return stages
	var entries: Array[Vector2i] = [route[0]]
	var progression := DungeonProgression.analyze(map_data, entries, initial_keys, cancellation)
	if not progression.is_complete():
		return []
	var seen := {}
	var steps := 0
	for index in range(route.size()):
		if GenerationCancellation.requested(cancellation) or not progression.is_reachable(route[index]):
			return []
		var cell := route[index]
		if index > 0 and route[index - 1] != cell:
			var previous := route[index - 1]
			if cell not in DungeonReachability.route_neighbors(map_data, previous, route[0], {previous: map_data.entities_at(previous.x, previous.y)}):
				return []
			steps += 1
		var stage := DungeonHeroForecastStage.new("stage_%d" % index, cell, progression.depth_at(cell))
		if not seen.has(cell):
			for entity in map_data.entities_at(cell.x, cell.y):
				if entity.get("type") == "monster":
					stage.encounter_ids.append(str(entity.id))
			if rewards_by_cell.has(cell):
				var rewards: Variant = rewards_by_cell[cell]
				if not rewards is Array or not DUNGEON_REWARD_VALUE.evaluate_rewards(rewards).valid:
					return []
				stage.rewards_after.assign(rewards.duplicate(true))
			seen[cell] = true
		if index == 0 or index == route.size() - 1 or not stage.encounter_ids.is_empty() or not stage.rewards_after.is_empty():
			stage.travel_steps = steps
			steps = 0
			stages.append(stage)
	return stages


static func prepare_baseline(source: GameSession, profile: DungeonHeroForecastProfile) -> GameSession:
	if profile == null or not profile.is_valid():
		return null
	var baseline := source.copy_for_forecast() if source != null else GameSession.create_forecast_party(profile.hero_ids)
	if baseline != null and source == null:
		baseline.trap_random.seed = 0
		_receive_rewards(baseline, profile.starting_rewards, {}, profile.auto_equip)
		if profile.auto_equip:
			_prepare_loadout(baseline)
		for member in baseline.party:
			member.health = member.effective_max_health()
			member.energy = member.effective_max_energy()
	return baseline


static func forecast(map_data: DungeonMap, stages: Array[DungeonHeroForecastStage], source: GameSession = null, profile: DungeonHeroForecastProfile = PROFILE, seed: int = 0, rules: DungeonCombatLoadRules = DungeonCombatLoad.RULES, cancellation: GenerationCancellation = null) -> Dictionary:
	if map_data == null or stages.is_empty() or profile == null or not profile.is_valid() or rules == null or not rules.is_valid() or GenerationCancellation.requested(cancellation):
		return {}
	var baseline := prepare_baseline(source, profile)
	if baseline == null:
		return {}
	var encounters := {}
	for entity in map_data.entities:
		if GenerationCancellation.requested(cancellation):
			return {}
		if entity.get("type") == "monster":
			var monsters: Array[MonsterDefinition] = []
			for id in DungeonMap.monster_party_ids(entity):
				monsters.append(MonsterCatalog.definition(id))
			if not MonsterCatalog.valid_encounter(monsters):
				return {}
			encounters[str(entity.id)] = monsters
	var results: Array[Dictionary] = []
	var seen_stages := {}
	var seen_encounters := {}
	for stage in stages:
		if GenerationCancellation.requested(cancellation) or stage == null or stage.stage_id.is_empty() or seen_stages.has(stage.stage_id) or not map_data.contains(stage.cell.x, stage.cell.y) or not is_finite(stage.depth) or stage.depth < 0.0 or stage.depth > 1.0 or stage.travel_steps < 0:
			return {}
		seen_stages[stage.stage_id] = true
		var offered: Array[Dictionary] = stage.rewards_before.duplicate(true)
		offered.append_array(stage.rewards_after)
		var value := DUNGEON_REWARD_VALUE.evaluate_rewards(offered)
		if not value.valid:
			return {}
		var minimum_damage := 0
		for id in stage.encounter_ids:
			if not encounters.has(id) or seen_encounters.has(id):
				return {}
			seen_encounters[id] = true
			for monster in BattleState.encounter_members(encounters[id]):
				minimum_damage += int(MonsterVariantFactory.bounds(monster).min_health)
		results.append({"stage_id": stage.stage_id, "cell": stage.cell, "depth": stage.depth, "minimum_damage": minimum_damage,
			"offered_reward_value": value.value, "rewards_resolved": value.resolved, "started": 0, "reached": 0, "completed": 0,
			"defeats": 0, "timeouts": 0, "before": {}, "prepared": {}, "after": {}, "expected_load": DungeonCombatLoad._zero_metrics(),
			"received": {}, "consumed": {}})
	var initial := snapshot(baseline)
	for sample in range(rules.samples):
		if GenerationCancellation.requested(cancellation):
			return {}
		var session := baseline.copy_for_forecast()
		if session == null:
			return {}
		for index in range(stages.size()):
			if GenerationCancellation.requested(cancellation):
				return {}
			var stage := stages[index]
			var result := results[index]
			result.started += 1
			for step in range(stage.travel_steps):
				if GenerationCancellation.requested(cancellation):
					return {}
				session._advance_movement_effects()
				session.record_casualties()
				if session.party.is_empty():
					break
			if session.party.is_empty():
				result.defeats += 1
				break
			result.reached += 1
			_accumulate(result.before, snapshot(session))
			_receive_rewards(session, stage.rewards_before, result.received, profile.auto_equip)
			if profile.auto_equip:
				_equip_upgrades(session)
			if not stage.encounter_ids.is_empty():
				_prepare_party(session, profile, result.consumed)
			_accumulate(result.prepared, snapshot(session))
			var outcome := "victories"
			for encounter_index in range(stage.encounter_ids.size()):
				if GenerationCancellation.requested(cancellation):
					return {}
				if encounter_index > 0:
					if profile.auto_equip:
						_equip_upgrades(session)
					_prepare_party(session, profile, result.consumed)
				var encounter_id := stage.encounter_ids[encounter_index]
				var prepared_before := _prepared_counts(session)
				var trial := DungeonCombatLoad.simulate_on_snapshot(encounters[encounter_id], session.party, hash([seed, sample, encounter_id]), rules.maximum_rounds, cancellation)
				if trial.is_empty():
					return {}
				var prepared_after := _prepared_counts(session)
				for id in prepared_before:
					var used: int = prepared_before[id] - int(prepared_after.get(id, 0))
					if used > 0:
						result.consumed[id] = int(result.consumed.get(id, 0)) + used
				for metric in DungeonCombatLoad.METRICS:
					result.expected_load[metric] += trial[metric]
				outcome = trial.outcome
				session.record_casualties()
				if outcome != "victories":
					break
				session.loot_victories += 1
			if outcome != "victories":
				result[outcome] += 1
				break
			_receive_rewards(session, stage.rewards_after, result.received, profile.auto_equip)
			if profile.auto_equip:
				_equip_upgrades(session)
			result.completed += 1
			_accumulate(result.after, snapshot(session))
	for result in results:
		result["reach_probability"] = float(result.reached) / rules.samples
		result["completion_probability"] = float(result.completed) / rules.samples
		result["conditional_completion_probability"] = float(result.completed) / result.started if result.started > 0 else 0.0
		_average(result.before, result.reached)
		_average(result.prepared, result.reached)
		_average(result.after, result.completed)
		_average(result.expected_load, result.reached)
		_average(result.received, result.reached)
		_average(result.consumed, result.reached)
	return {"samples": rules.samples, "initial": initial, "initial_rewards_resolved": source != null or DUNGEON_REWARD_VALUE.evaluate_rewards(profile.starting_rewards).resolved,
		"map_id": map_data.map_id, "map_size": Vector2i(map_data.width, map_data.height), "stages": results,
		"completion_probability": results.back().completion_probability}


static func _receive_rewards(session: GameSession, rewards: Array[Dictionary], received: Dictionary, auto_equip: bool = false) -> void:
	for reward in rewards:
		var item := ItemCatalog.get_item(reward.item_id)
		var entry := reward.duplicate(true)
		if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
			entry.quantity = mini(int(entry.quantity), GameSession.INVENTORY_SLOT_COUNT + EquipmentSlotRules.SLOT_IDS.size())
			if entry.has("instances"):
				var records: Array = []
				for index in range(entry.quantity):
					var record: Dictionary = entry.instances[index].duplicate(true)
					record.instance_id = session._allocate_item_instance(item).instance_id
					records.append(record)
				entry.instances = records
			else:
				entry = session._materialize_reward(entry, session.trap_random)
		var amount := session._receive_reward(entry, session.player_pos)
		if amount > 0:
			received[item.item_id] = int(received.get(item.item_id, 0)) + amount
			if auto_equip:
				_equip_upgrades(session)
		session._ground_loot_containers.clear()
		session._ground_by_cell.clear()
		session._ground_by_id.clear()


static func _equipment_utility(item: ItemDefinition, instance: ItemInstance) -> float:
	if item == null or ItemDurabilityService.is_broken(instance, item):
		return 0.0
	return float(DUNGEON_REWARD_VALUE.evaluate_item(item, instance).utility)


static func _slot_utility(member: HeroState, slot: String) -> float:
	if not CharacterStats.is_slot_serviceable(member, slot):
		return 0.0
	var item_id := CharacterStats._slot_item_id(member, slot)
	return _equipment_utility(ItemCatalog.get_item(item_id), CharacterStats._slot_instance(member, slot, item_id))


static func _equip_upgrades(session: GameSession) -> void:
	for index in range(session.inventory_slot_ids().size()):
		var item := ItemCatalog.get_item(session.inventory_slot_ids()[index])
		if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
			continue
		var utility := _equipment_utility(item, session.item_instance(session.inventory_instance_id(index)))
		var best_gain := 0.0
		var best_member: HeroState = null
		var best_slot := ""
		for member in session.party:
			session.inventory_member = member
			for slot in EquipmentSlotRules.matching_slots(item):
				var gain := utility - _slot_utility(member, slot)
				if gain > best_gain and session.can_transfer_inventory_item("bag", index, "equipment", slot):
					best_gain = gain
					best_member = member
					best_slot = slot
		if best_member != null:
			session.inventory_member = best_member
			session.transfer_inventory_item("bag", index, "equipment", best_slot)
	session.inventory_member = null


static func _prepare_loadout(session: GameSession) -> void:
	_equip_upgrades(session)
	var maximum_capacity := 0
	for member in session.party:
		var slots := member.get_saved_action_slots()
		for ability_id in member.definition.personal_ability_ids + member.learned_ability_ids:
			var free := slots.find("")
			if free < 0:
				break
			if member.can_select_action(ability_id) and not slots.has(ability_id):
				slots[free] = ability_id
		member.save_action_slots(slots)
		maximum_capacity = maxi(maximum_capacity, member.potion_slot_capacity())
	for index in range(maximum_capacity):
		for member in session.party:
			if index >= member.potion_slot_capacity() or not member.prepared_potion_id(index).is_empty():
				continue
			session.inventory_member = member
			var item_id := _healing_potion(session, member.effective_max_health())
			if item_id.is_empty():
				item_id = _buff_potion(session, ItemDefinition.ConsumableEffect.ENERGY)
			if not item_id.is_empty():
				session.transfer_inventory_item("bag", session.inventory_slot_ids().find(item_id), "prepared_potion", index)
	session.inventory_member = null


static func _prepare_party(session: GameSession, profile: DungeonHeroForecastProfile, consumed: Dictionary) -> void:
	for member in session.party:
		var target := ceili(member.effective_max_health() * profile.heal_target_fraction)
		while member.health < target:
			var best := _healing_potion(session, target - member.health)
			if best.is_empty() or not _use_potion(session, member, best, consumed):
				break
		if profile.use_combat_buffs:
			if member.strength_phases <= 0:
				_use_potion(session, member, _buff_potion(session, ItemDefinition.ConsumableEffect.ATTACK), consumed)
			if member.vitality_phases <= 0:
				_use_potion(session, member, _buff_potion(session, ItemDefinition.ConsumableEffect.RESIST), consumed)
	if profile.auto_equip:
		_prepare_loadout(session)


static func _healing_potion(session: GameSession, deficit: int) -> String:
	var best := ""
	var best_amount := 0
	for id in session.carried_items:
		var item := ItemCatalog.get_item(id)
		if item == null or item.category != ItemDefinition.Category.CONSUMABLE or item.consumable_effect not in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.NONE] or item.healing_amount <= 0 or session.carried_items[id] <= 0:
			continue
		if best.is_empty() or (best_amount < deficit and item.healing_amount > best_amount) or (item.healing_amount >= deficit and item.healing_amount < best_amount):
			best = id
			best_amount = item.healing_amount
	return best


static func _buff_potion(session: GameSession, effect: int) -> String:
	var best := ""
	var best_value := 0.0
	for id in session.carried_items:
		var item := ItemCatalog.get_item(id)
		if item == null or item.category != ItemDefinition.Category.CONSUMABLE or item.consumable_effect != effect or session.carried_items[id] <= 0:
			continue
		var utility := float(DUNGEON_REWARD_VALUE.evaluate_item(item).utility)
		if utility > best_value:
			best = id
			best_value = utility
	return best


static func _use_potion(session: GameSession, member: HeroState, id: String, consumed: Dictionary) -> bool:
	if id.is_empty() or not session.use_item(id, member).used:
		return false
	consumed[id] = int(consumed.get(id, 0)) + 1
	return true


static func _prepared_counts(session: GameSession) -> Dictionary:
	var counts := {}
	for member in session.party:
		for id in member.prepared_potions:
			if not id.is_empty():
				counts[id] = int(counts.get(id, 0)) + 1
	return counts


static func snapshot(session: GameSession) -> Dictionary:
	var result := {"living_heroes": session.party.size(), "health": 0, "max_health": 0, "energy": 0, "max_energy": 0,
		"durability": 0, "max_durability": 0, "healing_reserve": 0, "gold": 0, "equipment_utility": 0.0, "consumables": {}, "prepared_potions": {}, "quick_healing_reserve": 0, "spare_equipment": {}, "heroes": {}}
	for index in range(session.inventory_slot_ids().size()):
		var instance := session.item_instance(session.inventory_instance_id(index))
		if instance != null:
			result.spare_equipment[instance.item_id] = int(result.spare_equipment.get(instance.item_id, 0)) + 1
	for id in session.carried_items:
		var item := ItemCatalog.get_item(id)
		var count: int = session.carried_items[id]
		if item == null or item.category != ItemDefinition.Category.CONSUMABLE or count <= 0:
			continue
		result.consumables[id] = count
		if item.consumable_effect in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.NONE]:
			result.healing_reserve += item.healing_amount * count
	for member in session.party:
		for index in range(member.potion_slot_capacity()):
			var id := member.active_prepared_potion_id(index)
			var item := ItemCatalog.get_item(id)
			if item == null:
				continue
			result.prepared_potions[id] = int(result.prepared_potions.get(id, 0)) + 1
			if item.consumable_effect in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.NONE]:
				result.quick_healing_reserve += item.healing_amount
				result.healing_reserve += item.healing_amount
		var stats := CharacterStats.hero_values(member)
		for field in CharacterStats.DAMAGE_FIELDS:
			var damage := CharacterStats.attack_range(stats, field)
			stats[field] = damage.average()
			stats[field + "_range"] = {"minimum": damage.minimum, "maximum": damage.maximum}
		var fighter := BattleParticipant.from_hero(member)
		fighter.action_chain = member.get_saved_action_slots()
		var record := {"present": 1, "health": member.health, "energy": member.energy, "stats": stats, "equipment": {}, "abilities": {}, "durability": DungeonCombatLoad._durability(member), "max_durability": 0}
		for slot in EquipmentSlotRules.SLOT_IDS:
			var id := CharacterStats._slot_item_id(member, slot)
			if not id.is_empty():
				record.equipment[slot] = {id: 1}
				var instance := CharacterStats._slot_instance(member, slot, id)
				record.max_durability += ItemDurabilityService.maximum(ItemCatalog.get_item(id), instance)
				result.equipment_utility += _slot_utility(member, slot)
		for id in AbilityCatalog.round_hero_ability_ids(fighter):
			if AbilityCatalog.round_hero_unavailable_reason(fighter, id).is_empty():
				record.abilities[id] = 1
		result.heroes[member.definition.hero_id] = record
		result.health += member.health
		result.max_health += member.effective_max_health()
		result.energy += member.energy
		result.max_energy += member.effective_max_energy()
		result.durability += record.durability
		result.max_durability += record.max_durability
	result.gold = session.gold
	return result


static func _accumulate(target: Dictionary, snapshot: Dictionary) -> void:
	for key in snapshot:
		if snapshot[key] is Dictionary:
			if not target.has(key):
				target[key] = {}
			_accumulate(target[key], snapshot[key])
		elif typeof(snapshot[key]) in [TYPE_INT, TYPE_FLOAT]:
			target[key] = float(target.get(key, 0.0)) + float(snapshot[key])


static func _average(values: Dictionary, count: int) -> void:
	if count == 0:
		values.clear()
		return
	for key in values:
		if values[key] is Dictionary:
			_average(values[key], count)
		else:
			values[key] = float(values[key]) / count
