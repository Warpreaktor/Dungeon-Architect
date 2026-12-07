extends SceneTree

const POLICIES := ["reckless", "normal", "expert", "survivor"]
const HEAL_TARGETS := [0.0, 0.65, 0.85, 0.9]
const MAX_BATTLE_TURNS := 500
var _policy: int
var _rng := RandomNumberGenerator.new()
var _expenses: Dictionary
var _error := ""
var _mode := "expedition"
var _start_raid := 1
var _shop_metrics := {}
var _defeat_cause := ""
var _fights := 0


func _initialize() -> void:
	call_deferred("_run")


func _emit(data: Dictionary) -> void:
	data["mode"] = _mode
	data["start_raid"] = _start_raid
	print("BALANCE " + JSON.stringify(data, "", true, true))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [5, 6] or not args[0].is_valid_int() or not args[4].is_valid_int():
		printerr("Expected seed difficulty hero policy raids [probe_raid]")
		quit(2)
		return
	var seed_value := int(args[0])
	var difficulty := args[1]
	var hero_id := args[2]
	_policy = POLICIES.find(args[3])
	var raids := int(args[4])
	if args.size() == 6:
		if not args[5].is_valid_int() or int(args[5]) < 1 or raids != 1:
			quit(2)
			return
		_start_raid = int(args[5])
		_mode = "probe"
	var profile := AdventureProfile.default_profile()
	if profile == null or _policy < 0 or raids < 1 or not profile.is_hero_available(hero_id):
		quit(2)
		return
	var session := GameSession.create_adventure(profile, seed_value, difficulty, "Balance")
	if session == null or session.expedition.needs_difficulty():
		quit(2)
		return
	# The simulated expedition has a stable identity because map IDs contribute to generation seeds.
	session.expedition.expedition_id = "expedition_" + ("balance:%d" % seed_value).sha256_text().left(32)
	_rng.seed = seed_value
	var outcome := "limit"
	if _mode == "probe" and not _setup_probe(session, hero_id):
		quit(2)
		return
	for raid in range(_start_raid, _start_raid + raids):
		print("Preparing raid ", raid, " / ", difficulty, " / ", POLICIES[_policy])
		_defeat_cause = ""
		_fights = 0
		_expenses = {"hire": 0, "rest": 0, "repair": 0, "potions": 0, "equipment": 0, "sales": 0}
		var wallet_start := session.gold
		var before := session.adventure_statistics()
		if (_mode == "expedition" and not _hire(session, hero_id)) or not _prepare(session):
			outcome = "generation_error" if _error == "generation" else "model_error"
			break
		var map_ref := session.map_data
		var sources := session.generated_reward_instances(map_ref.map_id)
		var encounters := session.monster_entities()
		var groups := {}
		var species := {}
		var ranks := {}
		var battle_members := 0
		var enemy_count := 0
		for encounter in encounters:
			var ids := DungeonMap.monster_party_ids(encounter)
			groups[str(ids.size())] = int(groups.get(str(ids.size()), 0)) + 1
			enemy_count += ids.size()
			for id in ids:
				species[id] = int(species.get(id, 0)) + 1
				var definition := MonsterCatalog.definition(id)
				var rank := str(definition.rank)
				ranks[rank] = int(ranks.get(rank, 0)) + 1
				var definitions: Array[MonsterDefinition] = [definition]
				battle_members += BattleState.encounter_members(definitions).size()
		var loot_value := 0.0
		var placed_gold := 0
		for source in sources.values():
			var payload := DungeonRewardPayload.from_entity(source)
			var rewards := payload.fixed_rewards if payload != null else []
			var evaluation := DungeonRewardValue.evaluate_rewards(rewards)
			if evaluation.valid:
				loot_value += float(evaluation.value)
			for reward in rewards:
				if reward.item_id == "gold":
					placed_gold += int(reward.quantity)
		var exit_cell := map_ref.find_entity_position("stairs_down")
		var direct_count := _route_encounters(session, _route(session, exit_cell, 0.0))
		var low_risk_count := _route_encounters(session, _route(session, exit_cell, 100000.0))
		var traps := session.generated_trap_layout(map_ref.map_id)
		var initial_party := session.party.size()
		outcome = _explore(session)
		var snapshot := DungeonHeroForecast.snapshot(session)
		var after := session.adventure_statistics()
		var row := {"type": "raid", "seed": str(seed_value), "difficulty": difficulty, "hero": hero_id, "policy": POLICIES[_policy],
			"raid": raid, "tier": profile.progression_profile.tier_for_raid(raid).tier_id, "width": map_ref.width, "height": map_ref.height,
			"outcome": outcome, "wallet_start": wallet_start, "wallet_end": session.gold, "expenses": _expenses,
			"encounters": encounters.size(), "enemies": enemy_count, "group_sizes": groups, "species": species, "reward_sources": sources.size(),
			"placed_reward_value": loot_value, "placed_gold": placed_gold, "shortest_route_encounters": direct_count, "low_risk_route_encounters": low_risk_count,
			"ranks": ranks, "battle_members": battle_members, "trap_count": traps.get("floor_traps", []).size() + traps.get("door_traps", []).size(),
			"shop": _shop_metrics, "fights": _fights, "initial_party": initial_party, "defeat_cause": _defeat_cause, "health": snapshot.health,
			"max_health": snapshot.max_health, "energy": snapshot.energy, "max_energy": snapshot.max_energy,
			"healing_reserve": snapshot.healing_reserve, "durability": snapshot.durability, "max_durability": snapshot.max_durability,
			"equipment_utility": snapshot.equipment_utility, "party": session.party.size()}
		for key in ["gold_found", "monsters_defeated", "heroes_lost", "damage_taken", "potions_used", "traps_triggered", "bosses_defeated"]:
			row[key] = int(after.get(key, 0)) - int(before.get(key, 0))
		_emit(row)
		if outcome != "completed":
			break
		if not session.adventure_credit_exit(session.expedition.revision) or not session.adventure_next_raid(session.expedition.revision):
			_error = "credit"
			outcome = "model_error"
			break
		outcome = "limit"
	_emit({"type": "summary", "seed": str(seed_value), "difficulty": difficulty, "hero": hero_id, "policy": POLICIES[_policy],
		"completed": session.expedition.completed_count - (_start_raid - 1), "outcome": outcome, "error": _error, "gold": session.gold})
	quit(0 if outcome in ["limit", "defeat", "stalled", "battle_timeout"] else 1)


func _setup_probe(session: GameSession, first: String) -> bool:
	# A probe starts with the tier's benchmark gear and budget, not fabricated victories.
	var tier := session.adventure_profile.progression_profile.tier_for_raid(_start_raid)
	var ids: Array[String] = [first]
	for id in tier.forecast.hero_ids + session.adventure_profile.available_hero_ids():
		if ids.size() >= tier.forecast.hero_ids.size():
			break
		if id not in ids:
			ids.append(id)
	for id in ids:
		session.gold += session.adventure_profile.hire_price(id)
		if not session.adventure_hire(session.expedition.revision, id):
			return false
	DungeonHeroForecast._receive_rewards(session, tier.forecast.starting_rewards, {})
	DungeonHeroForecast._equip_upgrades(session)
	for index in range(1, _start_raid):
		session.expedition._history.append({"raid_number": index, "map_id": "probe_%d" % index, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	return true


func _route_encounters(session: GameSession, route: Array[Vector2i]) -> int:
	var count := 0
	for cell in route:
		for entity in session.entities_at(cell.x, cell.y):
			if entity.type == "monster" and not session.is_entity_removed(entity):
				count += 1
	return count if not route.is_empty() else -1


func _hire(session: GameSession, first: String) -> bool:
	if session.party.is_empty():
		var price := session.adventure_profile.hire_price(first)
		if not session.adventure_hire(session.expedition.revision, first):
			_error = "first_hire"
			return false
		_expenses.hire += price
	if _policy == 0:
		return true
	for id in session.adventure_profile.available_hero_ids():
		var price := session.adventure_profile.hire_price(id)
		var reserve := session.adventure_profile.shop_profile.rest_price * (session.party.size() + 1)
		if session.gold < price + reserve:
			continue
		if session.adventure_hire(session.expedition.revision, id):
			_expenses.hire += price
	return true


func _prepare(session: GameSession) -> bool:
	if not session.adventure_finish_hiring(session.expedition.revision):
		_error = "finish_hiring"
		return false
	var geometry := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	if not geometry.get("ok", false) or not session.adventure_publish_offer_geometry(geometry):
		_error = "generation"
		return false
	var maps: Array[DungeonMap] = geometry.maps
	var chosen := maps[0]
	for map_ref in maps:
		var area := map_ref.width * map_ref.height
		var best_area := chosen.width * chosen.height
		if (_policy == 0 and area > best_area) or (_policy == 3 and area < best_area):
			chosen = map_ref
	if not session.adventure_confirm_selection(session.expedition.revision, chosen.map_id):
		_error = "confirm_selection"
		return false
	_shop_metrics = _stock_metrics(session)
	_shop(session)
	var generated := ExpeditionPreparation.compute(session.expedition.generation_request())
	if generated.is_empty() or not session.adventure_publish_generation(session.expedition.revision, generated):
		_error = "generation"
		return false
	if not session.adventure_begin_exploration(session.expedition.revision):
		_error = "begin_exploration"
		return false
	session.defer_cell_arrival = false
	return true


func _stock_metrics(session: GameSession) -> Dictionary:
	var result := {"slots": 0, "health_potions": 0, "energy_potions": 0, "min_health_price": -1, "min_energy_price": -1, "min_equipment_price": -1, "qualities": {}, "rarities": {}}
	for offer in session.expedition.shop_snapshot().stock:
		result.slots += 1
		var item := ItemCatalog.get_item(offer.item_id)
		var price_key := ""
		if item.consumable_effect == ItemDefinition.ConsumableEffect.HEAL:
			result.health_potions += int(offer.remaining)
			price_key = "min_health_price"
		elif item.consumable_effect == ItemDefinition.ConsumableEffect.ENERGY:
			result.energy_potions += int(offer.remaining)
			price_key = "min_energy_price"
		elif item.category == ItemDefinition.Category.EQUIPMENT:
			price_key = "min_equipment_price"
			for instance in offer.instances:
				var quality := str(instance.get("quality_id", ""))
				var rarity := str(instance.get("rarity", ""))
				result.qualities[quality] = int(result.qualities.get(quality, 0)) + 1
				result.rarities[rarity] = int(result.rarities.get(rarity, 0)) + 1
		if not price_key.is_empty() and (int(result[price_key]) < 0 or int(offer.price) < int(result[price_key])):
			result[price_key] = int(offer.price)
	return result


func _shop(session: GameSession) -> void:
	if _policy == 0:
		return
	DungeonHeroForecast._equip_upgrades(session)
	# Sell surplus gear through normal quotes, never starter equipment or consumables.
	for index in range(GameSession.INVENTORY_SLOT_COUNT):
		var item := ItemCatalog.get_item(session.inventory_slot_ids()[index])
		if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
			continue
		var quote := ShopTradeService.sell_quote(session, "bag", index)
		if quote.get("available", false) and ShopTradeService.sell(session, quote):
			_expenses.sales += int(quote.price)
	for member in session.party:
		var rest := ShopTradeService.rest_quote(session, member.instance_id)
		if rest.get("available", false) and (member.health < member.effective_max_health() * HEAL_TARGETS[_policy] or member.energy < member.definition.max_energy * 0.5):
			if ShopTradeService.rest(session, rest):
				_expenses.rest += int(rest.price)
		var repair := ShopTradeService.repair_all_quote(session, member.instance_id)
		if repair.get("available", false) and ShopTradeService.repair(session, repair):
			_expenses.repair += int(repair.price)
	for effect in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.ENERGY]:
		var reserve := session.party.size() * (2 if _policy == 1 else 4)
		var existing := 0
		for id in session.carried_items:
			var item := ItemCatalog.get_item(id)
			if item != null and item.consumable_effect == effect:
				existing += int(session.carried_items[id])
		while existing < reserve:
			var best := {}
			var best_score := -1.0
			for entry in session.expedition.shop_snapshot().stock:
				var item := ItemCatalog.get_item(entry.item_id)
				if item == null or item.consumable_effect != effect:
					continue
				var quote := ShopTradeService.buy_quote(session, "stock", entry.id)
				if not quote.get("available", false):
					continue
				var amount := item.healing_amount if effect == ItemDefinition.ConsumableEffect.HEAL else item.effective_consumable_value()
				var score := float(amount) / float(quote.price)
				if score > best_score:
					best_score = score
					best = quote
			if best.is_empty() or not ShopTradeService.buy(session, best):
				break
			_expenses.potions += int(best.price)
			existing += 1
	# Buy the most useful affordable upgrade, preserving a reserve for future services.
	var best := {}
	var best_score := 0.0
	for entry in session.expedition.shop_snapshot().stock:
		var item := ItemCatalog.get_item(entry.item_id)
		if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
			continue
		var quote := ShopTradeService.buy_quote(session, "stock", entry.id)
		if not quote.get("available", false) or session.gold - int(quote.price) < session.adventure_profile.shop_profile.rest_price:
			continue
		var instance := ItemInstance.from_dict(quote.instance) if not quote.instance.is_empty() else null
		var utility := DungeonHeroForecast._equipment_utility(item, instance)
		for member in session.party:
			for slot in EquipmentSlotRules.matching_slots(item):
				var gain := utility - DungeonHeroForecast._slot_utility(member, slot)
				if slot == "main_hand" and item.two_handed:
					gain -= DungeonHeroForecast._slot_utility(member, "off_hand")
				var score := gain / float(quote.price)
				if score > best_score:
					best_score = score
					best = quote
	if not best.is_empty() and ShopTradeService.buy(session, best):
		_expenses.equipment += int(best.price)
		DungeonHeroForecast._equip_upgrades(session)


func _heal(session: GameSession) -> void:
	if _policy == 0:
		return
	for member in session.party:
		var target := ceili(member.effective_max_health() * HEAL_TARGETS[_policy])
		while member.health < target:
			var id := DungeonHeroForecast._healing_potion(session, target - member.health)
			if id.is_empty() or not session.execute(GameAction.use_item(id, member, -1)).accepted:
				break
		while member.energy < member.definition.max_energy * HEAL_TARGETS[_policy]:
			var id := DungeonHeroForecast._buff_potion(session, ItemDefinition.ConsumableEffect.ENERGY)
			if id.is_empty() or not session.execute(GameAction.use_item(id, member, -1)).accepted:
				break


func _choice(state: BattleState, actor_id: String) -> Dictionary:
	if _policy == 1:
		return DungeonCombatLoad._choose_action(state, actor_id)
	var actor := state.get_participant(actor_id)
	var context := state.create_context()
	var choices: Array[Dictionary] = []
	var best := {}
	var best_score := -1.0
	for id in AbilityCatalog.round_hero_ability_ids(actor):
		if not AbilityCatalog.round_hero_unavailable_reason(actor, id).is_empty():
			continue
		var ability := AbilityCatalog.get_ability(id)
		for target_id in context.target_ids(actor_id, ability):
			var target := state.get_participant(target_id)
			var score := 0.0
			if target.team_id != actor.team_id:
				for effect in ability.effects:
					if effect.kind == AbilityEffectDefinition.Kind.DAMAGE and not effect.equipment_damage_only:
						score += AbilityExecutor.preview_damage(actor, ability, effect, target) * effect.hit_count
				if ability.category == AbilityDefinition.Category.ATTACK:
					score = maxf(score, 0.5)
				if score > 0.0:
					choices.append({"target": target_id, "ability": id})
					# Finishing a wounded enemy removes its future turns.
					score = minf(score, target.health) + (target.health * 0.5 if score >= target.health else 0.0)
					if _policy == 3:
						score /= 1.0 + ability.resource_cost("energy", actor) * 0.15
			if score > best_score:
				best_score = score
				best = {"target": target_id, "ability": id}
	if _policy == 0 and not choices.is_empty():
		return choices[_rng.randi_range(0, choices.size() - 1)]
	return best


func _battle(session: GameSession) -> String:
	_fights += 1
	var result := session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE))
	if not result.accepted:
		_error = "battle_prepare"
		return "model_error"
	for turn in range(MAX_BATTLE_TURNS):
		if not session.has_pending_encounter():
			return "defeat" if session.is_party_defeated() else "continue"
		var next := session.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT))
		if next.battle_finished:
			return "defeat" if session.is_party_defeated() else "continue"
		if not next.accepted:
			_error = "battle_next"
			return "model_error"
		var state := session.active_combat.battle_state
		var actor := next.battle_next_actor
		if actor.is_empty():
			continue
		var choice := _choice(state, actor) if actor in state.hero_ids() else {}
		var played := session.execute(GameAction.battle_turn(str(choice.get("target", "")), str(choice.get("ability", ""))))
		if played.battle_finished:
			return "defeat" if session.is_party_defeated() else "continue"
		if not played.accepted:
			_error = "battle_turn"
			return "model_error"
	return "battle_timeout"


func _route(session: GameSession, target: Vector2i, danger_weight: float) -> Array[Vector2i]:
	var map_ref := session.map_data
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, map_ref.width, map_ref.height)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.update()
	var exit_cell := map_ref.find_entity_position("stairs_down")
	for y in range(map_ref.height):
		for x in range(map_ref.width):
			var cell := Vector2i(x, y)
			if cell == session.player_pos:
				continue
			if not session.can_enter(cell) or (cell == exit_cell and cell != target):
				grid.set_point_solid(cell)
				continue
			var weight := 1.0
			for entity in session.entities_at(x, y):
				if session.is_entity_removed(entity):
					continue
				if entity.type == "door" and not LockCatalog.can_open(entity, session.carried_items):
					grid.set_point_solid(cell)
				elif entity.type == "monster":
					weight += danger_weight * DungeonMap.monster_party_ids(entity).size()
				elif entity.type == "trap" and not session.is_trap_disarmed(entity):
					weight += danger_weight
			grid.set_point_weight_scale(cell, weight)
	if not grid.region.has_point(target) or grid.is_point_solid(target):
		return []
	return grid.get_id_path(session.player_pos, target)


func _take_loot(session: GameSession) -> void:
	for container in session.ground_containers_at(session.player_pos):
		for index in range(container.loot.size() - 1, -1, -1):
			session.execute(GameAction.take_loot(container.id, index))
	if _policy > 0:
		DungeonHeroForecast._equip_upgrades(session)


func _explore(session: GameSession) -> String:
	var map_ref := session.map_data
	var exit_cell := map_ref.find_entity_position("stairs_down")
	var visited_targets := {}
	var target := Vector2i(-1, -1)
	var path: Array[Vector2i] = []
	var stalled := 0
	var danger: float = [0.0, 2.0, 6.0, 15.0][_policy]
	for step in range(map_ref.width * map_ref.height * 12):
		if session.is_party_defeated():
			_defeat_cause = "exploration"
			return "defeat"
		if session.has_pending_encounter():
			var outcome := _battle(session)
			if outcome != "continue":
				if outcome == "defeat":
					_defeat_cause = "combat"
				return outcome
			path.clear()
			stalled = 0
			continue
		if session.pending_interaction != null:
			var pending := session.pending_interaction
			var choices := ["avoid", "forward", "back", "continue"] if _policy == 0 else ["disarm", "avoid", "forward", "back", "continue"]
			for option in choices:
				if pending.allows(option, -1):
					session.execute(GameAction.choose(pending.id, option))
					break
			path.clear()
			stalled += 1
			if stalled > 12:
				return "stalled"
			continue
		if session.can_confirm_adventure_exit():
			return "completed"
		_take_loot(session)
		_heal(session)
		if session.player_pos == target or target.x < 0:
			if target.x >= 0:
				visited_targets[target] = true
			target = exit_cell
			path.clear()
			# Omniscient route planning is intentional; the simulation compares policies, not fog-of-war navigation.
			var candidates: Array[Vector2i] = []
			for source in session.generated_reward_instances(map_ref.map_id).values():
				var cell := Vector2i(source.x, source.y)
				if cell != exit_cell and not visited_targets.has(cell) and not session.is_entity_removed(source) and not session.is_chest_open(source):
					candidates.append(cell)
			if _policy == 0:
				for entity in session.monster_entities():
					var cell := Vector2i(entity.x, entity.y)
					if cell != exit_cell and not visited_targets.has(cell):
						candidates.append(cell)
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return session.player_pos.distance_squared_to(a) < session.player_pos.distance_squared_to(b))
			for candidate in candidates:
				var candidate_path := _route(session, candidate, danger)
				if candidate_path.is_empty():
					visited_targets[candidate] = true
					continue
				if _policy >= 2:
					var danger_count := 0
					for cell in candidate_path:
						for entity in session.entities_at(cell.x, cell.y):
							if entity.type == "monster" and not session.is_entity_removed(entity):
								danger_count += DungeonMap.monster_party_ids(entity).size()
					if danger_count > (0 if _policy == 3 else session.party.size()):
						visited_targets[candidate] = true
						continue
				target = candidate
				path = candidate_path
				break
		if path.is_empty() or path[0] != session.player_pos:
			path = _route(session, target, danger)
		if path.size() < 2:
			if target == exit_cell:
				return "stalled"
			visited_targets[target] = true
			target = Vector2i(-1, -1)
			continue
		var previous := session.player_pos
		if _policy >= 2 and not session._find_active_entity(path[1], "monster").is_empty():
			for member in session.party:
				for effect in [ItemDefinition.ConsumableEffect.ATTACK, ItemDefinition.ConsumableEffect.RESIST]:
					if (effect == ItemDefinition.ConsumableEffect.ATTACK and member.strength_phases > 0) or (effect == ItemDefinition.ConsumableEffect.RESIST and member.vitality_phases > 0):
						continue
					var potion := DungeonHeroForecast._buff_potion(session, effect)
					if not potion.is_empty():
						session.execute(GameAction.use_item(potion, member, -1))
		session.execute(GameAction.move(path[1] - previous))
		if session.player_pos == path[1]:
			path.pop_front()
			stalled = 0
		elif session.player_pos != previous:
			path.clear()
			stalled = 0
		else:
			stalled += 1
			if stalled > 12:
				return "stalled"
	return "stalled"
