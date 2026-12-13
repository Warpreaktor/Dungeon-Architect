class_name GameSession
extends RefCounted

signal item_durability_changed(instance_id: String)
signal autosave_failed(message: String)
signal monster_map_presentation_changed

var _autosave: ProgressAutosave
var _checkpoint_after_arrival := false

## Состояние конкретного прохождения карты. Не изменяет саму карту.

const VISION_RADIUS := 1
const PLAYER_STEP_SECONDS := 0.5
const MONSTER_TICK_SECONDS := 1.0 / 60.0
## Число одновременных портретов в походном интерфейсе.
const MAX_PARTY_SIZE: int = HeroPartyRules.MAX_PARTY_SIZE
const INVENTORY_SLOT_COUNT: int = 40

var map_data: DungeonMap
var campaign_id: String = ""
var _playthrough_category: String = PlaythroughCategory.CAMPAIGN
var _save_slot_id: int = 0
var _save_storage_id := ""
var _save_order := 0
var _save_digest := ""
var expedition: ExpeditionState
var adventure_profile: AdventureProfile
var gold: int = 0:
	set(value):
		gold = maxi(value, 0)
var _campaign_map_ids: Dictionary = {}
var _party_rules := HeroPartyRules.new()
var _party_start_map_id: String = ""
var hero: HeroState
var inventory_member: HeroState
var party: Array[HeroState] = []
var fallen_heroes: Array[HeroState] = []
var fallen_hero_locations: Array[Dictionary] = []
var _casualty_events: Array[HeroState] = []
var trap_random: RandomNumberGenerator = RandomNumberGenerator.new()
var _party_damage_events: Array[Dictionary] = []
var player_pos := Vector2i(-1, -1)
var steps: int = 0
var loot_victories: int = 0
var _reward_progression: DungeonRewardProgression
var keys: int = 0
var potions: int = 0
var carried_items: Dictionary = {} # Количество найденных предметов по ID, без интерфейса инвентаря.
var _inventory_order: Array[String] = []
var _bag_quantities: Array[int] = []
var _item_instances: Dictionary = {}
var _bag_instance_ids: Array[String] = []
var _next_item_instance_number: int = 0
var is_completed: bool = false # Выход достигнут в текущем прохождении.
var removed_entities: Dictionary = {} # ID объектов, исчезнувших только в этом прохождении.
var _energy_sources: Dictionary = {}
var _merchant_shop: Dictionary = {}
var merchant_shop_open: bool = false
var opened_chests: Dictionary = {} # ID открытых сундуков только в этом прохождении.
var disarmed_traps: Dictionary = {} # Неактивные механизмы текущего этажа.
var revealed_traps: Dictionary = {}
var discovered_secret_doors: Dictionary = {}
var _secret_discovered_this_action: bool = false
var _secret_region_key: Array = []
var _secret_regions: Dictionary = {}
var discharged_traps: Dictionary = {}
var failed_trap_disarms: Dictionary = {}
var last_move_detected_trap: bool = false
var pending_interaction: PendingInteraction
var _next_interaction_id: int = 0
var _trap_result_messages: Array[String] = []
var _trap_visual_events: Array[Dictionary] = []
var _terrain_changes: Dictionary = {}
var activated_triggers: Dictionary = {} # ID сработавших триггеров; обнуляется с новой сессией.
var shown_messages: Dictionary = {} # Авторские сообщения показываются один раз за прохождение.
var _message_events: Array[Dictionary] = []
var _trigger_events: Array[Dictionary] = [] # События последнего хода для игрового контроллера.
var last_event_message: String = ""
var active_combat: CombatSession:
	set(value):
		if active_combat == value:
			return
		if active_combat != null:
			active_combat.item_durability_changed.disconnect(item_durability_changed.emit)
		active_combat = value
		if active_combat != null:
			active_combat.item_durability_changed.connect(item_durability_changed.emit)
var encounter_monster_id: String = ""
var encounter_target := Vector2i(-1, -1)
var debug_open_map: bool = false # Только для теста редактора, никогда не сериализуется.
var is_editor_test: bool:
	get:
		return _playthrough_category == PlaythroughCategory.EDITOR_TEST
	set(value):
		if value and _playthrough_category == PlaythroughCategory.CAMPAIGN:
			_playthrough_category = PlaythroughCategory.EDITOR_TEST
		elif not value and _playthrough_category == PlaythroughCategory.EDITOR_TEST:
			_playthrough_category = PlaythroughCategory.CAMPAIGN
var _revealed_before_debug_open_map: Array = []
var revealed: Array = [] # revealed[y][x] = bool
var visible: Array = []  # visible[y][x] = bool
var _ground_loot_containers: Array[Dictionary] = []
var _ground_by_cell: Dictionary = {}
var _ground_by_id: Dictionary = {}
var _visible_bounds := Rect2i()
var _debug_visibility_applied: bool = false
var ground_loot_containers: Array[Dictionary]:
	get:
		return _ground_loot_containers.duplicate(true)
var _ground_loot_counter: int = 0
var claimed_exit_rewards: Dictionary = {}
var _floor_states: Dictionary = {}
var _monster_movement_by_floor: Dictionary = {}
var _monster_tick_accumulator: float = 0.0
var _monster_rng := RandomNumberGenerator.new()
var _monster_rng_initialized := false
var defer_cell_arrival := false
var _pending_arrival: Dictionary = {}
var _encounter_arrival: Dictionary = {}
var encounter_visual_cell := Vector2.ZERO
var _encounter_monster_origin := Vector2i(-1, -1)
var _player_step_elapsed: float = 0.0
var _monster_profiles_by_floor: Dictionary = {}
var _monster_entities_by_floor: Dictionary = {}
var _population_instances_by_floor: Dictionary = {}
var _population_run_seed: int = 0
var _generation_forecast_profile: DungeonHeroForecastProfile = DungeonHeroForecastProfile.default_profile()
var _generation_reward_supply: Dictionary = {}
var _reward_instances_by_floor: Dictionary = {}
var _trap_layouts_by_floor: Dictionary = {}
var _generation_reports_by_floor: Dictionary = {}
var _monster_cells_by_floor: Dictionary = {}
var _stairs_history: Array[Dictionary] = []
var _pending_return_exit: Dictionary = {}



func execute(action: GameAction) -> GameActionResult:
	_terrain_changes.clear()
	return GameActionResolver.execute(self, action)


func enable_autosave(store: ProgressSaveStore, maps: Dictionary, asynchronous: bool = false) -> void:
	if PlaythroughCategory.is_persistent(_playthrough_category) and _save_slot_id > 0:
		_autosave = ProgressAutosave.new(store, maps, asynchronous)


func checkpoint() -> bool:
	if _autosave == null:
		if expedition != null:
			adventure_statistics()
		return false
	var saved := _autosave.checkpoint(self)
	if not saved and not _autosave.last_error.is_empty():
		autosave_failed.emit(_autosave.last_error)
	return saved


func poll_autosave() -> void:
	if _autosave != null and not _autosave.poll(self):
		autosave_failed.emit(_autosave.last_error)


func flush_autosave() -> bool:
	if _autosave == null:
		return false
	if has_pending_arrival():
		_checkpoint_after_arrival = true
	var saved := _autosave.flush(self)
	if not saved and not _autosave.last_error.is_empty():
		autosave_failed.emit(_autosave.last_error)
	return saved


func _checkpoint_transition(accepted: bool) -> bool:
	if accepted:
		checkpoint()
	return accepted


func _begin_interaction(kind: PendingInteraction.Kind, context: Dictionary) -> void:
	_next_interaction_id += 1
	pending_interaction = PendingInteraction.new(_next_interaction_id, kind, context)


func _publish_interaction(event: Dictionary) -> void:
	event["interaction_id"] = pending_interaction.id
	pending_interaction.presentation = event.duplicate(true)
	_message_events.append(event)


func playthrough_category() -> String:
	return _playthrough_category


func save_slot_id() -> int:
	return _save_slot_id


func can_open_game_screen() -> bool:
	if map_data == null or is_editor_test:
		return false
	if _playthrough_category == PlaythroughCategory.ADVENTURE:
		return expedition != null and expedition.stage == ExpeditionState.EXPLORATION and _valid_adventure_context() and (not has_pending_encounter() or active_combat != null)
	return _playthrough_category == PlaythroughCategory.CAMPAIGN


func _init(category: String = PlaythroughCategory.CAMPAIGN) -> void:
	assert(PlaythroughCategory.is_valid(category))
	_playthrough_category = category
	_inventory_order.resize(INVENTORY_SLOT_COUNT)
	_inventory_order.fill("")
	_bag_quantities.resize(INVENTORY_SLOT_COUNT)
	_bag_quantities.fill(0)
	_bag_instance_ids.resize(INVENTORY_SLOT_COUNT)
	_bag_instance_ids.fill("")


static func create_adventure(profile: AdventureProfile = null, seed_value: Variant = null, difficulty_id: String = "", expedition_name: String = "") -> GameSession:
	var settings := profile if profile != null else AdventureProfile.default_profile()
	if settings == null or not settings.validation_error().is_empty():
		return null
	var state := ExpeditionState.create(seed_value)
	if state == null or (not difficulty_id.is_empty() and settings.difficulty_settings.profile(difficulty_id) == null):
		return null
	if not expedition_name.is_empty():
		var name := expedition_name.strip_edges()
		if not ExpeditionState.valid_name(name):
			return null
		state._expedition_name = name
	state._difficulty_id = difficulty_id
	var session := GameSession.new(PlaythroughCategory.ADVENTURE)
	session.expedition = state
	session.adventure_profile = settings
	session.gold = settings.starting_gold
	AdventureExpeditionStatistics.observe_wallet(state._statistics_context, session.gold)
	session.trap_random.seed = state.random.seed
	session._population_run_seed = state.random.seed
	return session


func adventure_confirm_difficulty(expected_revision: int, difficulty_id: String, expedition_name: String = "") -> bool:
	return _checkpoint_transition(ExpeditionFlow.confirm_difficulty(self, expected_revision, difficulty_id, expedition_name))


func adventure_hire(expected_revision: int, hero_id: String) -> bool:
	return _checkpoint_transition(ExpeditionFlow.hire(self, expected_revision, hero_id))


func adventure_cancel_hire(expected_revision: int, hero_id: String) -> bool:
	return _checkpoint_transition(ExpeditionFlow.cancel_hire(self, expected_revision, hero_id))


func adventure_finish_hiring(expected_revision: int) -> bool:
	return _checkpoint_transition(ExpeditionFlow.finish_hiring(self, expected_revision))


func adventure_offer_geometry_job() -> Dictionary:
	return ExpeditionFlow.offer_geometry_job(self)


func adventure_publish_offer_geometry(result: Dictionary) -> bool:
	return _checkpoint_transition(ExpeditionFlow.publish_offer_geometry(self, result))


func adventure_publish_offers(expected_revision: int, maps: Array[DungeonMap]) -> bool:
	return _checkpoint_transition(ExpeditionFlow.publish_offers(self, expected_revision, maps))


func adventure_confirm_selection(expected_revision: int, map_id: String, difficulty_id: Variant = null) -> bool:
	return _checkpoint_transition(ExpeditionFlow.confirm_selection(self, expected_revision, map_id, difficulty_id))


func adventure_back(expected_revision: int, target: String) -> bool:
	return _checkpoint_transition(ExpeditionFlow.back(self, expected_revision, target))


func adventure_shop_assortment() -> Dictionary:
	if expedition == null or adventure_profile == null or expedition.needs_difficulty():
		return {}
	return adventure_profile.shop_profile.assortment_for_raid(adventure_profile.progression_profile, expedition.next_raid_number)


func adventure_generate_shop_stock() -> Dictionary:
	if expedition == null or expedition.stage != ExpeditionState.PREPARATION:
		return {}
	if not expedition.shop_snapshot().initialized and not adventure_ensure_shop(expedition.revision):
		return {}
	return expedition.shop_snapshot()


func adventure_ensure_shop(expected_revision: int) -> bool:
	return _checkpoint_transition(ExpeditionFlow.ensure_shop(self, expected_revision))


func adventure_publish_generation(expected_revision: int, result: Dictionary, verification: ExpeditionGenerationWorker.VerifiedResult = null) -> bool:
	return _checkpoint_transition(ExpeditionFlow.publish_generation(self, expected_revision, result, verification))


func adventure_confirm_departure(expected_revision: int) -> bool:
	return _checkpoint_transition(ExpeditionFlow.confirm_departure(self, expected_revision))


func adventure_begin_exploration(expected_revision: int, cancellation: GenerationCancellation = null) -> bool:
	return _checkpoint_transition(ExpeditionFlow.begin_exploration(self, expected_revision, cancellation))


func can_confirm_adventure_exit() -> bool:
	return _playthrough_category == PlaythroughCategory.ADVENTURE and expedition != null and expedition.stage == ExpeditionState.EXPLORATION and not is_party_defeated() and _adventure_safe_boundary() and is_completed and _adventure_terminal_exit_available()


func _adventure_terminal_exit_available() -> bool:
	if expedition == null or map_data == null or map_data.map_id != expedition.selected_map_id or not _adventure_boss_defeated():
		return false
	var stairs := _find_active_entity(player_pos, "stairs_down")
	return not stairs.is_empty() and DungeonMap.exit_target_id(stairs).is_empty()


func _active_raid_statistics() -> Dictionary:
	return expedition._raid_statistics if expedition != null and expedition.stage == ExpeditionState.EXPLORATION else {}


func adventure_raid_summary() -> Dictionary:
	if expedition == null:
		return {}
	if expedition.stage == ExpeditionState.CREDIT:
		return expedition._history.back().statistics.duplicate(true)
	if map_data == null or expedition.stage not in [ExpeditionState.EXPLORATION, ExpeditionState.RESULT]:
		return {}
	var data := expedition._raid_statistics
	if data.is_empty():
		return {}
	var passport := AdventureOfferPassport.describe(expedition._selected_map)
	if passport.is_empty():
		passport = AdventureOfferPassport.describe_legacy(expedition._selected_map)
	var visited_cells: Array = revealed
	if debug_open_map and _revealed_before_debug_open_map.size() == map_data.height:
		visited_cells = _revealed_before_debug_open_map
	var summary := AdventureRaidStatistics.summary(data, map_data, {"revealed": visited_cells}, party, fallen_heroes, steps,
		str(expedition._active_progression.get("tier_id", "")), passport)
	summary["maximum_size"] = Vector2i(map_data.width, map_data.height) == adventure_profile.size_profile.maximum_size
	return summary


func adventure_statistics() -> Dictionary:
	if expedition == null:
		return {}
	AdventureExpeditionStatistics.observe_wallet(expedition._statistics_context, gold)
	var active := adventure_raid_summary() if expedition.stage in [ExpeditionState.EXPLORATION, ExpeditionState.RESULT] else {}
	var statistics := AdventureExpeditionStatistics.collect(expedition, active)
	statistics["achievement_ids"] = AdventureExpeditionStatistics.refresh_achievements(expedition, statistics)
	return statistics


func _record_adventure_unique(instance: ItemInstance) -> void:
	if expedition != null and expedition.stage in [ExpeditionState.PREPARATION, ExpeditionState.EXPLORATION] and map_data != null and instance != null and instance.rarity == ItemInstance.Rarity.UNIQUE:
		expedition._statistics_context.unique_found = 1


func _observe_adventure_wallet() -> void:
	if expedition != null:
		AdventureExpeditionStatistics.observe_wallet(expedition._statistics_context, gold)


func record_adventure_combat(combat: CombatSession) -> void:
	AdventureRaidStatistics.record_battle(_active_raid_statistics(), combat)


func adventure_credit_exit(expected_revision: int, statistics: Dictionary = {}) -> bool:
	return _checkpoint_transition(ExpeditionFlow.credit_exit(self, expected_revision, statistics))


func adventure_next_raid(expected_revision: int) -> bool:
	return _checkpoint_transition(ExpeditionFlow.next_raid(self, expected_revision))


func _adventure_safe_boundary() -> bool:
	return active_combat == null and not has_pending_encounter() and pending_interaction == null and not has_pending_arrival()


func adventure_can_suspend() -> bool:
	return _playthrough_category == PlaythroughCategory.ADVENTURE and not progress_snapshot().is_empty()


func _compact_credited_world() -> void:
	expedition._compact_credit()
	_clear_adventure_world()
	is_completed = true


func _clear_adventure_world() -> void:
	map_data = null
	_party_start_map_id = ""
	_pending_arrival.clear()
	_encounter_arrival.clear()
	_revealed_before_debug_open_map.clear()
	_visible_bounds = Rect2i()
	_debug_visibility_applied = false
	_secret_discovered_this_action = false
	last_move_detected_trap = false
	_checkpoint_after_arrival = false
	_player_step_elapsed = 0.0
	_monster_tick_accumulator = 0.0
	player_pos = Vector2i(-1, -1)
	is_completed = false
	_floor_states.clear()
	_stairs_history.clear()
	_pending_return_exit.clear()
	_monster_movement_by_floor.clear()
	_monster_profiles_by_floor.clear()
	_monster_entities_by_floor.clear()
	_monster_cells_by_floor.clear()
	_population_instances_by_floor.clear()
	_reward_instances_by_floor.clear()
	_trap_layouts_by_floor.clear()
	_generation_reports_by_floor.clear()
	_ground_loot_containers.clear()
	_ground_by_cell.clear()
	_ground_by_id.clear()
	fallen_heroes.clear()
	fallen_hero_locations.clear()
	_casualty_events.clear()
	_party_damage_events.clear()
	removed_entities.clear()
	opened_chests.clear()
	_energy_sources.clear()
	_merchant_shop.clear()
	merchant_shop_open = false
	claimed_exit_rewards.clear()
	disarmed_traps.clear()
	revealed_traps.clear()
	discharged_traps.clear()
	failed_trap_disarms.clear()
	discovered_secret_doors.clear()
	activated_triggers.clear()
	shown_messages.clear()
	_secret_regions.clear()
	_secret_region_key.clear()
	revealed.clear()
	visible.clear()
	_message_events.clear()
	_trigger_events.clear()
	_trap_result_messages.clear()
	_trap_visual_events.clear()
	_terrain_changes.clear()
	_reward_progression = null
	last_event_message = ""


static func start_for(map_ref: DungeonMap, hero_id: String = HeroCatalog.DEFAULT_HERO_ID, open_map: bool = false, rng: RandomNumberGenerator = null, cancellation: GenerationCancellation = null) -> GameSession:
	return start_for_party(map_ref, [hero_id], open_map, rng, false, cancellation)


static func start_for_party(map_ref: DungeonMap, hero_ids: Array[String], open_map: bool = false, rng: RandomNumberGenerator = null, editor_test: bool = false, cancellation: GenerationCancellation = null, test_population_seed: Variant = null, test_loadout: Dictionary = {}) -> GameSession:
	if GenerationCancellation.requested(cancellation):
		return null
	if test_population_seed != null and (not editor_test or not test_population_seed is int):
		return null
	if not test_loadout.is_empty() and not editor_test:
		return null
	if hero_ids.is_empty() or hero_ids.size() > MAX_PARTY_SIZE:
		return null
	var members := PartyFormation.members(hero_ids)
	if members.is_empty():
		return null
	var unique_ids: Dictionary = {}
	for hero_id in members:
		if not HeroCatalog.has(hero_id) or unique_ids.has(hero_id):
			return null
		unique_ids[hero_id] = true
	if map_ref == null:
		return null
	var rules: HeroPartyRules = HeroPartyRules.new() if editor_test else HeroPartyRules.from_metadata(map_ref.metadata)
	if rules == null or not rules.accepts_party(members):
		return null
	var spawn := map_ref.find_entity_position("player_spawn")
	if spawn.x < 0 or spawn.y < 0:
		return null
	ItemCatalog.prepare()
	LootProfileCatalog.prepare()
	var session := GameSession.new(PlaythroughCategory.EDITOR_TEST if editor_test else PlaythroughCategory.CAMPAIGN)
	session.map_data = map_ref.copy_for_play()
	if session.map_data == null:
		return null
	session._party_rules = rules
	session._party_start_map_id = map_ref.map_id
	session._initialize_party(hero_ids)
	if rng == null:
		session.trap_random.randomize()
	else:
		session.trap_random = rng
	session._population_run_seed = session.trap_random.seed if test_population_seed == null else int(test_population_seed)
	var generation_context := session
	if not test_loadout.is_empty():
		generation_context = GameSession._forecast_shell()
		if not generation_context.restore_party_state(test_loadout):
			return null
		generation_context._population_run_seed = session._population_run_seed
	var report := generation_context._new_generation_report(session.map_data, spawn, 0) if editor_test else {}
	var initial_seed: Variant = session._population_run_seed if editor_test else null
	var prepared := generation_context._prepare_floor_content(session.map_data, spawn, cancellation, 0, false, initial_seed, report)
	if prepared.is_empty():
		return null
	session.map_data = prepared.map
	session._store_floor_content(prepared, report)
	session.player_pos = spawn
	session.debug_open_map = open_map
	session._init_masks()
	session._refresh_visibility()
	session._collect_pickups_at(spawn)
	session._activate_triggers_at(spawn)
	session._activate_message_at(spawn, "enter")
	if not test_loadout.is_empty() and not session.restore_party_state(test_loadout):
		return null
	return session


func _initialize_party(hero_ids: Array[String]) -> void:
	for index in range(hero_ids.size()):
		var hero_id := hero_ids[index]
		if hero_id.is_empty():
			continue
		var member := HeroState.new(HeroCatalog.get_hero(hero_id))
		member.formation_slot = index
		party.append(member)
		_register_member_instances(member)
		if not member.equipped_weapon_id.is_empty():
			carried_items[member.equipped_weapon_id] = int(carried_items.get(member.equipped_weapon_id, 0)) + 1
	hero = party[0]


static func _forecast_shell() -> GameSession:
	var result := GameSession.new()
	result.map_data = DungeonMap.new()
	result.map_data.map_id = "hero_forecast"
	result.map_data.width = 1
	result.map_data.height = 1
	result.map_data.terrain = [["floor"]]
	result.player_pos = Vector2i.ZERO
	result._init_masks()
	return result


static func create_forecast_party(hero_ids: Array[String]) -> GameSession:
	if not HeroPartyRules.new().accepts_party(hero_ids):
		return null
	for id in hero_ids:
		if not HeroCatalog.has(id):
			return null
	var result := _forecast_shell()
	result._initialize_party(hero_ids)
	return result


func copy_for_forecast() -> GameSession:
	if party.is_empty() or hero == null or not party.has(hero) or party.size() > MAX_PARTY_SIZE:
		return null
	var result := _forecast_shell()
	for id in _item_instances:
		var instance := _item_instances[id] as ItemInstance
		if instance == null:
			return null
		var copy := ItemInstance.from_dict(instance.to_dict())
		if copy == null:
			return null
		result._item_instances[id] = copy
	for member in party:
		if member == null or member.definition == null or member.health <= 0:
			return null
		var copy := member.copy_for_forecast()
		copy.item_instances = result._item_instances
		result.party.append(copy)
	result.hero = result.party[party.find(hero)]
	result.gold = gold
	result.carried_items = carried_items.duplicate(true)
	result._inventory_order = _inventory_order.duplicate()
	result._bag_quantities = _bag_quantities.duplicate()
	result._bag_instance_ids = _bag_instance_ids.duplicate()
	result._next_item_instance_number = _next_item_instance_number
	result.keys = keys
	result.potions = potions
	result.steps = steps
	result.loot_victories = loot_victories
	result.trap_random.seed = trap_random.seed
	result.trap_random.state = trap_random.state
	return result


func set_campaign(campaign: CampaignDefinition) -> bool:
	if _playthrough_category == PlaythroughCategory.ADVENTURE or campaign == null or map_data == null or not campaign.map_ids.has(map_data.map_id):
		return false
	var allowed: Dictionary = {}
	for map_id in campaign.map_ids:
		allowed[map_id] = true
	campaign_id = campaign.campaign_id
	_campaign_map_ids = allowed
	return true


func is_map_in_campaign(map_id: String) -> bool:
	if _playthrough_category == PlaythroughCategory.ADVENTURE:
		return false
	return _campaign_map_ids.has(map_id) if not campaign_id.is_empty() else not OfficialCampaignLibrary.is_official_id(map_id)


func equipment_item_id(slot_id: String) -> String:
	return _member_equipment_id(_inventory_equipment_member(), slot_id)


func _inventory_equipment_member() -> HeroState:
	return inventory_member if inventory_member != null and party.has(inventory_member) else hero


func inventory_slot_ids() -> Array[String]:
	return _inventory_order.duplicate()


func inventory_slot_quantity(index: int) -> int:
	return _bag_quantities[index] if index >= 0 and index < _bag_quantities.size() else 0


static func _stack_capacity(bag: Array[String], quantities: Array[int], item: ItemDefinition) -> int:
	var capacity: int = 0
	var limit: int = item.stack_limit()
	for index in range(bag.size()):
		if bag[index].is_empty():
			capacity += limit
		elif bag[index] == item.item_id and item.stackable:
			capacity += maxi(0, limit - quantities[index])
	return capacity


static func _fill_stack_slots(bag: Array[String], quantities: Array[int], item: ItemDefinition, amount: int) -> int:
	var remaining: int = amount
	var limit: int = item.stack_limit()
	for index in range(bag.size()):
		if bag[index] != item.item_id:
			continue
		var added: int = mini(remaining, maxi(0, limit - quantities[index]))
		quantities[index] += added
		remaining -= added
		if remaining == 0:
			return amount
	for index in range(bag.size()):
		if not bag[index].is_empty():
			continue
		var added: int = mini(remaining, limit)
		bag[index] = item.item_id
		quantities[index] = added
		remaining -= added
		if remaining == 0:
			break
	return amount - remaining


func _update_carried_count(item_id: String, delta: int) -> void:
	carried_items[item_id] = int(carried_items.get(item_id, 0)) + delta
	keys = int(carried_items.get("key", 0))
	potions = int(carried_items.get("potion", 0))


func item_instance(instance_id: String) -> ItemInstance:
	return _item_instances.get(instance_id) as ItemInstance


func inventory_instance_id(index: int) -> String:
	return _bag_instance_ids[index] if index >= 0 and index < _bag_instance_ids.size() else ""


func equipment_instance_id(slot_id: String, member: HeroState = null) -> String:
	var selected: HeroState = member if member != null else _inventory_equipment_member()
	return str(selected.equipped_instance_ids.get(slot_id, "")) if selected != null else ""


func _allocate_item_instance(item: ItemDefinition, durability: int = -1) -> ItemInstance:
	_next_item_instance_number += 1
	return ItemInstance.create("item_%d" % _next_item_instance_number, item, durability)


func _create_item_instance(item_id: String, durability: int = -1) -> ItemInstance:
	var result: ItemInstance = _allocate_item_instance(ItemCatalog.get_item(item_id), durability)
	if result != null:
		_item_instances[result.instance_id] = result
	return result


func _register_member_instances(member: HeroState) -> void:
	member.item_instances = _item_instances
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id: String = _member_equipment_id(member, slot_id)
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		if definition == null or definition.category != ItemDefinition.Category.EQUIPMENT or definition.stackable:
			continue
		var durability: int = member.current_shield_durability(item_id) if _is_shield(item_id) else -1
		var instance: ItemInstance = _create_item_instance(item_id, durability)
		member.equipped_instance_ids[slot_id] = instance.instance_id


func _restore_legacy_item_instances() -> void:
	_bag_instance_ids.resize(INVENTORY_SLOT_COUNT)
	_bag_instance_ids.fill("")
	for member in party:
		member.equipped_instance_ids.clear()
		_register_member_instances(member)
	var shield_layout: Dictionary = _shield_layout(_inventory_order, _equipment_snapshot(hero), hero) if hero != null else {}
	for index in range(_inventory_order.size()):
		var item_id: String = _inventory_order[index]
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		if definition == null or definition.category != ItemDefinition.Category.EQUIPMENT or definition.stackable:
			continue
		var instance: ItemInstance = _create_item_instance(item_id, int(shield_layout.get("bag:%d" % index, -1)))
		_bag_instance_ids[index] = instance.instance_id


func _instance_at(kind: String, slot: Variant, member: HeroState) -> String:
	if kind == "bag":
		return _bag_instance_ids[int(slot)]
	return str(member.equipped_instance_ids.get(str(slot), ""))


func _set_instance_at(kind: String, slot: Variant, member: HeroState, instance_id: String) -> void:
	if kind == "bag":
		_bag_instance_ids[int(slot)] = instance_id
	elif instance_id.is_empty():
		member.equipped_instance_ids.erase(str(slot))
	else:
		member.equipped_instance_ids[str(slot)] = instance_id


func _update_instance_shield_values(layout: Dictionary, member: HeroState) -> void:
	for index in range(_bag_instance_ids.size()):
		var bag_shield_instance: ItemInstance = item_instance(_bag_instance_ids[index])
		if bag_shield_instance != null and _is_shield(bag_shield_instance.item_id) and layout.has("bag:%d" % index):
			ItemDurabilityService.sync_shield(bag_shield_instance, int(layout["bag:%d" % index]))
	if member != null:
		for slot_id in member.equipped_instance_ids:
			var equipped_shield_instance: ItemInstance = item_instance(str(member.equipped_instance_ids[slot_id]))
			if equipped_shield_instance != null and _is_shield(equipped_shield_instance.item_id) and layout.has("equipment:%s" % slot_id):
				ItemDurabilityService.sync_shield(equipped_shield_instance, int(layout["equipment:%s" % slot_id]))


func swap_inventory_slots(source: int, destination: int) -> bool:
	return transfer_inventory_item("bag", source, "bag", destination)


func _equipment_snapshot(member: HeroState = null) -> Dictionary:
	var selected: HeroState = member if member != null else _inventory_equipment_member()
	var current: Dictionary = {"off_hand": _member_equipment_id(selected, "off_hand")}
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		current[slot_id] = _member_equipment_id(selected, slot_id)
	return current


func _apply_equipment_snapshot(member: HeroState, equipped: Dictionary) -> void:
	member.equipped_weapon_id = str(equipped["main_hand"])
	member.equipped_shield_id = str(equipped["off_hand"])
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		if slot_id != "main_hand" and slot_id != "off_hand":
			var item_id: String = str(equipped[slot_id])
			if item_id.is_empty():
				member.equipped_accessories.erase(slot_id)
			else:
				member.equipped_accessories[slot_id] = item_id


func _can_equip_layout(equipped: Dictionary) -> bool:
	var weapon_id: String = str(equipped.get("main_hand", ""))
	var weapon: ItemDefinition = ItemCatalog.get_item(weapon_id)
	if weapon != null and weapon.two_handed and not str(equipped.get("off_hand", "")).is_empty():
		return false
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id: String = str(equipped.get(slot_id, ""))
		if item_id.is_empty():
			continue
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		if definition == null or definition.stackable or not EquipmentSlotRules.accepts(slot_id, definition):
			return false
	return true


func _free_equipment_slot(item: ItemDefinition, equipped: Dictionary) -> String:
	for slot_id in EquipmentSlotRules.matching_slots(item):
		if not str(equipped.get(slot_id, "")).is_empty():
			continue
		var candidate: Dictionary = equipped.duplicate()
		candidate[slot_id] = item.item_id
		if _can_equip_layout(candidate):
			return slot_id
	return ""


func preferred_equipment_slot(bag_index: int, preferred: String = "") -> String:
	if bag_index < 0 or bag_index >= _inventory_order.size():
		return ""
	var item: ItemDefinition = ItemCatalog.get_item(_inventory_order[bag_index])
	var slots: Array[String] = EquipmentSlotRules.matching_slots(item)
	if slots.has(preferred) and can_transfer_inventory_item("bag", bag_index, "equipment", preferred):
		return preferred
	for slot_id in slots:
		if equipment_item_id(slot_id).is_empty() and can_transfer_inventory_item("bag", bag_index, "equipment", slot_id):
			return slot_id
	for slot_id in slots:
		if can_transfer_inventory_item("bag", bag_index, "equipment", slot_id):
			return slot_id
	return ""


func _is_shield(item_id: String) -> bool:
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	return item != null and item.equipment_slot == ItemDefinition.EquipmentSlot.SHIELD


func _shield_layout(bag: Array[String], equipped: Dictionary, member: HeroState = null) -> Dictionary:
	var selected: HeroState = member if member != null else _inventory_equipment_member()
	if selected != hero:
		var shared: Dictionary = _shield_layout(bag, _equipment_snapshot(hero), hero)
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var item_id: String = str(equipped.get(slot_id, ""))
			if _is_shield(item_id):
				shared["equipment:%s" % slot_id] = selected.current_shield_durability(item_id)
		return shared
	var values_at: Dictionary = {}
	var cursors: Dictionary = {}
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id: String = str(equipped.get(slot_id, ""))
		if _is_shield(item_id):
			var values: Array = selected.shield_durabilities.get(item_id, [])
			var cursor: int = int(cursors.get(item_id, 0))
			values_at["equipment:%s" % slot_id] = int(values[cursor]) if cursor < values.size() else _new_shield_durability(item_id)
			cursors[item_id] = cursor + 1
	for index in range(bag.size()):
		var item_id: String = bag[index]
		if _is_shield(item_id):
			var values: Array = selected.shield_durabilities.get(item_id, [])
			var cursor: int = int(cursors.get(item_id, 0))
			values_at["bag:%d" % index] = int(values[cursor]) if cursor < values.size() else _new_shield_durability(item_id)
			cursors[item_id] = cursor + 1
	return values_at

func _new_shield_durability(item_id: String) -> int:
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	return ItemDurabilityService.nominal_maximum(item)


func _apply_shield_layout(bag: Array[String], equipped: Dictionary, values_at: Dictionary, member: HeroState = null) -> void:
	var selected: HeroState = member if member != null else _inventory_equipment_member()
	if selected != hero:
		var primary_equipment: Dictionary = _equipment_snapshot(hero)
		var primary_values: Dictionary = _shield_layout(bag, primary_equipment, hero)
		for index in range(bag.size()):
			if _is_shield(bag[index]):
				primary_values["bag:%d" % index] = values_at.get("bag:%d" % index, _new_shield_durability(bag[index]))
		_apply_shield_layout(bag, primary_equipment, primary_values, hero)
		var selected_values: Dictionary = selected.shield_durabilities.duplicate(true)
		for item_id in selected_values.keys():
			if _is_shield(str(item_id)):
				selected_values.erase(item_id)
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var item_id: String = str(equipped.get(slot_id, ""))
			if _is_shield(item_id):
				var values: Array = selected_values.get(item_id, [])
				values.append(int(values_at.get("equipment:%s" % slot_id, _new_shield_durability(item_id))))
				selected_values[item_id] = values
		selected.shield_durabilities = selected_values
		return
	var updated: Dictionary = selected.shield_durabilities.duplicate(true)
	for item_id in updated.keys():
		if _is_shield(str(item_id)):
			updated.erase(item_id)
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id: String = str(equipped.get(slot_id, ""))
		if _is_shield(item_id):
			var values: Array = updated.get(item_id, [])
			values.append(int(values_at.get("equipment:%s" % slot_id, _new_shield_durability(item_id))))
			updated[item_id] = values
	for index in range(bag.size()):
		var item_id: String = bag[index]
		if _is_shield(item_id):
			var values: Array = updated.get(item_id, [])
			values.append(int(values_at.get("bag:%d" % index, _new_shield_durability(item_id))))
			updated[item_id] = values
	selected.shield_durabilities = updated

func inventory_shield_durability(index: int) -> int:
	var instance: ItemInstance = item_instance(inventory_instance_id(index))
	return instance.durability if instance != null and _is_shield(instance.item_id) else 0


func can_transfer_inventory_item(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> bool:
	return _planned_inventory_transfer(from_kind, from_slot, to_kind, to_slot).size() > 0


func transfer_inventory_item(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> bool:
	var plan: Dictionary = _planned_inventory_transfer(from_kind, from_slot, to_kind, to_slot)
	if plan.is_empty():
		return false
	if bool(plan.get("merge", false)):
		_inventory_order = plan["bag"]
		_bag_quantities = plan["quantities"]
		return true
	var member: HeroState = _inventory_equipment_member()
	var source_instance: String = _instance_at(from_kind, from_slot, member)
	var target_instance: String = _instance_at(to_kind, to_slot, member)
	_set_instance_at(from_kind, from_slot, member, target_instance)
	_set_instance_at(to_kind, to_slot, member, source_instance)
	if plan.has("displaced_off_hand"):
		var misplaced: String = str(member.equipped_instance_ids.get("off_hand", ""))
		_bag_instance_ids[int(plan["displaced_off_hand"])] = misplaced
		member.equipped_instance_ids.erase("off_hand")
	_inventory_order = plan["bag"]
	_bag_quantities = plan["quantities"]
	var equipped: Dictionary = plan["equipment"]
	_apply_equipment_snapshot(member, equipped)
	_apply_shield_layout(_inventory_order, equipped, plan["shield_layout"])
	_update_instance_shield_values(plan["shield_layout"], member)
	member._recalculate_equipment_stats()
	member.health = mini(member.health, member.effective_max_health())
	return true


func _planned_inventory_transfer(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> Dictionary:
	if hero == null or not (from_kind in ["bag", "equipment"]) or not (to_kind in ["bag", "equipment"]):
		return {}
	if (from_kind == "bag" and typeof(from_slot) != TYPE_INT) or (to_kind == "bag" and typeof(to_slot) != TYPE_INT):
		return {}
	var bag: Array[String] = inventory_slot_ids()
	var quantities: Array[int] = _bag_quantities.duplicate()
	var equipped: Dictionary = _equipment_snapshot()
	var source: String = ""
	var target: String = ""
	var source_index: int = -1
	var target_index: int = -1
	var source_slot: String = ""
	var target_slot: String = ""
	if from_kind == "bag":
		source_index = int(from_slot)
		if source_index < 0 or source_index >= bag.size():
			return {}
		source = bag[source_index]
	else:
		source_slot = str(from_slot)
		if not equipped.has(source_slot):
			return {}
		source = str(equipped[source_slot])
	if source.is_empty():
		return {}
	if to_kind == "bag":
		target_index = int(to_slot)
		if target_index < 0 or target_index >= bag.size():
			return {}
		target = bag[target_index]
	else:
		target_slot = str(to_slot)
		if not equipped.has(target_slot):
			return {}
		target = str(equipped[target_slot])
	if from_kind == to_kind and from_slot == to_slot:
		return {}
	if from_kind == "bag" and to_kind == "bag" and source == target:
		var definition: ItemDefinition = ItemCatalog.get_item(source)
		if definition != null and definition.stackable:
			var moved: int = mini(quantities[source_index], definition.stack_limit() - quantities[target_index])
			if moved <= 0:
				return {}
			quantities[source_index] -= moved
			quantities[target_index] += moved
			if quantities[source_index] == 0:
				bag[source_index] = ""
			return {"bag": bag, "quantities": quantities, "merge": true}
	if to_kind == "equipment" and not EquipmentSlotRules.accepts(target_slot, ItemCatalog.get_item(source)):
		return {}
	if from_kind == "equipment" and not target.is_empty() and not EquipmentSlotRules.accepts(source_slot, ItemCatalog.get_item(target)):
		return {}
	var shield_layout: Dictionary = _shield_layout(bag, equipped)
	var source_quantity: int = quantities[source_index] if from_kind == "bag" else 1
	var target_quantity: int = quantities[target_index] if to_kind == "bag" else (0 if target.is_empty() else 1)
	var source_location: String = "bag:%d" % source_index if from_kind == "bag" else "equipment:%s" % source_slot
	var target_location: String = "bag:%d" % target_index if to_kind == "bag" else "equipment:%s" % target_slot
	var source_durability: Variant = shield_layout.get(source_location)
	var target_durability: Variant = shield_layout.get(target_location)
	shield_layout.erase(source_location)
	shield_layout.erase(target_location)
	if from_kind == "bag":
		bag[source_index] = target
		quantities[source_index] = target_quantity
	else:
		equipped[source_slot] = target
	if to_kind == "bag":
		bag[target_index] = source
		quantities[target_index] = source_quantity
	else:
		equipped[target_slot] = source
	if source_durability != null:
		shield_layout[target_location] = source_durability
	if target_durability != null:
		shield_layout[source_location] = target_durability
	var displaced_off_hand := -1
	var current_weapon: ItemDefinition = ItemCatalog.get_item(str(equipped["main_hand"]))
	if current_weapon != null and current_weapon.two_handed and not str(equipped["off_hand"]).is_empty():
		if to_kind == "equipment" and target_slot == "off_hand":
			return {}
		var off_hand: String = str(equipped["off_hand"])
		var free_index: int = bag.find("")
		if free_index < 0:
			return {}
		displaced_off_hand = free_index
		bag[free_index] = off_hand
		quantities[free_index] = 1
		equipped["off_hand"] = ""
		if shield_layout.has("equipment:off_hand"):
			shield_layout["bag:%d" % free_index] = shield_layout["equipment:off_hand"]
			shield_layout.erase("equipment:off_hand")
	if not _can_equip_layout(equipped):
		return {}
	var plan := {"bag": bag, "quantities": quantities, "equipment": equipped, "shield_layout": shield_layout}
	if displaced_off_hand >= 0:
		plan["displaced_off_hand"] = displaced_off_hand
	return plan


func map_party_representative() -> HeroState:
	var positions := PartyFormation.member_slots(party)
	for index in range(positions.size() - 1, -1, -1):
		var member: HeroState = positions[index]
		if member != null and member.health > 0:
			return member
	return hero


func party_members() -> Array[HeroState]:
	var members: Array[HeroState] = []
	members.append_array(party)
	return members


func _member_equipment_id(member: HeroState, slot_id: String) -> String:
	return EquipmentSlotRules.equipped_item_id(member, slot_id)


func _clear_member_equipment(member: HeroState) -> void:
	member.equipped_weapon_id = ""
	member.equipped_shield_id = ""
	member.equipped_accessories.clear()
	member.equipped_instance_ids.clear()
	member._recalculate_equipment_stats()


func _ground_instance_ids() -> Dictionary:
	var ids: Dictionary = {}
	var containers: Array = _ground_loot_containers.duplicate()
	for floor_id in _floor_states:
		if map_data == null or floor_id != map_data.map_id:
			containers.append_array(_floor_states[floor_id].get("ground_loot", []))
	for container in containers:
		for entry in container["loot"]:
			for record in entry.get("instances", []):
				ids[str(record["instance_id"])] = true
	return ids


func _materialize_legacy_ground_entry(entry: Dictionary) -> void:
	var item: ItemDefinition = ItemCatalog.get_item(str(entry["item_id"]))
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable or entry.has("instances"):
		return
	var records: Array[Dictionary] = []
	var durabilities: Array = entry.get("durabilities", [])
	for index in range(int(entry["quantity"])):
		var durability: int = int(durabilities[index]) if index < durabilities.size() else -1
		var instance: ItemInstance = _allocate_item_instance(item, durability)
		records.append(instance.to_dict())
	entry["instances"] = records


func _append_ground_loot(cell: Vector2i, entries: Array[Dictionary], fallen: HeroState = null) -> void:
	if entries.is_empty():
		return
	var resolved: Array[Dictionary] = entries.duplicate(true)
	for entry in resolved:
		_materialize_legacy_ground_entry(entry)
	if fallen == null:
		for container in _ground_by_cell.get(cell, []):
			if not container.has("fallen_instance_id"):
				container["loot"].append_array(resolved)
				return
	_ground_loot_counter += 1
	var container := {"id": "ground_%d" % _ground_loot_counter,
		"x": cell.x, "y": cell.y, "loot": resolved}
	if fallen != null:
		container["fallen_instance_id"] = fallen.instance_id
		container["hero_id"] = fallen.definition.hero_id
	_add_ground_container(container)


func _add_ground_container(container: Dictionary) -> void:
	_ground_loot_containers.append(container)
	var cell := Vector2i(int(container["x"]), int(container["y"]))
	if not _ground_by_cell.has(cell):
		_ground_by_cell[cell] = []
	_ground_by_cell[cell].append(container)
	_ground_by_id[str(container["id"])] = container


func _remove_ground_container(container: Dictionary) -> void:
	_ground_loot_containers.erase(container)
	_ground_by_id.erase(str(container["id"]))
	var cell := Vector2i(int(container["x"]), int(container["y"]))
	var entries: Array = _ground_by_cell[cell]
	entries.erase(container)
	if entries.is_empty():
		_ground_by_cell.erase(cell)


func _ground_container_at(cell: Vector2i) -> Dictionary:
	var entries: Array = _ground_by_cell.get(cell, [])
	return entries.front() if not entries.is_empty() else {}


func ground_container_at(cell: Vector2i) -> Dictionary:
	return _ground_container_at(cell).duplicate(true)


func ground_containers_at(cell: Vector2i) -> Array:
	return _ground_by_cell.get(cell, []).duplicate(true)


func ground_container_by_id(container_id: String) -> Dictionary:
	var container: Dictionary = _ground_by_id.get(container_id, {})
	return container.duplicate(true)


func _shield_durability_for_drop(member: HeroState, item_id: String) -> int:
	var values: Array = member.shield_durabilities.get(item_id, [])
	if values.is_empty():
		var shield: ItemDefinition = ItemCatalog.get_item(item_id)
		return ItemDurabilityService.nominal_maximum(shield)
	var durability: int = int(values.pop_front())
	member.shield_durabilities[item_id] = values
	return durability


func take_casualty_events() -> Array[HeroState]:
	var events: Array[HeroState] = _casualty_events.duplicate()
	_casualty_events.clear()
	return events


func record_casualties() -> Array[HeroState]:
	var casualties: Array[HeroState] = []
	for member in party:
		if member == null:
			continue
		if not member.last_shield_broken.is_empty():
			resolve_broken_shield(member)
		if member.health <= 0:
			casualties.append(member)
	if casualties.is_empty():
		return casualties
	var bag: Array[String] = inventory_slot_ids()
	var bag_instance_ids: Array[String] = _bag_instance_ids.duplicate()
	var bag_shields: Dictionary = _shield_layout(bag, _equipment_snapshot(hero), hero) if hero != null else {}
	_update_instance_shield_values(bag_shields, hero)
	var survivor: HeroState = null
	for member in party:
		if member != null and member.health > 0:
			survivor = member
			break
	if survivor != null:
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var item_id: String = _member_equipment_id(survivor, slot_id)
			if _is_shield(item_id):
				bag_shields["equipment:%s" % slot_id] = survivor.current_shield_durability(item_id)
	var ground: Array[Dictionary] = []
	var death_gold: int = gold if survivor == null and _playthrough_category != PlaythroughCategory.ADVENTURE else 0
	for member in casualties:
		var equipped_at_death: Dictionary = {}
		var durability_at_death: Dictionary = member.shield_durabilities.duplicate(true)
		var dropped: Array[Dictionary] = []
		var seen_instances: Dictionary = {}
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var item_id: String = _member_equipment_id(member, slot_id)
			if item_id.is_empty():
				continue
			equipped_at_death[slot_id] = item_id
			var instance_id: String = str(member.equipped_instance_ids.get(slot_id, ""))
			if not instance_id.is_empty() and seen_instances.has(instance_id):
				continue
			seen_instances[instance_id] = true
			var instance: ItemInstance = item_instance(instance_id)
			var entry := {"item_id": item_id, "quantity": 1}
			if _is_shield(item_id):
				var durability := _shield_durability_for_drop(member, item_id)
				if instance != null:
					ItemDurabilityService.sync_shield(instance, durability)
					durability = instance.durability
				entry["durabilities"] = [durability]
			if instance != null:
				entry["instances"] = [instance.to_dict()]
				_item_instances.erase(instance_id)
			carried_items[item_id] = maxi(int(carried_items.get(item_id, 0)) - 1, 0)
			dropped.append(entry)
		_append_ground_loot(player_pos, dropped, member)
		_clear_member_equipment(member)
		fallen_heroes.append(member)
		fallen_hero_locations.append({
			"hero": member, "map_id": map_data.map_id,
			"position": player_pos, "equipment_at_death": equipped_at_death,
			"shield_durabilities_at_death": durability_at_death,
			"gold_at_death": 0
		})
		party.erase(member)
	if survivor == null:
		var instance_groups: Dictionary = {}
		for bag_instance_id in bag_instance_ids:
			var bag_instance: ItemInstance = item_instance(bag_instance_id)
			if bag_instance != null:
				if not instance_groups.has(bag_instance.item_id):
					instance_groups[bag_instance.item_id] = []
				instance_groups[bag_instance.item_id].append(bag_instance.to_dict())
		for key in carried_items:
			var item_id: String = str(key)
			var amount: int = int(carried_items[key])
			if amount <= 0:
				continue
			var entry: Dictionary = {"item_id": item_id, "quantity": amount}
			if instance_groups.has(item_id):
				entry["instances"] = instance_groups[item_id]
				if _is_shield(item_id):
					var remaining_durabilities: Array = []
					for record in instance_groups[item_id]:
						remaining_durabilities.append(int(record["durability"]))
					entry["durabilities"] = remaining_durabilities
			ground.append(entry)
		carried_items.clear()
		bag.fill("")
		_bag_quantities.fill(0)
		bag_instance_ids.fill("")
		_item_instances.clear()
		for member in casualties:
			member.shield_durabilities.clear()
	else:
		hero = survivor
		_apply_shield_layout(bag, _equipment_snapshot(survivor), bag_shields, survivor)
		for member in casualties:
			member.shield_durabilities.clear()
	if death_gold > 0:
		gold = 0
		ground.append({"item_id": "gold", "quantity": death_gold})
	_inventory_order = bag
	_bag_instance_ids = bag_instance_ids
	if survivor != null:
		_update_instance_shield_values(bag_shields, survivor)
	keys = int(carried_items.get("key", 0))
	potions = int(carried_items.get("potion", 0))
	_append_ground_loot(player_pos, ground)
	hero = survivor
	if not party.has(inventory_member):
		inventory_member = null
	_casualty_events.append_array(casualties)
	if _playthrough_category == PlaythroughCategory.ADVENTURE and survivor == null and expedition != null and expedition.stage == ExpeditionState.EXPLORATION:
		expedition._transition(ExpeditionState.RESULT)
	return casualties


func _ground_loot_take_count(entry: Dictionary) -> int:
	var item_id: String = str(entry.get("item_id", ""))
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	var quantity: int = int(entry.get("quantity", 0))
	if hero == null or item == null or quantity <= 0:
		return 0
	if item.category == ItemDefinition.Category.CURRENCY:
		return quantity
	if item.stackable:
		return mini(quantity, _stack_capacity(_inventory_order, _bag_quantities, item))
	return 1 if _inventory_order.has("") or not _free_equipment_slot(item, _equipment_snapshot(hero)).is_empty() else 0


func can_take_ground_loot(container_id: String, entry_index: int) -> bool:
	var container: Dictionary = _ground_by_id.get(container_id, {})
	if container.is_empty() or is_party_defeated():
		return false
	var cell := Vector2i(int(container["x"]), int(container["y"]))
	if absi(cell.x - player_pos.x) + absi(cell.y - player_pos.y) > 1:
		return false
	var loot: Array = container["loot"]
	return entry_index >= 0 and entry_index < loot.size() and _ground_loot_take_count(loot[entry_index]) > 0


func take_ground_loot(container_id: String, entry_index: int) -> int:
	if not can_take_ground_loot(container_id, entry_index):
		return 0
	var container: Dictionary = _ground_by_id.get(container_id, {})
	var loot: Array = container["loot"]
	var entry: Dictionary = loot[entry_index]
	var item_id: String = str(entry["item_id"])
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	var amount: int = _ground_loot_take_count(entry)
	if item.category == ItemDefinition.Category.CURRENCY:
		gold += amount
		_observe_adventure_wallet()
		AdventureRaidStatistics.add_gold(_active_raid_statistics(), amount)
	elif item.stackable:
		amount = _fill_stack_slots(_inventory_order, _bag_quantities, item, amount)
		_update_carried_count(item_id, amount)
	else:
		var bag: Array[String] = inventory_slot_ids()
		var equipped: Dictionary = _equipment_snapshot(hero)
		var shield_layout: Dictionary = _shield_layout(bag, equipped, hero) if _is_shield(item_id) else {}
		var restored: ItemInstance = null
		var saved_instances: Array = entry.get("instances", [])
		if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
			if saved_instances.is_empty():
				return 0
			restored = ItemInstance.from_dict(saved_instances.front())
			if restored == null or restored.item_id != item_id or _item_instances.has(restored.instance_id):
				return 0
		var location: String = _store_received_unit(item, restored, bag, equipped, shield_layout)
		if location.is_empty():
			return 0
		if restored != null:
			saved_instances.pop_front()
			_record_adventure_unique(restored)
		if _is_shield(item_id):
			var durabilities: Array = entry.get("durabilities", [])
			if not durabilities.is_empty():
				durabilities.pop_front()
		_inventory_order = bag
		carried_items[item_id] = int(carried_items.get(item_id, 0)) + amount
		_apply_equipment_snapshot(hero, equipped)
		if _is_shield(item_id):
			_apply_shield_layout(bag, equipped, shield_layout, hero)
			_update_instance_shield_values(shield_layout, hero)
		if location.begins_with("equipment:"):
			hero._recalculate_equipment_stats()
		keys = int(carried_items.get("key", 0))
		potions = int(carried_items.get("potion", 0))
	entry["quantity"] = int(entry["quantity"]) - amount
	if int(entry["quantity"]) <= 0:
		loot.remove_at(entry_index)
	if loot.is_empty():
		_remove_ground_container(container)
	return amount


func abandon_pending_encounter() -> void:
	if active_combat != null:
		record_adventure_combat(active_combat)
		_record_population_health(active_combat.battle_state)
	var state := monster_movement_state(encounter_monster_id)
	if state != null:
		state.target_cell = state.current_cell
		state.step_remaining = 0.0
		state.pause_remaining = -1.0
		if state.current_cell == player_pos and _encounter_arrival.is_empty() and _encounter_monster_origin != player_pos and contains(_encounter_monster_origin.x, _encounter_monster_origin.y):
			state.current_cell = _encounter_monster_origin
			state.target_cell = state.current_cell
	_encounter_arrival = {}
	_pending_arrival = {}
	_player_step_elapsed = 0.0
	active_combat = null
	encounter_monster_id = ""
	encounter_target = Vector2i(-1, -1)


func add_party_member(hero_id: String) -> bool:
	if _playthrough_category == PlaythroughCategory.ADVENTURE:
		return expedition != null and adventure_hire(expedition.revision, hero_id)
	return _append_party_member(hero_id)


func _append_party_member(hero_id: String) -> bool:
	if _party_rules.restricted:
		var ids: Array[String] = [hero_id]
		for member in party + fallen_heroes:
			ids.append(member.definition.hero_id)
		if not _party_rules.accepts_party(ids):
			return false
	if not HeroCatalog.has(hero_id):
		return false
	if party.size() >= MAX_PARTY_SIZE or (party.is_empty() and not fallen_heroes.is_empty()):
		return false
	var member := HeroState.new(HeroCatalog.get_hero(hero_id), _playthrough_category != PlaythroughCategory.ADVENTURE)
	var occupied_slots: Array[String] = PartyFormation.slots([])
	for current in party:
		if current.formation_slot >= 0 and current.formation_slot < occupied_slots.size():
			occupied_slots[current.formation_slot] = current.definition.hero_id
	member.formation_slot = PartyFormation.first_free(occupied_slots)
	party.append(member)
	_register_member_instances(member)
	if not member.equipped_weapon_id.is_empty():
		carried_items[member.equipped_weapon_id] = int(carried_items.get(member.equipped_weapon_id, 0)) + 1
	if hero == null:
		hero = member
	return true


func is_party_defeated() -> bool:
	for member in party:
		if member != null and member.health > 0:
			return false
	return true


func has_party_damage_events() -> bool:
	return not _party_damage_events.is_empty()


func take_party_damage_events() -> Array[Dictionary]:
	var result: Array[Dictionary] = _party_damage_events.duplicate(true)
	_party_damage_events.clear()
	return result


func _record_party_damage(member: HeroState, damage: int, source: String) -> void:
	if damage <= 0:
		return
	AdventureRaidStatistics.add_hero(_active_raid_statistics(), member, "damage_taken", damage)
	var index: int = party_members().find(member)
	_party_damage_events.append({"hero_index": index, "member": member, "damage": damage, "source": source})


func _living_party_members() -> Array[HeroState]:
	var living: Array[HeroState] = []
	for member in party:
		if member != null and member.health > 0:
			living.append(member)
	return living


func _door_opener(requested: HeroState = null) -> HeroState:
	var living: Array[HeroState] = _living_party_members()
	if requested != null and living.has(requested):
		return requested
	return living[0] if not living.is_empty() else null


func _capture_floor_state() -> Dictionary:
	if map_data == null:
		return {}
	var visited_cells: Array = revealed
	if debug_open_map and _revealed_before_debug_open_map.size() == map_data.height:
		visited_cells = _revealed_before_debug_open_map
	return {
		"map_id": map_data.map_id,
		"sliding_plates_shifted": map_data.sliding_plates_is_shifted(),
		"sliding_plates_trigger_id": map_data.sliding_plates_trigger_id(),
		"position": player_pos,
		"monster_movement": _capture_monster_states(),
		"population": _capture_population(),
		"generated_rewards": _capture_generated_rewards(),
		"generated_traps": _trap_layouts_by_floor.get(map_data.map_id, DungeonTrapSessionLayout.empty()).duplicate(true),
		"monster_tick": _monster_tick_accumulator,
		"ground_loot": _ground_loot_containers.duplicate(true),
		"exit_rewards": claimed_exit_rewards.duplicate(true),
		"removed": removed_entities.duplicate(true),
		"chests": opened_chests.duplicate(true),
		"energy_sources": _energy_sources.duplicate(true),
		"merchant_shop": _merchant_shop.duplicate(true),
		"traps": disarmed_traps.duplicate(true),
		"revealed_traps": revealed_traps.duplicate(true),
		"discovered_secret_doors": discovered_secret_doors.duplicate(true),
		"discharged_traps": discharged_traps.duplicate(true),
		"failed_trap_disarms": failed_trap_disarms.duplicate(true),
		"triggers": activated_triggers.duplicate(true),
		"messages": shown_messages.duplicate(true),
		"revealed": visited_cells.duplicate(true)
	}


func floor_state_snapshot(map_id: String = "") -> Dictionary:
	var selected_id: String = map_id
	if selected_id.is_empty() and map_data != null:
		selected_id = map_data.map_id
	if map_data != null and selected_id == map_data.map_id:
		return _capture_floor_state()
	var saved: Dictionary = _floor_states.get(selected_id, {})
	if saved.is_empty():
		return {}
	var snapshot: Dictionary = saved.duplicate(true)
	snapshot.erase("map")
	return snapshot


func visited_floor_snapshots() -> Dictionary:
	var snapshots: Dictionary = {}
	for map_id in _floor_states:
		snapshots[str(map_id)] = floor_state_snapshot(str(map_id))
	if map_data != null:
		snapshots[map_data.map_id] = _capture_floor_state()
	return snapshots


func party_state_snapshot() -> Dictionary:
	var instances: Array[Dictionary] = []
	for instance_id in _item_instances:
		instances.append((_item_instances[instance_id] as ItemInstance).to_dict())
	var active: Array[Dictionary] = []
	for member in party:
		active.append(member.to_snapshot())
	var fallen: Array[Dictionary] = []
	for member in fallen_heroes:
		fallen.append(member.to_snapshot())
	var locations: Array[Dictionary] = []
	for location in fallen_hero_locations:
		var index: int = fallen_heroes.find(location.get("hero"))
		if index < 0:
			return {}
		var cell: Vector2i = location.get("position", Vector2i(-1, -1))
		locations.append({
			"fallen_index": index,
			"map_id": str(location.get("map_id", "")),
			"x": cell.x,
			"y": cell.y,
			"equipment_at_death": location.get("equipment_at_death", {}).duplicate(true),
			"shield_durabilities_at_death": location.get("shield_durabilities_at_death", {}).duplicate(true),
			"gold_at_death": int(location.get("gold_at_death", 0))
		})
	return {
		"gold": gold,
		"active_heroes": active,
		"fallen_heroes": fallen,
		"fallen_locations": locations,
		"hero_index": party.find(hero),
		"inventory_member_index": party.find(inventory_member),
		"carried_items": carried_items.duplicate(true),
		"inventory_slots": inventory_slot_ids(),
		"bag_quantities": _bag_quantities.duplicate(),
		"item_instances": instances,
		"bag_instance_ids": _bag_instance_ids.duplicate(),
		"next_item_instance_number": _next_item_instance_number,
		"steps": steps,
		"loot_victories": loot_victories,
		"random_seed": str(trap_random.seed),
		"random_state": str(trap_random.state)
	}


func restore_party_state(snapshot: Dictionary, allow_combat_casualties: bool = false) -> bool:
	if not (snapshot.get("active_heroes") is Array) or not (snapshot.get("fallen_heroes") is Array):
		return false
	if not (snapshot.get("fallen_locations") is Array) or not (snapshot.get("carried_items") is Dictionary):
		return false
	if not (snapshot.get("inventory_slots") is Array):
		return false
	var active_data: Array = snapshot["active_heroes"]
	var fallen_data: Array = snapshot["fallen_heroes"]
	if active_data.size() > MAX_PARTY_SIZE or (active_data.is_empty() and fallen_data.is_empty() and _playthrough_category != PlaythroughCategory.ADVENTURE):
		return false
	var shared_gold: Variant = snapshot.get("gold", 0)
	if not ProgressSnapshotCodec._is_integer(shared_gold) or int(shared_gold) < 0:
		return false
	var restored_gold: int = int(shared_gold)
	var seen_member_ids := {}
	var seen_types := {}
	var restored_party: Array[HeroState] = []
	for active_snapshot in active_data:
		if not (active_snapshot is Dictionary):
			return false
		var active_member: HeroState = HeroState.from_snapshot(active_snapshot)
		if active_member == null or (active_member.health <= 0 and not allow_combat_casualties) or seen_member_ids.has(active_member.instance_id):
			return false
		if _playthrough_category == PlaythroughCategory.ADVENTURE and seen_types.has(active_member.definition.hero_id):
			return false
		seen_types[active_member.definition.hero_id] = true
		seen_member_ids[active_member.instance_id] = true
		if snapshot.has("gold"):
			if int(active_snapshot.get("gold", 0)) != 0:
				return false
		else:
			var legacy_gold: int = int(active_snapshot.get("gold", 0))
			if legacy_gold > 9223372036854775807 - restored_gold:
				return false
			restored_gold += legacy_gold
		restored_party.append(active_member)
	var restored_fallen: Array[HeroState] = []
	for fallen_snapshot in fallen_data:
		if not (fallen_snapshot is Dictionary):
			return false
		var fallen_member: HeroState = HeroState.from_snapshot(fallen_snapshot)
		if fallen_member == null or fallen_member.health != 0 or int(fallen_snapshot.get("gold", 0)) != 0 or not fallen_member.equipped_instance_ids.is_empty() or seen_member_ids.has(fallen_member.instance_id):
			return false
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			if not _member_equipment_id(fallen_member, slot_id).is_empty():
				return false
		seen_member_ids[fallen_member.instance_id] = true
		restored_fallen.append(fallen_member)
	if _party_rules.restricted:
		var ids: Array[String] = []
		for member in restored_party + restored_fallen:
			ids.append(member.definition.hero_id)
		if not _party_rules.accepts_party(ids):
			return false
	var hero_index: int = int(snapshot.get("hero_index", -2))
	var inventory_index: int = int(snapshot.get("inventory_member_index", -2))
	if restored_party.is_empty():
		if hero_index != -1:
			return false
	elif hero_index < 0 or hero_index >= restored_party.size():
		return false
	if inventory_index < -1 or inventory_index >= restored_party.size():
		return false
	var locations_data: Array = snapshot["fallen_locations"]
	if locations_data.size() != restored_fallen.size():
		return false
	var restored_locations: Array[Dictionary] = []
	var seen_fallen: Dictionary = {}
	for location in locations_data:
		if not (location is Dictionary):
			return false
		var index: int = int(location.get("fallen_index", -1))
		if index < 0 or index >= restored_fallen.size() or seen_fallen.has(index):
			return false
		if str(location.get("map_id", "")).is_empty():
			return false
		if not (location.get("equipment_at_death") is Dictionary) or not (location.get("shield_durabilities_at_death") is Dictionary):
			return false
		seen_fallen[index] = true
		restored_locations.append({
			"hero": restored_fallen[index],
			"map_id": str(location["map_id"]),
			"position": Vector2i(int(location.get("x", -1)), int(location.get("y", -1))),
			"equipment_at_death": location["equipment_at_death"].duplicate(true),
			"shield_durabilities_at_death": location["shield_durabilities_at_death"].duplicate(true),
			"gold_at_death": int(location.get("gold_at_death", 0))
		})
	var new_carried: Dictionary = snapshot["carried_items"].duplicate(true)
	var new_slots: Array = snapshot["inventory_slots"].duplicate()
	var saved_quantities: Variant = snapshot.get("bag_quantities", [])
	if snapshot.has("bag_quantities") and (not (saved_quantities is Array) or saved_quantities.size() != INVENTORY_SLOT_COUNT):
		return false
	if saved_quantities is Array:
		saved_quantities = saved_quantities.duplicate()
	var saved_bag_instance_ids: Array = []
	if snapshot.has("bag_instance_ids"):
		if not (snapshot["bag_instance_ids"] is Array):
			return false
		saved_bag_instance_ids = snapshot["bag_instance_ids"].duplicate()
	if new_slots.size() != INVENTORY_SLOT_COUNT:
		return false
	for member in restored_party:
		for slot_id in ["main_hand", "off_hand"]:
			var former_item_id: String = _member_equipment_id(member, slot_id)
			if former_item_id.is_empty():
				if not str(member.equipped_instance_ids.get(slot_id, "")).is_empty():
					return false
				continue
			var free_index: int = new_slots.find("")
			if free_index < 0:
				return false
			new_slots[free_index] = former_item_id
			if saved_quantities.size() == INVENTORY_SLOT_COUNT:
				saved_quantities[free_index] = 1
			if saved_bag_instance_ids.size() == INVENTORY_SLOT_COUNT:
				saved_bag_instance_ids[free_index] = str(member.equipped_instance_ids.get(slot_id, ""))
			member.equipped_instance_ids.erase(slot_id)
			if slot_id == "main_hand":
				member.equipped_weapon_id = ""
			else:
				member.equipped_shield_id = ""
	if not _valid_snapshot_inventory(new_carried, new_slots, restored_party, saved_quantities):
		return false
	if not (snapshot.get("steps") is int) and not (snapshot.get("steps") is float):
		return false
	var restored_steps: int = int(snapshot["steps"])
	if restored_steps < 0 or float(snapshot["steps"]) != float(restored_steps):
		return false
	var restored_victories: Variant = snapshot.get("loot_victories", 0)
	if not ProgressSnapshotCodec._is_integer(restored_victories) or int(restored_victories) < 0:
		return false
	var seed_text: String = str(snapshot.get("random_seed", ""))
	var state_text: String = str(snapshot.get("random_state", ""))
	if not seed_text.is_valid_int() or not state_text.is_valid_int():
		return false
	var restored_slots: Array[String] = []
	for item_id in new_slots:
		restored_slots.append(str(item_id))
	var restored_instances: Dictionary = {}
	var restored_bag_instances: Array[String] = []
	var restored_serial: int = 0
	if snapshot.has("item_instances") or snapshot.has("bag_instance_ids") or snapshot.has("next_item_instance_number"):
		if not (snapshot.get("item_instances") is Array) or not (snapshot.get("bag_instance_ids") is Array):
			return false
		if not ProgressSnapshotCodec._is_integer(snapshot.get("next_item_instance_number")) or int(snapshot["next_item_instance_number"]) < 0:
			return false
		restored_serial = int(snapshot["next_item_instance_number"])
		for raw_instance in snapshot["item_instances"]:
			var instance: ItemInstance = ItemInstance.from_dict(raw_instance)
			if instance == null or restored_instances.has(instance.instance_id):
				return false
			var number_text: String = instance.instance_id.trim_prefix("item_")
			if not instance.instance_id.begins_with("item_") or not number_text.is_valid_int() or int(number_text) < 1 or int(number_text) > restored_serial:
				return false
			restored_instances[instance.instance_id] = instance
		if saved_bag_instance_ids.size() != INVENTORY_SLOT_COUNT:
			return false
		var assigned: Dictionary = {}
		for i in range(INVENTORY_SLOT_COUNT):
			var bag_binding_id: Variant = saved_bag_instance_ids[i]
			if typeof(bag_binding_id) != TYPE_STRING:
				return false
			restored_bag_instances.append(bag_binding_id)
			var bag_item_type_id: String = str(new_slots[i])
			var definition: ItemDefinition = ItemCatalog.get_item(bag_item_type_id)
			var must_have: bool = definition != null and definition.category == ItemDefinition.Category.EQUIPMENT and not definition.stackable
			if must_have != (not bag_binding_id.is_empty()):
				return false
			if must_have:
				if not restored_instances.has(bag_binding_id) or (restored_instances[bag_binding_id] as ItemInstance).item_id != bag_item_type_id or assigned.has(bag_binding_id):
					return false
				assigned[bag_binding_id] = true
		for member in restored_party:
			for slot_id in EquipmentSlotRules.SLOT_IDS:
				var item_id: String = _member_equipment_id(member, slot_id)
				var instance_id: String = str(member.equipped_instance_ids.get(slot_id, ""))
				if item_id.is_empty() != instance_id.is_empty():
					return false
				if not instance_id.is_empty():
					if not restored_instances.has(instance_id) or (restored_instances[instance_id] as ItemInstance).item_id != item_id or assigned.has(instance_id):
						return false
					assigned[instance_id] = true
		if assigned.size() != restored_instances.size():
			return false
	for member in restored_party:
		member.item_instances = restored_instances
		if member.health > member.effective_max_health():
			return false
		if member.max_health != member.definition.max_health:
			var previous_limit: int = member.effective_max_health()
			member.max_health = member.definition.max_health
			var current_limit: int = member.effective_max_health()
			member.health = clampi(roundi(float(member.health) * current_limit / previous_limit), 0 if allow_combat_casualties else 1, current_limit)
		member._recalculate_equipment_stats()
	for member in restored_fallen:
		member.max_health = member.definition.max_health
	var restored_quantities: Array[int] = []
	var legacy_overflow: Array[Dictionary] = []
	if snapshot.has("bag_quantities"):
		for quantity in saved_quantities:
			restored_quantities.append(int(quantity))
	else:
		restored_quantities.resize(INVENTORY_SLOT_COUNT)
		restored_quantities.fill(0)
		var remainder: Dictionary = {}
		for index in range(restored_slots.size()):
			var item_id: String = restored_slots[index]
			if item_id.is_empty():
				continue
			var item: ItemDefinition = ItemCatalog.get_item(item_id)
			var quantity: int = int(new_carried[item_id]) if item.stackable else 1
			restored_quantities[index] = mini(quantity, item.stack_limit())
			if quantity > restored_quantities[index]:
				remainder[item_id] = quantity - restored_quantities[index]
		new_carried = new_carried.duplicate(true)
		for item_id in remainder:
			var quantity: int = int(remainder[item_id])
			var added: int = _fill_stack_slots(restored_slots, restored_quantities, ItemCatalog.get_item(item_id), quantity)
			if added < quantity:
				var overflow: int = quantity - added
				if map_data == null or not map_data.contains(player_pos.x, player_pos.y) or map_data.get_terrain(player_pos.x, player_pos.y) != "floor":
					return false
				legacy_overflow.append({"item_id": item_id, "quantity": overflow})
				new_carried[item_id] = int(new_carried[item_id]) - overflow
	gold = restored_gold
	party = restored_party
	fallen_heroes = restored_fallen
	fallen_hero_locations = restored_locations
	hero = restored_party[hero_index] if hero_index >= 0 else null
	inventory_member = restored_party[inventory_index] if inventory_index >= 0 else null
	carried_items = {}
	for item_id in new_carried:
		carried_items[item_id] = int(new_carried[item_id])
	_inventory_order = restored_slots
	_bag_quantities = restored_quantities
	_item_instances = restored_instances
	_bag_instance_ids = restored_bag_instances
	_next_item_instance_number = restored_serial
	if not snapshot.has("item_instances"):
		_restore_legacy_item_instances()
	elif hero != null:
		_update_instance_shield_values(_shield_layout(_inventory_order, _equipment_snapshot(hero), hero), hero)
		for member in party:
			member.sync_equipped_shield_instance()
	steps = restored_steps
	loot_victories = int(restored_victories)
	keys = int(carried_items.get("key", 0))
	potions = int(carried_items.get("potion", 0))
	trap_random.seed = seed_text.to_int()
	trap_random.state = state_text.to_int()
	_casualty_events.clear()
	_party_damage_events.clear()
	_append_ground_loot(player_pos, legacy_overflow)
	return true


func _valid_snapshot_inventory(counts: Dictionary, bag: Array, members: Array[HeroState], quantities: Array = []) -> bool:
	var seen: Dictionary = {}
	for count_item_id in counts:
		if typeof(count_item_id) != TYPE_STRING or ItemCatalog.get_item(str(count_item_id)) == null:
			return false
		if typeof(counts[count_item_id]) not in [TYPE_INT, TYPE_FLOAT] or int(counts[count_item_id]) < 0 or float(counts[count_item_id]) != float(int(counts[count_item_id])):
			return false
	for index in range(bag.size()):
		var bag_entry: Variant = bag[index]
		if not quantities.is_empty() and not ProgressSnapshotCodec._is_integer(quantities[index]):
			return false
		if typeof(bag_entry) != TYPE_STRING:
			return false
		var bag_item_id: String = str(bag_entry)
		if bag_item_id.is_empty():
			if not quantities.is_empty() and int(quantities[index]) != 0:
				return false
			continue
		var item: ItemDefinition = ItemCatalog.get_item(bag_item_id)
		if item == null or int(counts.get(bag_item_id, 0)) <= 0:
			return false
		var amount: int = 1
		if quantities.is_empty():
			if item.stackable and seen.has(bag_item_id):
				return false
			amount = int(counts[bag_item_id]) if item.stackable else 1
		else:
			amount = int(quantities[index])
			if amount <= 0 or amount > item.stack_limit():
				return false
		seen[bag_item_id] = int(seen.get(bag_item_id, 0)) + amount
	for member in members:
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var equipped_item_id: String = _member_equipment_id(member, slot_id)
			if equipped_item_id.is_empty():
				continue
			if not EquipmentSlotRules.accepts(slot_id, ItemCatalog.get_item(equipped_item_id)):
				return false
			seen[equipped_item_id] = int(seen.get(equipped_item_id, 0)) + 1
	for seen_item_id in seen:
		if not counts.has(seen_item_id):
			return false
	for total_item_id in counts:
		if int(seen.get(total_item_id, 0)) != int(counts[total_item_id]):
			return false
	return true


func enter_map(next_map: DungeonMap, cancellation: GenerationCancellation = null) -> bool:
	if _playthrough_category == PlaythroughCategory.ADVENTURE or next_map == null or not is_map_in_campaign(next_map.map_id):
		return false
	return _enter_map(next_map, cancellation)


func _enter_map(next_map: DungeonMap, cancellation: GenerationCancellation = null, prepared_override: Dictionary = {}) -> bool:
	if GenerationCancellation.requested(cancellation):
		return false
	if merchant_shop_open or has_pending_encounter() or pending_interaction != null or is_party_defeated() or next_map == null or next_map.map_id.is_empty():
		return false
	var source_exit: Dictionary = current_exit()
	var source_id: String = map_data.map_id if map_data != null else ""
	var source_kind: String = str(source_exit.get("type", ""))
	var saved: Dictionary = _floor_states.get(next_map.map_id, {})
	var destination: DungeonMap = saved.get("map", next_map)
	if _playthrough_category == PlaythroughCategory.ADVENTURE and (prepared_override.is_empty() or map_data != null):
		return false
	if not prepared_override.is_empty():
		destination = prepared_override.get("map") as DungeonMap
		if destination == null or destination.map_id != next_map.map_id or map_data != null or not saved.is_empty():
			return false
	elif map_data != null and map_data.map_id == next_map.map_id:
		saved = _capture_floor_state()
		destination = map_data
	elif saved.is_empty():
		if is_editor_test and not next_map.has_sliding_plates_trigger():
			destination = DungeonMap.from_dict(next_map.to_dict().duplicate(true))
		else:
			destination = next_map.copy_for_play()
		if destination == null:
			return false
	var arrival: Vector2i = destination.find_entity_position("player_spawn")
	if source_kind == "stairs_up":
		arrival = _return_arrival_cell(destination)
		if arrival.x < 0:
			return false
	elif not DungeonMap.valid_arrival_cell(destination, arrival):
		return false
	if is_completed and source_kind in ["stairs_down", "stairs_up", "portal"] and DungeonMap.exit_target_id(source_exit) != next_map.map_id:
		return false
	var depth := _stairs_history.size() + int(source_kind == "stairs_down")
	var report := _new_generation_report(destination, arrival, depth) if is_editor_test and saved.is_empty() and not _generation_reports_by_floor.has(destination.map_id) else {}
	var prepared := _prepare_floor_content(destination, arrival, cancellation, depth, not saved.is_empty(), null, report) if prepared_override.is_empty() else prepared_override
	if prepared.is_empty() or GenerationCancellation.requested(cancellation):
		return false
	destination = prepared.map
	_store_floor_content(prepared, report)
	if map_data != null:
		var current: Dictionary = _capture_floor_state()
		current["map"] = map_data
		_floor_states[map_data.map_id] = current
	if source_kind == "stairs_down" and DungeonMap.exit_target_id(source_exit) == next_map.map_id:
		_stairs_history.append({
			"from": source_id,
			"to": next_map.map_id,
			"from_cell": [player_pos.x, player_pos.y],
			"from_exit_id": str(source_exit.get("id", ""))
		})
	elif source_kind == "stairs_up" and not _stairs_history.is_empty():
		_stairs_history.pop_back()
	_pending_return_exit.clear()
	pending_interaction = null
	map_data = destination
	_reward_progression = null
	_floor_states.erase(destination.map_id)
	_ground_loot_containers.clear()
	_ground_by_cell.clear()
	_ground_by_id.clear()
	for container in saved.get("ground_loot", []):
		_add_ground_container(container.duplicate(true))
	claimed_exit_rewards = saved.get("exit_rewards", {}).duplicate(true)
	player_pos = arrival
	removed_entities = saved.get("removed", {}).duplicate(true)
	opened_chests = saved.get("chests", {}).duplicate(true)
	_energy_sources = saved.get("energy_sources", {}).duplicate(true)
	_merchant_shop = saved.get("merchant_shop", {}).duplicate(true)
	merchant_shop_open = false
	disarmed_traps = saved.get("traps", {}).duplicate(true)
	revealed_traps = saved.get("revealed_traps", {}).duplicate(true)
	discovered_secret_doors = saved.get("discovered_secret_doors", {}).duplicate(true)
	discharged_traps = saved.get("discharged_traps", {}).duplicate(true)
	failed_trap_disarms = saved.get("failed_trap_disarms", {}).duplicate(true)
	last_move_detected_trap = false
	_trap_result_messages.clear()
	_trap_visual_events.clear()
	_terrain_changes.clear()
	activated_triggers = saved.get("triggers", {}).duplicate(true)
	shown_messages = saved.get("messages", {}).duplicate(true)
	encounter_monster_id = ""
	encounter_target = Vector2i(-1, -1)
	_pending_arrival = {}
	_encounter_arrival = {}
	_player_step_elapsed = 0.0
	_monster_tick_accumulator = float(saved.get("monster_tick", 0.0))
	_restore_monster_states(saved.get("monster_movement", {}))
	is_completed = false
	last_event_message = ""
	_message_events.clear()
	_trigger_events.clear()
	_party_damage_events.clear()
	_casualty_events.clear()
	_init_masks()
	if saved.has("revealed"):
		revealed = saved["revealed"].duplicate(true)
	else:
		_collect_pickups_at(player_pos)
		_activate_triggers_at(player_pos)
		_activate_message_at(player_pos, "enter")
	_refresh_visibility()
	return true


func has_stairs_up() -> bool:
	return map_data != null and not _stairs_history.is_empty() and str(_stairs_history.back().get("to", "")) == map_data.map_id


static func _history_origin(record: Dictionary, fallback: Vector2i) -> Vector2i:
	if not record.has("from_cell"):
		return fallback
	var coords: Variant = record["from_cell"]
	if not (coords is Array) or coords.size() != 2:
		return Vector2i(-1, -1)
	if not ProgressSnapshotCodec._is_integer(coords[0]) or not ProgressSnapshotCodec._is_integer(coords[1]):
		return Vector2i(-1, -1)
	return Vector2i(int(coords[0]), int(coords[1]))


static func _matching_return_stair(map_ref: DungeonMap, cell: Vector2i, exit_id: String, target_id: String) -> bool:
	if map_ref == null or not map_ref.contains(cell.x, cell.y):
		return false
	for entity in map_ref.entities_at(cell.x, cell.y):
		if str(entity.get("type", "")) != "stairs_down":
			continue
		if not exit_id.is_empty() and str(entity.get("id", "")) != exit_id:
			continue
		if DungeonMap.exit_target_id(entity) == target_id:
			return true
	return false


static func _return_cell_is_open(map_ref: DungeonMap, cell: Vector2i, removed: Dictionary) -> bool:
	if map_ref == null or map_ref.get_terrain(cell.x, cell.y) != "floor":
		return false
	for entity in map_ref.entities_at(cell.x, cell.y):
		if str(entity.get("type", "")) in ["door", "monster"] and not removed.has(str(entity.get("id", ""))):
			return false
	return true


func _return_arrival_cell(destination: DungeonMap) -> Vector2i:
	var invalid := Vector2i(-1, -1)
	if not has_stairs_up() or destination == null or _stairs_history.is_empty():
		return invalid
	var record: Dictionary = _stairs_history.back()
	if str(record.get("from", "")) != destination.map_id:
		return invalid
	var previous: Dictionary = _floor_states.get(destination.map_id, {})
	var old_position: Vector2i = previous.get("position", invalid)
	var cell: Vector2i = _history_origin(record, old_position)
	if not _matching_return_stair(destination, cell, str(record.get("from_exit_id", "")), map_data.map_id):
		return invalid
	if not _return_cell_is_open(destination, cell, previous.get("removed", {})):
		return invalid
	return cell


func known_map(map_id: String) -> DungeonMap:
	if map_data != null and map_data.map_id == map_id:
		return map_data
	var state: Dictionary = _floor_states.get(map_id, {})
	return state.get("map") as DungeonMap


func current_exit() -> Dictionary:
	if not _pending_return_exit.is_empty():
		return _pending_return_exit.duplicate(true)
	if not is_completed or map_data == null:
		return {}
	var stairs: Dictionary = _find_active_entity(player_pos, "stairs_down")
	if not stairs.is_empty():
		return stairs
	return _find_active_entity(player_pos, "portal")


func next_map_id() -> String:
	return DungeonMap.exit_target_id(current_exit())


func next_arrival_cell(destination: DungeonMap) -> Vector2i:
	if str(current_exit().get("type", "")) == "stairs_up":
		return _return_arrival_cell(destination)
	return DungeonMap.exit_target_cell(current_exit(), destination)


func can_enter_next_map(destination: DungeonMap) -> bool:
	if destination == null or destination.map_id != next_map_id() or not is_map_in_campaign(destination.map_id):
		return false
	var visited: DungeonMap = known_map(destination.map_id)
	if visited != null:
		destination = visited
	var arrival: Vector2i = next_arrival_cell(destination)
	if str(current_exit().get("type", "")) == "stairs_up":
		return arrival.x >= 0
	return DungeonMap.valid_arrival_cell(destination, arrival)


func cancel_exit_transition() -> void:
	if _playthrough_category == PlaythroughCategory.ADVENTURE and (expedition == null or expedition.stage != ExpeditionState.EXPLORATION):
		return
	is_completed = false
	_pending_return_exit.clear()


func _init_masks() -> void:
	_secret_region_key.clear()
	_secret_regions.clear()
	_secret_discovered_this_action = false
	_visible_bounds = Rect2i()
	_debug_visibility_applied = false
	_revealed_before_debug_open_map.clear()
	revealed.clear()
	visible.clear()
	for y in range(map_data.height):
		var revealed_row: Array = []
		var visible_row: Array = []
		for x in range(map_data.width):
			revealed_row.append(false)
			visible_row.append(false)
		revealed.append(revealed_row)
		visible.append(visible_row)


func contains(x: int, y: int) -> bool:
	return map_data != null and map_data.contains(x, y)


func is_revealed(x: int, y: int) -> bool:
	return contains(x, y) and bool(revealed[y][x])


func is_visible(x: int, y: int) -> bool:
	return contains(x, y) and bool(visible[y][x])


func is_entity_removed(entity: Dictionary) -> bool:
	return removed_entities.has(str(entity.get("id", "")))


static func _floor_generation_seed(run_seed: int, floor_id: String, domain: String = "") -> int:
	var input := "%d:%s" % [run_seed, floor_id]
	if not domain.is_empty():
		input += ":" + domain
	return input.sha256_text().left(15).hex_to_int()


static func _empty_population(floor_map: DungeonMap) -> Dictionary:
	var reserved_ids := {}
	for entity in floor_map.entities:
		reserved_ids[str(entity["id"])] = true
	return {"initialized": true, "instances": {}, "health": {}, "defeated_cells": {}, "cells": {}, "reserved_ids": reserved_ids, "next_serial": 0}


func _prepare_floor_content(destination: DungeonMap, arrival: Vector2i, cancellation: GenerationCancellation, depth: int, visited: bool, seed_override: Variant = null, report: Dictionary = {}, boss_id: String = "", boss_seed_override: Variant = null) -> Dictionary:
	var population: Dictionary = _population_instances_by_floor.get(destination.map_id, {})
	if population.is_empty():
		population = _prepare_floor_population(destination, arrival, cancellation, seed_override, report) if not visited else _empty_population(destination)
	if population.is_empty() or GenerationCancellation.requested(cancellation):
		return {}
	var boss_seed := _floor_generation_seed(_population_run_seed, destination.map_id, "boss") if boss_seed_override == null else int(boss_seed_override)
	if not boss_id.is_empty() and not AdventureBossEncounter.add(population, destination, boss_id, boss_seed):
		return {}
	var rewards: Dictionary = _reward_instances_by_floor.get(destination.map_id, {})
	if rewards.is_empty():
		rewards = _prepare_floor_rewards(DungeonFloorGenerationSnapshot.create(destination, population), arrival, cancellation, depth, report) if not visited else _empty_generated_rewards()
	if rewards.is_empty() or GenerationCancellation.requested(cancellation):
		return {}
	var traps: Dictionary = _trap_layouts_by_floor.get(destination.map_id, {})
	if traps.is_empty():
		traps = _prepare_floor_traps(DungeonFloorGenerationSnapshot.create(destination, population, rewards), arrival, cancellation, depth, report) if not visited else DungeonTrapSessionLayout.empty()
		if traps.is_empty() or GenerationCancellation.requested(cancellation):
			return {}
		destination = DungeonTrapSessionLayout.materialize(destination, traps)
		if destination == null or GenerationCancellation.requested(cancellation):
			return {}
	return {"map": destination, "population": population, "rewards": rewards, "traps": traps}


func _store_floor_content(prepared: Dictionary, report: Dictionary) -> void:
	var floor_id: String = prepared.map.map_id
	_trap_layouts_by_floor[floor_id] = prepared.traps
	_population_instances_by_floor[floor_id] = prepared.population
	_reward_instances_by_floor[floor_id] = prepared.rewards
	if not report.is_empty():
		_generation_reports_by_floor[floor_id] = report


func _prepare_floor_population(floor_map: DungeonMap, arrival: Vector2i, cancellation: GenerationCancellation, seed_override: Variant = null, report: Dictionary = {}) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return {}
	var population := _empty_population(floor_map)
	var configuration := floor_map.random_population_configuration()
	var stage := _generation_stage(report, "monsters", DungeonPopulationService.ALGORITHM_VERSION, configuration.parameters.to_dict() if configuration.parameters != null else {})
	if not configuration.enabled:
		return population
	var floor_seed := _floor_generation_seed(_population_run_seed, floor_map.map_id) if seed_override == null else int(seed_override)
	var initial_keys := {}
	for key_id in LockCatalog.LOCK_IDS:
		if carried_items.has(key_id):
			initial_keys[key_id] = carried_items[key_id]
	var result := DungeonPopulationService.generate(floor_map, configuration.parameters, floor_seed, false, [arrival], [], initial_keys, cancellation)
	if GenerationCancellation.requested(cancellation):
		return {}
	population["seed"] = str(floor_seed)
	population["algorithm_version"] = DungeonPopulationService.ALGORITHM_VERSION
	if not stage.is_empty():
		_record_generation_result(stage, floor_seed, result)
		if result.ok:
			for key in ["planned_count", "placed_count", "retained_count"]:
				stage[key] = result.draft[key]
	if not result["ok"]:
		push_warning("Population generation failed for %s: %s" % [floor_map.map_id, result["error"]])
		return {}
	for encounter: Dictionary in result["draft"]["encounters"]:
		if GenerationCancellation.requested(cancellation):
			return {}
		var entity := _population_entity(encounter["id"], encounter["party"], encounter["cell"])
		_add_population_entity(population, entity)
	return population


static func _empty_generated_rewards() -> Dictionary:
	return {"initialized": true, "instances": {}, "cells": {}}


func _prepare_floor_rewards(floor_map: DungeonMap, arrival: Vector2i, cancellation: GenerationCancellation, depth: int, report: Dictionary = {}) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return {}
	var state := _empty_generated_rewards()
	var raw: Variant = floor_map.metadata.get(DungeonTreasureConfiguration.METADATA_KEY)
	var stage := _generation_stage(report, "rewards", DungeonRewardService.ALGORITHM_VERSION, raw if raw is Dictionary else {})
	if not raw is Dictionary or raw.get("enabled") != true:
		return state
	var configuration := floor_map.random_treasure_configuration()
	if not configuration.enabled:
		return state
	var seed_value := _floor_generation_seed(_population_run_seed, floor_map.map_id, "rewards")
	var population_configuration := floor_map.random_population_configuration()
	var difficulty_id: String = population_configuration.parameters.to_dict().profile_id if population_configuration.parameters != null else DungeonPopulationCatalog.DEFAULT_PROFILE_ID
	var floor_depth := _generation_depth(floor_map, depth)
	var result := DungeonRewardService.generate(floor_map, configuration.parameters, seed_value, false, difficulty_id, configuration.distribution_id, self, _generation_forecast_profile, [arrival], [], cancellation, {"floor_depth": floor_depth, "victories": loot_victories, "reward_supply": _generation_reward_supply}, configuration.source_ids)
	if GenerationCancellation.requested(cancellation):
		return {}
	state["seed"] = str(seed_value)
	state["algorithm_version"] = DungeonRewardService.ALGORITHM_VERSION
	if not stage.is_empty():
		_record_generation_result(stage, seed_value, result)
		if result.ok:
			stage["details"] = result.draft.diagnostics.duplicate(true)
			stage["placed_count"] = result.draft.diagnostics.placed_count
	if not result.ok:
		push_warning("Reward generation failed for %s: %s" % [floor_map.map_id, result.error])
		return {}
	for placement: Dictionary in result.draft.placements:
		if GenerationCancellation.requested(cancellation):
			return {}
		var entity := DungeonRewardPayload.placement_entity(placement, DungeonRewardSourceOrigin.SESSION)
		state.instances[entity.id] = entity
		state.cells[placement.cell] = entity.id
	return state


func _prepare_floor_traps(floor_map: DungeonMap, arrival: Vector2i, cancellation: GenerationCancellation, depth: int, report: Dictionary = {}) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return {}
	var raw: Variant = floor_map.metadata.get(DungeonTrapConfiguration.METADATA_KEY)
	var stage := _generation_stage(report, "traps", DungeonTrapSessionLayout.ALGORITHM_VERSION, raw if raw is Dictionary else {})
	if not raw is Dictionary or raw.get("enabled") != true:
		return DungeonTrapSessionLayout.empty()
	var configuration := floor_map.random_trap_configuration()
	if not configuration.enabled or not configuration.parameters.to_dict().settings.enabled:
		return DungeonTrapSessionLayout.empty()
	var seed_value := _floor_generation_seed(_population_run_seed, floor_map.map_id, "traps")
	var context := copy_for_forecast()
	if context == null:
		return {}
	var floor_depth := _generation_depth(floor_map, depth)
	context.map_data.metadata["loot_depth"] = floor_depth
	var service: GDScript = load("res://scripts/dungeon_trap_generation_service.gd")
	var entries: Array[Vector2i] = [arrival]
	var reserved: Array[Vector2i] = []
	var result: Dictionary = service.generate(floor_map, configuration.parameters, seed_value, context, _generation_forecast_profile, entries, reserved, cancellation, false, not stage.is_empty())
	if GenerationCancellation.requested(cancellation):
		return {}
	if not stage.is_empty():
		_record_generation_result(stage, seed_value, result)
	if not result.ok:
		push_warning("Trap generation failed for %s: %s" % [floor_map.map_id, result.error])
		return {}
	var layout := DungeonTrapSessionLayout.from_draft(result.draft, seed_value)
	if not stage.is_empty():
		for key in ["planned_count", "placed_count", "pattern_counts", "type_counts", "area_counts", "guards", "budget", "stop_reason"]:
			stage[key] = result.draft[key]
		stage["combined_cost"] = float(result.draft.budget.combat_cost) + float(result.draft.budget.trap_cost)
		stage["details"] = result.diagnostics
		stage["layout"] = layout.duplicate(true)
	return layout


static func _generation_depth(floor_map: DungeonMap, depth: int) -> int:
	var configured: Variant = floor_map.metadata.get("loot_depth", depth)
	return maxi(int(configured), 0) if configured is int or configured is float else maxi(depth, 0)


func _new_generation_report(floor_map: DungeonMap, arrival: Vector2i, depth: int) -> Dictionary:
	var party_context := party_state_snapshot()
	party_context.erase("random_seed")
	party_context.erase("random_state")
	for field in ["active_heroes", "fallen_heroes"]:
		for member: Dictionary in party_context[field]:
			member.erase("instance_id")
	return {"map_id": floor_map.map_id, "map_fingerprint": DungeonRewardService.snapshot_fingerprint(floor_map),
		"run_seed": str(_population_run_seed), "entry": [arrival.x, arrival.y], "depth": depth, "loot_depth": _generation_depth(floor_map, depth),
		"party": party_context, "stages": {}}


static func _generation_stage(report: Dictionary, stage_id: String, version: int, settings: Dictionary) -> Dictionary:
	if report.is_empty():
		return {}
	var stage := {"status": "disabled", "algorithm_version": version, "settings": settings.duplicate(true), "placed_count": 0}
	report.stages[stage_id] = stage
	return stage


static func _record_generation_result(stage: Dictionary, seed_value: int, result: Dictionary) -> void:
	stage["seed"] = str(seed_value)
	stage["status"] = "ok" if result.ok else "failed"
	if not result.ok:
		stage["error"] = result.get("error", "unknown")


func generation_report(floor_id: String) -> Dictionary:
	if not is_editor_test:
		return {}
	return _generation_reports_by_floor.get(floor_id, {}).duplicate(true)


func generated_trap_layout(floor_id: String) -> Dictionary:
	return _trap_layouts_by_floor.get(floor_id, {}).duplicate(true)


func generated_reward_instances(floor_id: String) -> Dictionary:
	return _reward_instances_by_floor.get(floor_id, {}).get("instances", {}).duplicate(true)


func _capture_generated_rewards() -> Dictionary:
	var state: Dictionary = _reward_instances_by_floor.get(map_data.map_id, _empty_generated_rewards())
	var result := state.duplicate(true)
	result.erase("cells")
	return result


static func _restore_generated_rewards(snapshot: Dictionary) -> Dictionary:
	var state := snapshot.duplicate(true)
	state["cells"] = {}
	for entity: Dictionary in state.instances.values():
		state.cells[Vector2i(int(entity.x), int(entity.y))] = entity.id
	return state


static func _population_entity(id: String, party_ids: Array[String], cell: Vector2i) -> Dictionary:
	return {"id": id, "type": "monster", "x": cell.x, "y": cell.y,
		"properties": DungeonMap.monster_spawn_properties(party_ids, MonsterPopulationOrigin.SESSION)}


static func _add_population_entity(population: Dictionary, entity: Dictionary) -> void:
	var id: String = entity["id"]
	var cell := Vector2i(int(entity["x"]), int(entity["y"]))
	population["instances"][id] = entity
	population["cells"][cell] = id
	population["reserved_ids"][id] = true


func _stage_population_monster(party_ids: Array[String], cell: Vector2i) -> Dictionary:
	if map_data == null or not DungeonMap.valid_monster_party(party_ids):
		return {}
	if not map_data.contains(cell.x, cell.y) or map_data.get_terrain(cell.x, cell.y) != "floor" or not map_data.entities_at(cell.x, cell.y).is_empty() or map_data.sliding_plates_reserves(cell):
		return {}
	var floor: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
	if floor.is_empty():
		floor = _empty_population(map_data)
	if floor["cells"].has(cell) or _reward_instances_by_floor.get(map_data.map_id, {}).get("cells", {}).has(cell) or not _monster_cell_available(cell, "", false):
		return {}
	var serial: int = floor["next_serial"]
	var entity_id := "population_session_%d" % serial
	while floor["reserved_ids"].has(entity_id):
		serial += 1
		entity_id = "population_session_%d" % serial
	var entity := _population_entity(entity_id, party_ids, cell)
	_add_population_entity(floor, entity)
	floor["next_serial"] = serial + 1
	_population_instances_by_floor[map_data.map_id] = floor
	_reward_progression = null
	_register_monster_state(entity)
	monster_map_presentation_changed.emit()
	return entity.duplicate(true)


func population_instances(floor_id: String) -> Dictionary:
	var floor: Dictionary = _population_instances_by_floor.get(floor_id, {})
	return floor.get("instances", {}).duplicate(true)


func monster_map_representative(entity: Dictionary) -> MonsterDefinition:
	var party := DungeonMap.monster_party_ids(entity)
	var floor: Dictionary = _population_instances_by_floor.get(map_data.map_id, {}) if map_data != null else {}
	var records: Array = floor.get("health", {}).get(str(entity.get("id", "")), [])
	if not records.is_empty() and records.size() == party.size():
		var living: Array[String] = []
		for index in range(party.size()):
			if str(records[index]["monster_id"]) != party[index]:
				return MonsterCatalog.strongest_by_tier(party)
			if int(records[index]["hp"]) > 0:
				living.append(party[index])
		return MonsterCatalog.strongest_by_tier(living)
	return MonsterCatalog.strongest_by_tier(party)


func _record_population_health(battle: BattleState) -> void:
	var floor: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
	if not floor.get("instances", {}).has(encounter_monster_id):
		return
	var records: Array[Dictionary] = []
	var wounded := false
	var alive := false
	for actor_id in battle.enemy_ids():
		var actor := battle.get_participant(actor_id)
		var maximum := battle.enemy_definition_for(actor_id).max_health
		var hp := clampi(actor.health, 0, maximum)
		records.append({"monster_id": actor.definition_id, "hp": hp})
		wounded = wounded or hp != maximum
		alive = alive or hp > 0
	if not alive:
		removed_entities[encounter_monster_id] = true
		floor["health"].erase(encounter_monster_id)
	elif wounded:
		floor["health"][encounter_monster_id] = records
	else:
		floor["health"].erase(encounter_monster_id)
	monster_map_presentation_changed.emit()


func restore_pending_monster_health(battle: BattleState) -> void:
	if battle == null:
		return
	var floor: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
	var records: Array = floor.get("health", {}).get(encounter_monster_id, [])
	if records.is_empty():
		return
	var ids := battle.enemy_ids()
	if ids.size() != records.size():
		return
	for index in range(ids.size()):
		if battle.get_participant(ids[index]).definition_id != records[index]["monster_id"]:
			return
	for index in range(ids.size()):
		var actor := battle.get_participant(ids[index])
		actor.health = mini(int(records[index]["hp"]), actor.max_health)
	battle.update_outcome()


func _capture_population() -> Dictionary:
	var floor: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
	var instances: Dictionary = floor.get("instances", {})
	var health: Dictionary = floor.get("health", {}).duplicate(true)
	var defeated_cells: Dictionary = floor.get("defeated_cells", {}).duplicate(true)
	for id in instances:
		if not removed_entities.has(id):
			continue
		health.erase(id)
		if not defeated_cells.has(id):
			var state: MonsterMovementState = _monster_movement_by_floor.get(map_data.map_id, {}).get(id)
			var cell := state.current_cell if state != null else Vector2i(int(instances[id]["x"]), int(instances[id]["y"]))
			defeated_cells[id] = [cell.x, cell.y]
	var result := {"initialized": true, "instances": instances.duplicate(true), "health": health, "defeated_cells": defeated_cells}
	if floor.has("seed"):
		result["seed"] = floor["seed"]
		result["algorithm_version"] = floor["algorithm_version"]
	return result


static func _restore_population(floor_map: DungeonMap, snapshot: Dictionary) -> Dictionary:
	var population := _empty_population(floor_map)
	if snapshot.has("seed"):
		population["seed"] = snapshot["seed"]
		population["algorithm_version"] = snapshot["algorithm_version"]
	for entity: Dictionary in snapshot.get("instances", {}).values():
		_add_population_entity(population, entity.duplicate(true))
	population["health"] = snapshot.get("health", {}).duplicate(true)
	population["defeated_cells"] = snapshot.get("defeated_cells", {}).duplicate(true)
	return population


func _ensure_monster_states() -> void:
	if map_data == null or _monster_movement_by_floor.has(map_data.map_id):
		return
	_monster_movement_by_floor[map_data.map_id] = {}
	_monster_profiles_by_floor[map_data.map_id] = {}
	_monster_entities_by_floor[map_data.map_id] = {}
	_monster_cells_by_floor[map_data.map_id] = {}
	for entity in map_data.entities:
		if entity.get("type") == "monster":
			_register_monster_state(entity)
	var floor: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
	var instances: Dictionary = floor.get("instances", {})
	var ids: Array = instances.keys()
	ids.sort()
	for id in ids:
		_register_monster_state(instances[id])


func _register_monster_state(entity: Dictionary) -> void:
	var floor_id := map_data.map_id
	var instance_id := str(entity["id"])
	var states: Dictionary = _monster_movement_by_floor[floor_id]
	if states.has(instance_id):
		return
	var spawn := Vector2i(int(entity["x"]), int(entity["y"]))
	var state := MonsterMovementState.new(floor_id, instance_id, spawn)
	states[instance_id] = state
	_monster_profiles_by_floor[floor_id][instance_id] = MonsterGroupMovement.for_entity(entity, map_data)
	_monster_entities_by_floor[floor_id][instance_id] = entity
	var cells: Dictionary = _monster_cells_by_floor[floor_id]
	if not cells.has(spawn):
		cells[spawn] = []
	cells[spawn].append(instance_id)
	state.cell_changed.connect(_on_monster_cell_changed.bind(floor_id, instance_id))


func _monster_entity(instance_id: String) -> Dictionary:
	_ensure_monster_states()
	return _monster_entities_by_floor[map_data.map_id].get(instance_id, {})


func _capture_monster_states() -> Dictionary:
	var records: Dictionary = {}
	_ensure_monster_states()
	for entity in monster_entities():
		var id := str(entity["id"])
		records[id] = monster_movement_state(id).to_snapshot()
	return records


func _restore_monster_states(records: Dictionary) -> void:
	_ensure_monster_states()
	for id in records:
		var state := monster_movement_state(str(id))
		if state != null:
			state.restore_snapshot(records[id])


func _on_monster_cell_changed(previous: Vector2i, current: Vector2i, floor_id: String, instance_id: String) -> void:
	var cells: Dictionary = _monster_cells_by_floor[floor_id]
	if cells.has(previous):
		cells[previous].erase(instance_id)
		if cells[previous].is_empty():
			cells.erase(previous)
	if not cells.has(current):
		cells[current] = []
	cells[current].append(instance_id)


func monster_movement_state(entity_id: String) -> MonsterMovementState:
	if map_data == null or entity_id.is_empty() or removed_entities.has(entity_id):
		return null
	_ensure_monster_states()
	return _monster_movement_by_floor[map_data.map_id].get(entity_id) as MonsterMovementState


func monster_entities() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if map_data == null:
		return result
	_ensure_monster_states()
	for entity in _monster_entities_by_floor[map_data.map_id].values():
		if not is_entity_removed(entity):
			result.append(entity)
	return result


func _monster_cell_available(cell: Vector2i, instance_id: String, ethereal: bool) -> bool:
	for entity in entities_at(cell.x, cell.y):
		if is_entity_removed(entity):
			continue
		var kind := str(entity.get("type", ""))
		if kind == "monster":
			if str(entity["id"]) != instance_id:
				return false
		elif not ethereal and cell != player_pos and kind not in ["player_spawn", "message", "trigger"]:
			return false
	for entity in monster_entities():
		var other := monster_movement_state(str(entity["id"]))
		if other != null and other.entity_id != instance_id and other.is_moving() and other.target_cell == cell:
			return false
	return true


func advance_monsters(delta: float) -> bool:
	if merchant_shop_open or map_data == null or is_completed or is_party_defeated() or has_pending_encounter() or pending_interaction != null:
		return false
	if not _monster_rng_initialized:
		_monster_rng.seed = trap_random.seed ^ 0x4d4f4e53
		_monster_rng_initialized = true
	_monster_tick_accumulator += maxf(delta, 0.0)
	var changed := false
	while _monster_tick_accumulator + 0.0000001 >= MONSTER_TICK_SECONDS:
		if has_pending_arrival() and player_step_ready():
			break
		_monster_tick_accumulator = maxf(0.0, _monster_tick_accumulator - MONSTER_TICK_SECONDS)
		changed = _tick_monsters(MONSTER_TICK_SECONDS) or changed
		if has_pending_encounter() or (has_pending_arrival() and player_step_ready()):
			_monster_tick_accumulator = 0.0
			break
	return changed


func _tick_monsters(delta: float) -> bool:
	var changed := false
	var states: Array[MonsterMovementState] = []
	var waiting: Array[MonsterMovementState] = []
	for entity in monster_entities():
		var state := monster_movement_state(str(entity["id"]))
		states.append(state)
		if state.is_moving():
			var profile: MonsterGroupMovement = _monster_profiles_by_floor[map_data.map_id][state.entity_id]
			if not state.can_step_to(map_data, profile.radius, state.target_cell, profile.ethereal):
				state.target_cell = state.current_cell
				state.step_remaining = 0.0
				state.pause_remaining = profile.sample_pause(_monster_rng)
				changed = true
		if not state.is_moving():
			waiting.append(state)
		else:
			changed = true
	var remaining := delta
	while remaining > 0.0000001:
		var interval := remaining
		if has_pending_arrival():
			interval = minf(interval, PLAYER_STEP_SECONDS - _player_step_elapsed)
		for state in states:
			if state.is_moving():
				interval = minf(interval, state.step_remaining)
		if interval <= 0.0000001:
			break
		var hero_start := player_step_visual_cell()
		var hero_end := _player_cell_after(interval)
		var contact: MonsterMovementState = null
		var contact_fraction := 1.0
		var contact_origin := Vector2i(-1, -1)
		var hero_arrives := has_pending_arrival() and _player_step_elapsed + interval >= PLAYER_STEP_SECONDS - 0.0000001
		for state in states:
			var monster_end := state.visual_cell_after(interval)
			var fraction := _contact_fraction(hero_start, hero_end, state.visual_cell(), monster_end)
			var monster_arrives := state.is_moving() and state.step_remaining <= interval + 0.0000001
			if fraction < 0.0 and (hero_arrives or monster_arrives) and Vector2i(hero_end.round()) == Vector2i(monster_end.round()):
				fraction = 1.0
			if fraction < 0.0:
				continue
			if contact == null or fraction < contact_fraction - 0.000001 or (is_equal_approx(fraction, contact_fraction) and state.entity_id < contact.entity_id):
				contact = state
				contact_fraction = fraction
				contact_origin = state.current_cell
		var elapsed := interval * contact_fraction
		if has_pending_arrival():
			_player_step_elapsed = minf(PLAYER_STEP_SECONDS, _player_step_elapsed + elapsed)
		for state in states:
			if not state.is_moving():
				continue
			state.step_remaining = maxf(0.0, state.step_remaining - elapsed)
			if state.step_remaining > 0.0000001:
				continue
			var profile: MonsterGroupMovement = _monster_profiles_by_floor[map_data.map_id][state.entity_id]
			state.current_cell = state.target_cell
			state.step_remaining = 0.0
			state.pause_remaining = profile.sample_pause(_monster_rng)
		if contact != null:
			_register_contact(contact.entity_id, hero_start.lerp(hero_end, contact_fraction), contact_origin)
			return true
		if has_pending_arrival() and player_step_ready():
			return changed
		remaining -= elapsed
	for state in waiting:
		var profile: MonsterGroupMovement = _monster_profiles_by_floor[map_data.map_id][state.entity_id]
		if profile.radius == 0:
			continue
		if state.pause_remaining < 0.0:
			state.pause_remaining = profile.sample_pause(_monster_rng)
		state.pause_remaining -= delta
		if state.pause_remaining > 0.000001:
			continue
		var available := _monster_cell_available.bind(state.entity_id, profile.ethereal)
		var target := state.choose_step(map_data, profile.radius, available, _monster_rng, profile.ethereal)
		if target == state.current_cell:
			state.pause_remaining = profile.sample_pause(_monster_rng)
			continue
		state.target_cell = target
		state.step_duration = profile.step_seconds
		state.step_remaining = profile.step_seconds
		changed = true
	return changed


static func _contact_fraction(hero_start: Vector2, hero_end: Vector2, monster_start: Vector2, monster_end: Vector2) -> float:
	var separation := hero_start - monster_start
	if separation.length_squared() <= 0.00000001:
		return 0.0
	var relative_motion := hero_end - hero_start - (monster_end - monster_start)
	if relative_motion.length_squared() <= 0.000000000001:
		return -1.0
	var fraction := -separation.dot(relative_motion) / relative_motion.length_squared()
	if fraction < -0.000001 or fraction > 1.000001:
		return -1.0
	if (separation + relative_motion * fraction).length_squared() > 0.00000001:
		return -1.0
	return clampf(fraction, 0.0, 1.0)


func _register_contact(instance_id: String, visual_cell: Vector2, monster_origin: Vector2i) -> void:
	if has_pending_encounter():
		return
	var origin := player_pos
	if has_pending_arrival():
		_encounter_arrival = _pending_arrival
		_pending_arrival = {}
		_encounter_arrival["origin"] = origin
		if player_step_ready():
			player_pos = _encounter_arrival["cell"]
			_refresh_visibility()
	_begin_monster_encounter(instance_id, player_pos, visual_cell, monster_origin)


func _begin_monster_encounter(instance_id: String, cell: Vector2i, visual_cell: Vector2, monster_origin: Vector2i) -> void:
	if has_pending_encounter() or removed_entities.has(instance_id):
		return
	encounter_monster_id = instance_id
	encounter_target = cell
	encounter_visual_cell = visual_cell
	_encounter_monster_origin = monster_origin
	var state := monster_movement_state(instance_id)
	_activate_message_at(state.spawn_cell if state != null else cell, "monster_encounter", instance_id)


func has_pending_arrival() -> bool:
	return not _pending_arrival.is_empty()


func pending_arrival_cell() -> Vector2i:
	return _pending_arrival.get("cell", player_pos)


func player_step_ready() -> bool:
	return _player_step_elapsed >= PLAYER_STEP_SECONDS - 0.0000001


func _player_cell_after(delta: float) -> Vector2:
	if not has_pending_arrival():
		return Vector2(player_pos)
	return Vector2(player_pos).lerp(Vector2(pending_arrival_cell()), clampf((_player_step_elapsed + delta) / PLAYER_STEP_SECONDS, 0.0, 1.0))


func player_step_visual_cell() -> Vector2:
	if has_pending_encounter() and not _encounter_arrival.is_empty():
		return encounter_visual_cell
	return _player_cell_after(0.0)


func _contact_at_cell(cell: Vector2i) -> String:
	var contact := ""
	for entity in monster_entities():
		var state := monster_movement_state(str(entity["id"]))
		if Vector2i(state.visual_cell().round()) == cell and (contact.is_empty() or state.entity_id < contact):
			contact = state.entity_id
	return contact


func complete_pending_arrival() -> bool:
	if _pending_arrival.is_empty():
		return false
	var entry := _pending_arrival
	var origin := player_pos
	var target: Vector2i = entry["cell"]
	_player_step_elapsed = PLAYER_STEP_SECONDS
	var contact := _contact_at_cell(target)
	if not contact.is_empty():
		_register_contact(contact, Vector2(target), monster_movement_state(contact).current_cell)
		return true
	_pending_arrival = {}
	_player_step_elapsed = 0.0
	player_pos = target
	return _finish_deferred_entry(entry, origin)


func _finish_deferred_entry(entry: Dictionary, origin: Vector2i) -> bool:
	var target: Vector2i = entry["cell"]
	if entry.has("reaction"):
		var trap_entity := _find_active_entity(target, "trap")
		var trap := TrapCatalog.from_entity(trap_entity)
		if not trap_entity.is_empty() and trap != null and str(trap_entity["id"]) == str(entry["reaction"]) and not is_trap_disarmed(trap_entity):
			_request_trap_reaction(trap_entity, trap, target, str(entry.get("door", "")), origin)
			_refresh_visibility()
			return true
	var accepted: Array[String] = []
	accepted.assign(entry.get("accepted", []))
	var arrived := _finish_cell_arrival(target, str(entry.get("door", "")), accepted)
	if entry.has("door_outcome"):
		_attach_door_trap_outcome(str(entry["door_outcome"]), str(entry["door_trap_id"]))
	return arrived


func is_chest_open(entity: Dictionary) -> bool:
	return opened_chests.has(str(entity.get("id", "")))


func is_entity_hidden_from_hero(entity: Dictionary) -> bool:
	if DungeonMap.is_secret_door(entity):
		return not discovered_secret_doors.has(str(entity["id"])) and not is_entity_removed(entity)
	if TrapCatalog.is_floor_entity(entity) and is_trap_revealed(entity):
		return false
	return DungeonMap.is_entity_hidden(entity) and (hero == null or not hero.has_vision_effect())


func trap_state(entity: Dictionary) -> String:
	var entity_id: String = str(entity.get("id", ""))
	if disarmed_traps.has(entity_id):
		if discharged_traps.has(entity_id):
			return "discharged"
		return "controlled" if entity.get("type") == SlidingPlates.TRIGGER else "disarmed"
	return "armed"


func is_trap_disarmed(entity: Dictionary) -> bool:
	return trap_state(entity) != "armed"


func can_disarm_trap(entity: Dictionary) -> bool:
	return not is_trap_disarmed(entity) and not failed_trap_disarms.has(str(entity.get("id", "")))


func is_trap_known_by(entity: Dictionary, member: HeroState) -> bool:
	if map_data == null or member == null:
		return false
	var knowledge: Dictionary = member.known_traps_by_map.get(map_data.map_id, {})
	return knowledge.has(str(entity.get("id", "")))


func is_trap_revealed(entity: Dictionary) -> bool:
	if revealed_traps.has(str(entity.get("id", ""))) or is_trap_disarmed(entity):
		return true
	for member in party:
		if member.health > 0 and is_trap_known_by(entity, member):
			return true
	return false


func is_door_trap_visible(door: Dictionary) -> bool:
	var trap: TrapDefinition = TrapCatalog.from_door(door)
	return trap != null and (not bool(TrapCatalog.settings(door).get("hidden", true)) or is_trap_revealed(door) or (hero != null and hero.has_vision_effect()))


func _discover_trap(entity: Dictionary, trap: TrapDefinition, hidden: bool) -> bool:
	if trap == null or not hidden or is_trap_disarmed(entity):
		return false
	var already_revealed: bool = is_trap_revealed(entity)
	var discovered: bool = false
	var trap_id: String = str(entity.get("id", ""))
	if trap_id.is_empty():
		return false
	for member in party:
		if is_trap_known_by(entity, member) or not trap.can_detect(member):
			continue
		if not member.known_traps_by_map.has(map_data.map_id):
			member.known_traps_by_map[map_data.map_id] = {}
		member.known_traps_by_map[map_data.map_id][trap_id] = true
		discovered = true
	return discovered and not already_revealed


func _discover_floor_traps(cell: Vector2i) -> bool:
	var discovered: bool = false
	for entity in map_data.entities_at(cell.x, cell.y):
		if not TrapCatalog.is_floor_entity(entity):
			continue
		var trap: TrapDefinition = TrapCatalog.from_entity(entity)
		if trap != null and trap.can_attach_to("floor"):
			if _discover_trap(entity, trap, DungeonMap.is_entity_hidden(entity)):
				discovered = true
	return discovered


func entities_at(x: int, y: int) -> Array:
	var result: Array = []
	for entity in map_data.entities_at(x, y):
		if entity.get("type") != "monster":
			result.append(entity)
	var rewards: Dictionary = _reward_instances_by_floor.get(map_data.map_id, {})
	var reward_id: String = rewards.get("cells", {}).get(Vector2i(x, y), "")
	if not reward_id.is_empty() and not removed_entities.has(reward_id):
		result.append(rewards.instances[reward_id].duplicate(true))
	_ensure_monster_states()
	for instance_id in _monster_cells_by_floor[map_data.map_id].get(Vector2i(x, y), []):
		if removed_entities.has(instance_id):
			continue
		var placed: Dictionary = _monster_entities_by_floor[map_data.map_id][instance_id].duplicate()
		placed["x"] = x
		placed["y"] = y
		result.append(placed)
	for container in _ground_by_cell.get(Vector2i(x, y), []):
		var entity := {"type": "ground_loot", "id": container["id"], "x": x, "y": y}
		if container.has("fallen_instance_id"):
			entity["hero_id"] = container["hero_id"]
		result.append(entity)
	return result


func _find_active_entity(cell: Vector2i, kind: String) -> Dictionary:
	for entity in entities_at(cell.x, cell.y):
		if str(entity["type"]) == kind and not is_entity_removed(entity):
			return entity
	return {}


func has_pending_encounter() -> bool:
	return not encounter_monster_id.is_empty()


## Возвращает описание монстра для следующего поединка; старые карты получают базовый тип.
func pending_monster_definitions() -> Array[MonsterDefinition]:
	var result: Array[MonsterDefinition] = []
	if not has_pending_encounter():
		return result
	var entity := _monster_entity(encounter_monster_id)
	if not entity.is_empty():
		var ids := DungeonMap.monster_party_ids(entity)
		for index in range(ids.size()):
			result.append(MonsterVariantFactory.for_entity(MonsterCatalog.get_monster(ids[index]), _population_run_seed, map_data.map_id, encounter_monster_id, index))
	return result


func pending_monster_definition() -> MonsterDefinition:
	var definitions: Array[MonsterDefinition] = pending_monster_definitions()
	return definitions[0] if not definitions.is_empty() else MonsterCatalog.get_monster(MonsterCatalog.DEFAULT_MONSTER_ID)


## Победа снимает монстра только в сессии, затем повторяет вход в клетку
## через обычные правила дверей, сундуков и находок.
func win_pending_encounter(battle: BattleState = null) -> bool:
	if not has_pending_encounter() or (battle != null and not battle.is_victory):
		return false
	record_adventure_combat(active_combat)
	record_casualties()
	if is_party_defeated():
		return false
	var target: Vector2i = encounter_target
	var defeated_id: String = encounter_monster_id
	var defeated := _monster_entity(defeated_id)
	var resolved_battle := battle if battle != null else (active_combat.battle_state if active_combat != null else null)
	active_combat = null
	encounter_monster_id = ""
	encounter_target = Vector2i(-1, -1)
	if defeated.is_empty() or is_entity_removed(defeated):
		return false
	var defeated_spawn := Vector2i(int(defeated["x"]), int(defeated["y"]))
	removed_entities[defeated_id] = true
	AdventureRaidStatistics.record_victory(_active_raid_statistics(), resolved_battle)
	if expedition != null and not str(expedition._active_progression.get("boss_id", "")).is_empty():
		var boss_entity_id := AdventureBossEncounter.entity_id(_floor_generation_seed(_population_run_seed, map_data.map_id, "boss"))
		if defeated_id == boss_entity_id:
			AdventureRaidStatistics._increment(_active_raid_statistics(), "bosses_defeated", 1)
	var population: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
	if population.get("instances", {}).has(defeated_id):
		population["health"].erase(defeated_id)
	monster_map_presentation_changed.emit()
	loot_victories += 1
	var rewards: Array[Dictionary] = _resolve_source_rewards(defeated)
	for reward in rewards:
		_receive_reward(reward, target)
	_activate_message_at(defeated_spawn, "monster_defeated", defeated_id, rewards)
	if not _encounter_arrival.is_empty():
		var entry := _encounter_arrival
		_encounter_arrival = {}
		if not player_step_ready():
			_pending_arrival = entry
			return false
		var contact := _contact_at_cell(player_pos)
		if not contact.is_empty():
			_encounter_arrival = entry
			_begin_monster_encounter(contact, player_pos, Vector2(player_pos), monster_movement_state(contact).current_cell)
			return false
		_player_step_elapsed = 0.0
		return _finish_deferred_entry(entry, entry.get("origin", target))
	if target == player_pos:
		var contact := _contact_at_cell(player_pos)
		if not contact.is_empty():
			_begin_monster_encounter(contact, player_pos, Vector2(player_pos), monster_movement_state(contact).current_cell)
		return false
	return move_by(target.x - player_pos.x, target.y - player_pos.y)

## Отдаём события ровно один раз; они не являются всплывающими игровыми сообщениями.
func take_trigger_events() -> Array[Dictionary]:
	var pending: Array[Dictionary] = []
	for event in _trigger_events:
		pending.append(event)
	_trigger_events.clear()
	return pending


func _activate_triggers_at(cell: Vector2i) -> void:
	for entity in map_data.entities_at(cell.x, cell.y):
		if str(entity.get("type", "")) != "trigger":
			continue
		var entity_id := str(entity.get("id", ""))
		if activated_triggers.has(entity_id):
			continue
		activated_triggers[entity_id] = true
		var properties: Dictionary = entity.get("properties", {})
		_trigger_events.append({
			"entity_id": entity_id,
			"event_id": str(properties.get("event_id", "")),
			"position": cell
		})


## Авторские события потребляются контроллером интерфейса, состояние карты не меняется.
func take_message_events() -> Array[Dictionary]:
	var result: Array[Dictionary] = _message_events.duplicate(true)
	_message_events.clear()
	return result


func _activate_message_at(cell: Vector2i, activation: String, target_id: String = "", loot: Array[Dictionary] = []) -> void:
	var message := map_data.message_at(cell.x, cell.y)
	var authored_text := ""
	if not message.is_empty():
		var message_id := str(message.get("id", ""))
		if not shown_messages.has(message_id):
			var properties: Dictionary = message.get("properties", {})
			var stored_activation := str(properties.get("activation", "enter"))
			var stored_target := str(properties.get("target_entity_id", ""))
			var matches := stored_activation == activation and (activation == "enter" or stored_target == target_id)
			# Совместимость: послания на монстрах и сундуках старых карт были привязаны к входу.
			if not matches and stored_activation == "enter" and activation in ["monster_encounter", "chest_open"]:
				matches = true
			if matches:
				authored_text = str(properties.get("text", "")).strip_edges()
				if not authored_text.is_empty():
					shown_messages[message_id] = true
	if not authored_text.is_empty() or not loot.is_empty():
		_message_events.append({"text": authored_text, "activation": activation, "loot": loot.duplicate(true)})


func _append_event_message(message: String) -> void:
	var clean := message.strip_edges()
	if clean.is_empty():
		return
	if last_event_message.is_empty():
		last_event_message = clean
	else:
		last_event_message += "  " + clean


func _append_trap_result(message: String) -> void:
	_trap_result_messages.append(message)
	_append_event_message(message)


func take_trap_result_message() -> String:
	var result: String = "\n".join(_trap_result_messages)
	_trap_result_messages.clear()
	return result


func has_trap_visual_events() -> bool:
	return not _trap_visual_events.is_empty()


func take_trap_visual_events() -> Array[Dictionary]:
	var result: Array[Dictionary] = _trap_visual_events.duplicate(true)
	_trap_visual_events.clear()
	return result


func _activate_trap(trap: TrapDefinition, trap_key: String, opener: HeroState = null, door_cell: Vector2i = Vector2i(-1, -1)) -> void:
	AdventureRaidStatistics._increment(_active_raid_statistics(), "traps_triggered", 1)
	revealed_traps[trap_key] = true
	if trap.trigger_visual != "none" and trap.can_attach_to("floor"):
		_trap_visual_events.append({"effect": trap.trigger_visual, "cell": player_pos})
	var targets: Array[HeroState] = _living_party_members()
	if trap.can_attach_to("door"):
		targets.clear()
		if opener != null and opener.health > 0 and party.has(opener):
			targets.append(opener)
	for target in targets:
		var avoided: bool = trap.check(target, trap_random)
		if trap.can_attach_to("door") and trap.trigger_visual != "none":
			_trap_visual_events.append({"effect": trap.trigger_visual, "cell": door_cell, "opener_cell": player_pos, "avoided": avoided})
		if avoided:
			_append_trap_result("%s: избежал ловушки «%s»." % [target.definition.display_name, trap.display_name])
			continue
		_apply_trap_effects(trap, target)
	if trap.disarm_on_trigger:
		disarmed_traps[trap_key] = true
		discharged_traps[trap_key] = true


func _apply_trap_effects(trap: TrapDefinition, target: HeroState) -> void:
	var parts: Array[String] = []
	if trap.direct_damage > 0:
		var health_before: int = target.health
		target.take_damage(trap.direct_damage)
		var damage: int = health_before - target.health
		if damage > 0:
			_record_party_damage(target, damage, trap.trap_id)
			parts.append("-%d HP" % damage)
	if target.health > 0 and trap.applies_overworld_status():
		if target.apply_overworld_status(trap.overworld_status_id, trap.overworld_status_label,
			trap.overworld_status_damage, trap.overworld_status_ticks, trap.overworld_status_interval_steps):
			parts.append("%s %d на %d фазы" % [
				trap.overworld_status_label, trap.overworld_status_damage, trap.overworld_status_ticks
			])
	if parts.is_empty():
		parts.append("без повреждений")
	_append_trap_result("%s: ловушка «%s», %s." % [
		target.definition.display_name, trap.display_name, " и ".join(parts)
	])


func _floor_trap_at(cell: Vector2i) -> Dictionary:
	for entity in map_data.entities_at(cell.x, cell.y):
		if TrapCatalog.is_floor_entity(entity) and not is_entity_removed(entity):
			return entity
	return {}


func _activate_traps_at(cell: Vector2i, accepted: Array[String] = []) -> void:
	for entity in map_data.entities_at(cell.x, cell.y):
		if not TrapCatalog.is_floor_entity(entity) or is_entity_removed(entity):
			continue
		var trap: TrapDefinition = TrapCatalog.from_entity(entity)
		if trap == null:
			continue
		if entity.get("type") == SlidingPlates.TRIGGER:
			_activate_sliding_plates(entity, trap, accepted.has(str(entity["id"])))
		elif not is_trap_disarmed(entity):
			_activate_trap(trap, str(entity.get("id", "")))


func _activate_sliding_plates(entity: Dictionary, trap: TrapDefinition, deliberate_crossing: bool) -> bool:
	var state: String = trap_state(entity)
	if state == "discharged":
		return false
	var entity_id: String = str(entity["id"])
	if state == "armed" and deliberate_crossing:
		var all_avoided: bool = true
		for member in _living_party_members():
			if not trap.check(member, trap_random):
				all_avoided = false
		if all_avoided:
			_append_trap_result("Ловушка «%s» преодолена." % trap.display_name)
			return false
	revealed_traps[entity_id] = true
	var changes: Dictionary = switch_sliding_plates(entity_id)
	if changes.is_empty():
		_append_trap_result("Сдвигающиеся плиты заблокированы.")
		return false
	_terrain_changes = changes
	var movements: Array[Dictionary] = []
	var shifted: bool = map_data.sliding_plates_is_shifted()
	for mark in map_data.sliding_plates_marks():
		var cell: Vector2i = SlidingPlates.mark_cell(mark)
		var operation: String = mark["operation"]
		if operation == SlidingPlates.TOGGLE:
			movements.append({"from": cell, "to": cell, "appearing": changes[cell] == "wall"})
		else:
			var target: Vector2i = cell + SlidingPlates.DIRECTIONS[operation]
			movements.append({"from": cell if shifted else target, "to": target if shifted else cell})
	_trap_visual_events.append({"effect": trap.trigger_visual, "cell": player_pos, "changes": changes.duplicate(), "movements": movements})
	if state == "armed":
		AdventureRaidStatistics._increment(_active_raid_statistics(), "traps_triggered", 1)
		disarmed_traps[entity_id] = true
		discharged_traps[entity_id] = true
	_append_trap_result("Стены лабиринта сдвинулись.")
	return true


func take_terrain_changes() -> Dictionary:
	var changes: Dictionary = _terrain_changes.duplicate()
	_terrain_changes.clear()
	return changes


func is_on_controlled_sliding_plates() -> bool:
	if map_data == null:
		return false
	var entity: Dictionary = _find_active_entity(player_pos, SlidingPlates.TRIGGER)
	return not entity.is_empty() and trap_state(entity) == "controlled"


func activate_controlled_sliding_plates(trigger_id: String) -> bool:
	last_event_message = ""
	_trap_result_messages.clear()
	if map_data == null or is_party_defeated() or is_completed or pending_interaction != null or has_pending_encounter():
		return false
	var entity: Dictionary = _find_active_entity(player_pos, SlidingPlates.TRIGGER)
	if entity.is_empty() or str(entity["id"]) != trigger_id or trap_state(entity) != "controlled":
		return false
	return _activate_sliding_plates(entity, TrapCatalog.from_entity(entity), false)


func has_pending_trap_choice() -> bool:
	return pending_interaction != null and pending_interaction.kind in [PendingInteraction.Kind.TRAP_CHOICE, PendingInteraction.Kind.TRAP_REACTION]


func _clear_trap_choice() -> void:
	pending_interaction = null


func _request_trap_choice(entity: Dictionary, trap: TrapDefinition, cell: Vector2i, accepted: Array[String], opener: HeroState) -> void:
	_begin_interaction(PendingInteraction.Kind.TRAP_CHOICE, {"entity_id": str(entity["id"]), "kind": str(entity["type"]), "cell": cell})
	pending_interaction.accepted = accepted.duplicate()
	pending_interaction.opener = opener
	pending_interaction.actors = _living_party_members()
	var actors: Array[Dictionary] = []
	for member in pending_interaction.actors:
		actors.append({
			"name": member.definition.display_name,
			"portrait": member.definition.portrait,
			"summary": "%d/%d HP" % [member.health, member.effective_max_health()]
		})
	var selected: int = pending_interaction.actors.find(opener)
	var can_disarm: bool = can_disarm_trap(entity)
	var choices: Dictionary = {"cancel": "Нет" if can_disarm else "Отмена", "avoid": "Проскочить (%s)" % trap.avoidance_stat_label()}
	if can_disarm:
		choices["disarm"] = "Да"
	_publish_interaction({
		"activation": "trap_choice", "entity_id": entity["id"],
		"text": "%s. Обезвредить ловушку?" % trap.display_name if can_disarm else "%s. Преодолеть ловушку?" % trap.display_name,
		"icon_type": "trap", "icon_id": trap.trap_id,
		"choices": choices,
		"actors": actors, "selected_actor": maxi(selected, 0),
		"select_actor": can_disarm or trap.can_attach_to("door")
	})


func _discard_message_event(activation: String, entity_id: String) -> void:
	for index in range(_message_events.size() - 1, -1, -1):
		var event: Dictionary = _message_events[index]
		if event.get("activation", "") == activation and event.get("entity_id", "") == entity_id:
			_message_events.remove_at(index)


func _escape_cell_available(cell: Vector2i) -> bool:
	return can_enter(cell) and _find_active_entity(cell, "door").is_empty() and _find_active_entity(cell, "monster").is_empty()


func _request_trap_reaction(entity: Dictionary, trap: TrapDefinition, cell: Vector2i, opened_door_id: String, entered_from: Vector2i = Vector2i(-1, -1)) -> void:
	var origin := player_pos if entered_from == Vector2i(-1, -1) else entered_from
	var direction: Vector2i = cell - origin
	var forward: Vector2i = cell + direction
	var forward_available: bool = _escape_cell_available(forward)
	_begin_interaction(PendingInteraction.Kind.TRAP_REACTION, {
		"entity_id": str(entity["id"]), "kind": "reaction", "cell": cell,
		"origin": origin, "forward": forward, "forward_available": forward_available,
		"entered": player_pos == cell,
		"opened_door_id": opened_door_id
	})
	revealed_traps[str(entity["id"])] = true
	var stat_label: String = trap.avoidance_stat_label()
	_publish_interaction({
		"activation": "trap_reaction", "entity_id": entity["id"],
		"title": "%s!" % trap.display_name, "text": trap.trigger_message,
		"prompt": "Куда броситься?", "icon_type": "trap", "icon_id": trap.trap_id,
		"choices": {"back": "Назад (%s)" % stat_label, "forward": "Вперёд (%s)" % stat_label},
		"disabled_choices": [] if forward_available else ["forward"], "select_actor": false
	})


func _resolve_trap_reaction(choice: String) -> bool:
	if choice not in ["back", "forward"]:
		return false
	var pending: Dictionary = pending_interaction.context.duplicate()
	var cell: Vector2i = pending["cell"]
	var origin: Vector2i = pending["origin"]
	var forward: Vector2i = pending["forward"]
	if choice == "forward" and (not pending["forward_available"] or not _escape_cell_available(forward)):
		return false
	var entity: Dictionary = _find_active_entity(cell, "trap")
	if entity.is_empty() or entity["id"] != pending["entity_id"] or is_trap_disarmed(entity):
		return false
	var trap: TrapDefinition = TrapCatalog.from_entity(entity)
	if trap == null or player_pos != (cell if pending.get("entered", false) else origin):
		return false
	_clear_trap_choice()
	_discard_message_event("trap_reaction", str(entity["id"]))
	last_event_message = ""
	_trap_result_messages.clear()
	_party_damage_events.clear()
	player_pos = cell
	_activate_trap(trap, str(entity["id"]))
	record_casualties()
	if is_party_defeated():
		steps += 1
		_refresh_visibility()
		return true
	if choice == "back":
		player_pos = origin
		_advance_movement_effects()
		record_casualties()
	else:
		var damage: Array[Dictionary] = _party_damage_events.duplicate(true)
		var outcome: Array[String] = _trap_result_messages.duplicate()
		var event_message: String = last_event_message
		var delta: Vector2i = forward - cell
		var accepted: Array[String] = []
		var defer := defer_cell_arrival
		defer_cell_arrival = false
		var moved: bool = _move_by(delta.x, delta.y, accepted, null)
		defer_cell_arrival = defer
		if not moved:
			_advance_movement_effects()
			record_casualties()
			if is_party_defeated() and has_pending_trap_choice():
				var pending_id: String = str(pending_interaction.context["entity_id"])
				_discard_message_event("trap_choice", pending_id)
				_discard_message_event("trap_reaction", pending_id)
				_clear_trap_choice()
		damage.append_array(_party_damage_events)
		_party_damage_events = damage
		outcome.append_array(_trap_result_messages)
		_trap_result_messages = outcome
		if not event_message.is_empty():
			_append_event_message(event_message)
	var opened_door_id: String = str(pending.get("opened_door_id", ""))
	if not opened_door_id.is_empty() and not is_party_defeated():
		_activate_message_at(cell, "door_open", opened_door_id)
	_refresh_visibility()
	return player_pos != origin


func resolve_pending_trap_choice(choice: String, actor_index: int = -1) -> bool:
	if not has_pending_trap_choice():
		return false
	if pending_interaction.context.get("kind") == "reaction":
		return _resolve_trap_reaction(choice)
	if choice not in ["disarm", "cancel", "avoid"]:
		return false
	if choice == "disarm" and failed_trap_disarms.has(str(pending_interaction.context["entity_id"])):
		return false
	var pending: Dictionary = pending_interaction.context.duplicate()
	var accepted: Array[String] = pending_interaction.accepted.duplicate()
	var opener: HeroState = pending_interaction.opener
	var actor: HeroState = _door_opener(opener)
	if actor_index >= 0:
		if actor_index >= pending_interaction.actors.size():
			return false
		actor = pending_interaction.actors[actor_index]
	_clear_trap_choice()
	_discard_message_event("trap_choice", str(pending["entity_id"]))
	if choice == "cancel" or actor == null or actor.health <= 0 or not party.has(actor):
		return false
	var cell: Vector2i = pending["cell"]
	var kind: String = pending["kind"]
	var entity: Dictionary = _find_active_entity(cell, kind)
	if entity.is_empty() or entity.get("id") != pending["entity_id"] or is_trap_disarmed(entity) or not can_enter(cell):
		return false
	var door: Dictionary = _find_active_entity(cell, "door")
	if not door.is_empty() and not LockCatalog.can_open(door, carried_items):
		return false
	var trap: TrapDefinition = TrapCatalog.from_door(entity) if kind == "door" else TrapCatalog.from_entity(entity)
	if trap == null:
		return false
	var entity_id: String = str(entity["id"])
	last_event_message = ""
	_trap_result_messages.clear()
	_party_damage_events.clear()
	if choice == "disarm":
		if trap.check(actor, trap_random, true):
			disarmed_traps[entity_id] = true
			AdventureRaidStatistics.add_hero(_active_raid_statistics(), actor, "traps_disarmed")
			discharged_traps.erase(entity_id)
			revealed_traps[entity_id] = true
			_append_trap_result("%s: ловушка «%s» обезврежена." % [actor.definition.display_name, trap.display_name])
			return false
		failed_trap_disarms[entity_id] = true
		revealed_traps[entity_id] = true
		_append_trap_result("%s: не удалось обезвредить ловушку «%s»." % [actor.definition.display_name, trap.display_name])
		if kind != SlidingPlates.TRIGGER:
			_apply_trap_effects(trap, actor)
		record_casualties()
		_refresh_visibility()
		return false
	if kind == "door":
		opener = actor
	accepted.append(entity_id)
	var prefix: String = last_event_message
	var delta: Vector2i = cell - player_pos
	var moved: bool = _move_by(delta.x, delta.y, accepted, opener)
	if not prefix.is_empty():
		_append_trap_result(prefix)
	return moved


func has_pending_door_trap() -> bool:
	return pending_interaction != null and pending_interaction.kind == PendingInteraction.Kind.DOOR_TRAP


func resolve_pending_door_trap() -> bool:
	if not has_pending_door_trap():
		return false
	var door_id: String = pending_interaction.context["entity_id"]
	var cell: Vector2i = pending_interaction.context["cell"]
	var opener: HeroState = pending_interaction.opener
	var accepted: Array[String] = pending_interaction.accepted.duplicate()
	pending_interaction = null
	_discard_message_event("door_trap", door_id)
	var door: Dictionary = _find_active_entity(cell, "door")
	if door.is_empty() or str(door.get("id", "")) != door_id or not can_enter(cell) or not LockCatalog.can_open(door, carried_items):
		return false
	var trap: TrapDefinition = TrapCatalog.from_door(door)
	if trap != null and not is_trap_disarmed(door):
		if opener == null or opener.health <= 0 or not party.has(opener):
			return false
		_activate_trap(trap, door_id, opener, cell)
		record_casualties()
		if is_party_defeated():
			return false
	var trap_damage: Array[Dictionary] = _party_damage_events.duplicate(true)
	var trap_message: String = last_event_message
	var outcome: String = take_trap_result_message()
	var delta: Vector2i = cell - player_pos
	var moved: bool = _move_by(delta.x, delta.y, accepted, opener, door_id)
	trap_damage.append_array(_party_damage_events)
	_party_damage_events = trap_damage
	if not trap_message.is_empty():
		_append_event_message(trap_message)
	if not outcome.is_empty() and trap != null:
		if has_pending_arrival():
			_pending_arrival["door_outcome"] = outcome
			_pending_arrival["door_trap_id"] = trap.trap_id
		else:
			_attach_door_trap_outcome(outcome, trap.trap_id)
	return moved


func _attach_door_trap_outcome(outcome: String, trap_id: String) -> void:
	for event in _message_events:
		if str(event.get("activation", "")) == "door_open":
			event["result_text"] = outcome
			return
	_message_events.append({"activation": "trap_result", "text": outcome, "icon_type": "trap", "icon_id": trap_id})


func switch_sliding_plates(trigger_id: String) -> Dictionary:
	if map_data == null or trigger_id.is_empty() or trigger_id != map_data.sliding_plates_trigger_id() or is_party_defeated():
		return {}
	var occupied: Dictionary = {player_pos: true}
	var entities: Array = map_data.entities.duplicate()
	var population: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
	entities.append_array(population.get("instances", {}).values())
	entities.append_array(generated_reward_instances(map_data.map_id).values())
	for entity in entities:
		if not is_entity_removed(entity):
			var cell := Vector2i(int(entity["x"]), int(entity["y"]))
			if entity.get("type") == "monster":
				var state := monster_movement_state(str(entity["id"]))
				if state != null:
					cell = state.current_cell
					if state.is_moving():
						occupied[state.target_cell] = true
			occupied[cell] = true
	for cell in _ground_by_cell:
		occupied[cell] = true
	var changes: Dictionary = map_data.switch_sliding_plates(occupied)
	if not changes.is_empty():
		_refresh_visibility()
	return changes


func is_concealed_wall(cell: Vector2i) -> bool:
	for entity in map_data.entities_at(cell.x, cell.y):
		if DungeonMap.is_secret_door(entity) and is_entity_hidden_from_hero(entity):
			return true
	return false


func visible_terrain(cell: Vector2i) -> String:
	return "wall" if is_concealed_wall(cell) else map_data.get_terrain(cell.x, cell.y)


func take_secret_discovery() -> bool:
	var discovered := _secret_discovered_this_action
	_secret_discovered_this_action = false
	return discovered


func _discover_adjacent_secret_doors() -> void:
	for direction in DungeonReachability.DIRECTIONS:
		var cell: Vector2i = player_pos + direction
		for entity in map_data.entities_at(cell.x, cell.y):
			if not DungeonMap.is_secret_door(entity) or not is_entity_hidden_from_hero(entity):
				continue
			for member in party:
				if member.health > 0 and member.effective_perception() >= DungeonMap.secret_difficulty(entity):
					discovered_secret_doors[str(entity["id"])] = true
					_secret_discovered_this_action = true
					break


func _refresh_secret_regions() -> void:
	var gates: Dictionary = {}
	for entity in map_data.secret_doors():
		if not is_entity_removed(entity):
			gates[Vector2i(entity["x"], entity["y"])] = true
	var key: Array = [map_data.get_instance_id(), map_data.sliding_plates_is_shifted(), gates]
	if key == _secret_region_key:
		return
	_secret_region_key = key
	_secret_regions.clear()
	var region := 0
	for gate in gates:
		for direction in DungeonReachability.DIRECTIONS:
			var start: Vector2i = gate + direction
			if gates.has(start) or _secret_regions.has(start) or map_data.get_terrain(start.x, start.y) != "floor":
				continue
			region += 1
			_secret_regions[start] = region
			var queue: Array[Vector2i] = [start]
			var head := 0
			while head < queue.size():
				var cell := queue[head]
				head += 1
				for step in DungeonReachability.DIRECTIONS:
					var next: Vector2i = cell + step
					if not gates.has(next) and not _secret_regions.has(next) and map_data.get_terrain(next.x, next.y) == "floor":
						_secret_regions[next] = region
						queue.append(next)


func _is_secret_region_hidden(cell: Vector2i) -> bool:
	return _secret_regions.has(cell) and _secret_regions[cell] != _secret_regions.get(player_pos, 0)


func can_enter(cell: Vector2i) -> bool:
	return contains(cell.x, cell.y) and visible_terrain(cell) != "wall"


func move_by(dx: int, dy: int, opener: HeroState = null) -> bool:
	var accepted: Array[String] = []
	return _move_by(dx, dy, accepted, opener)


func _move_by(dx: int, dy: int, accepted: Array[String], opener: HeroState, resolved_door_id: String = "") -> bool:
	if _playthrough_category == PlaythroughCategory.ADVENTURE and (expedition == null or expedition.stage != ExpeditionState.EXPLORATION):
		return false
	if merchant_shop_open or is_party_defeated() or has_pending_encounter() or is_completed or pending_interaction != null or has_pending_arrival():
		return false
	last_move_detected_trap = false
	last_event_message = ""
	_trap_result_messages.clear()
	_trigger_events.clear()
	_party_damage_events.clear()
	var target := player_pos + Vector2i(dx, dy)
	if is_concealed_wall(target):
		_discover_adjacent_secret_doors()
		return false
	if not can_enter(target):
		return false

	# Встреча инициирует поединок. Монстр исчезнет только после победы.
	var monster := _find_active_entity(target, "monster")
	if not monster.is_empty() and not defer_cell_arrival:
		_begin_monster_encounter(str(monster["id"]), target, Vector2(target), target)
		return false

	var door := _find_active_entity(target, "door")
	var opened_door_id := ""
	var required_key: String = ""
	var door_trap: TrapDefinition = null
	if not door.is_empty():
		required_key = LockCatalog.required_key(door)
		if not LockCatalog.can_open(door, carried_items):
			last_event_message = "Дверь заперта. Нужен %s ключ." % LockCatalog.label(required_key).to_lower()
			return false
		door_trap = TrapCatalog.from_door(door)
		if door_trap != null and resolved_door_id != str(door["id"]) and _discover_trap(door, door_trap, bool(TrapCatalog.settings(door).get("hidden", true))):
			last_move_detected_trap = true
	if resolved_door_id.is_empty() and _discover_floor_traps(target):
		last_move_detected_trap = true
	if last_move_detected_trap:
		return false

	if resolved_door_id.is_empty():
		var floor_trap: Dictionary = _floor_trap_at(target)
		if not floor_trap.is_empty() and not is_trap_disarmed(floor_trap) and not is_entity_hidden_from_hero(floor_trap) and not accepted.has(str(floor_trap["id"])):
			var definition: TrapDefinition = TrapCatalog.from_entity(floor_trap)
			if definition != null:
				_request_trap_choice(floor_trap, definition, target, accepted, opener)
				return false
	if not door.is_empty():
		if door_trap != null and not is_trap_disarmed(door) and resolved_door_id != str(door["id"]):
			if is_door_trap_visible(door) and not accepted.has(str(door["id"])):
				_request_trap_choice(door, door_trap, target, accepted, opener)
				return false
			_begin_interaction(PendingInteraction.Kind.DOOR_TRAP, {"entity_id": str(door["id"]), "cell": target})
			pending_interaction.opener = _door_opener(opener)
			pending_interaction.accepted = accepted.duplicate()
			_publish_interaction({
				"activation": "door_trap", "entity_id": str(door["id"]),
				"text": DungeonMap.door_trap_message(door), "loot": [],
				"icon_type": "trap", "icon_id": door_trap.trap_id
			})
			return false
		if required_key != LockCatalog.UNLOCKED:
			_remove_carried_item(required_key, 1)
		opened_door_id = str(door["id"])
		removed_entities[opened_door_id] = true
		last_event_message = "Дверь открыта!" if required_key == LockCatalog.UNLOCKED else "Ключ использован. Дверь открыта!"

	if absi(dx) + absi(dy) == 1:
		var hidden_trap: Dictionary = _floor_trap_at(target)
		if not hidden_trap.is_empty() and not is_trap_disarmed(hidden_trap) and not accepted.has(str(hidden_trap["id"])) and is_entity_hidden_from_hero(hidden_trap):
			var hidden_definition: TrapDefinition = TrapCatalog.from_entity(hidden_trap)
			if hidden_definition != null and hidden_definition.hidden_entry_reaction == "directional_escape":
				if defer_cell_arrival:
					_player_step_elapsed = 0.0
					_pending_arrival = {"cell": target, "door": opened_door_id, "reaction": str(hidden_trap["id"]), "accepted": accepted.duplicate()}
					return true
				_request_trap_reaction(hidden_trap, hidden_definition, target, opened_door_id)
				return false

	if defer_cell_arrival:
		_player_step_elapsed = 0.0
		_pending_arrival = {"cell": target, "door": opened_door_id, "accepted": accepted.duplicate()}
		return true
	player_pos = target
	return _finish_cell_arrival(target, opened_door_id, accepted)


func _finish_cell_arrival(target: Vector2i, opened_door_id: String, accepted: Array[String]) -> bool:
	var chest := _find_active_entity(target, "chest")
	var opens_chest: bool = not chest.is_empty() and not is_chest_open(chest)

	_advance_movement_effects()
	if not is_party_defeated():
		_activate_traps_at(target, accepted)
	record_casualties()
	if is_party_defeated():
		_refresh_visibility()
		return true
	_collect_pickups_at(target)
	_activate_triggers_at(target)
	if not opened_door_id.is_empty():
		_activate_message_at(target, "door_open", opened_door_id)
	elif not opens_chest:
		_activate_message_at(target, "enter")
	_refresh_visibility()
	var stairs: Dictionary = _find_active_entity(target, "stairs_down")
	if has_stairs_up() and target == map_data.find_entity_position("player_spawn"):
		_pending_return_exit = {
			"type": "stairs_up", "id": "return_stairs",
			"properties": {"target_map_id": str(_stairs_history.back()["from"])}
		}
		is_completed = true
	elif not stairs.is_empty():
		if _playthrough_category == PlaythroughCategory.ADVENTURE:
			if not _adventure_terminal_exit_available():
				_append_event_message("Выход пока недоступен.")
				return true
		else:
			_claim_exit_reward(stairs)
		is_completed = true
	else:
		_request_portal_choice(target)
		if pending_interaction == null:
			var source := _find_active_entity(target, EnergySourceCatalog.ENTITY_TYPE)
			if not source.is_empty():
				request_energy_source(str(source["id"]))
		if pending_interaction == null:
			_request_merchant_choice(target)
	if opens_chest:
		_open_chest(chest)
	return true


func _merchant_at_player() -> Dictionary:
	if map_data == null or _playthrough_category == PlaythroughCategory.ADVENTURE or is_completed or is_party_defeated() or has_pending_encounter():
		return {}
	return _find_active_entity(player_pos, "merchant")


func _request_merchant_choice(cell: Vector2i) -> void:
	if cell != player_pos or pending_interaction != null or merchant_shop_open:
		return
	var merchant := _merchant_at_player()
	if merchant.is_empty():
		return
	_begin_interaction(PendingInteraction.Kind.MERCHANT, {"entity_id": merchant.id, "cell": cell})
	_publish_interaction({"activation": "merchant_choice", "entity_id": merchant.id,
		"title": "ТОРГОВЕЦ", "text": "Хотите посетить магазин?", "icon_type": "merchant",
		"choices": {"visit_shop": "Да", "cancel": "Нет"}, "select_actor": false})


func resolve_pending_merchant_choice(choice: String) -> bool:
	if pending_interaction == null or pending_interaction.kind != PendingInteraction.Kind.MERCHANT or choice not in ["visit_shop", "cancel"]:
		return false
	var merchant := _merchant_at_player()
	if merchant.is_empty() or merchant.id != pending_interaction.context.get("entity_id") or player_pos != pending_interaction.context.get("cell"):
		return false
	if choice == "visit_shop":
		if _merchant_shop.is_empty():
			var profile := AdventureProfile.default_profile()
			if profile == null:
				return false
			_merchant_shop = CampaignMerchant.generate(self, profile)
			if _merchant_shop.is_empty():
				return false
		merchant_shop_open = true
	_discard_message_event("merchant_choice", merchant.id)
	pending_interaction = null
	return true


func close_merchant_shop() -> void:
	if merchant_shop_open:
		merchant_shop_open = false
		checkpoint()


func energy_source_remaining(entity: Dictionary) -> int:
	var settings := EnergySourceCatalog.settings(entity.get("properties", {}))
	if settings.is_empty():
		return 0
	var record: Dictionary = _energy_sources.get(str(entity.get("id", "")), {})
	return int(record.get("remaining", 0 if settings["initially_depleted"] else settings["uses"]))


func _reachable_energy_source(id: String) -> Dictionary:
	if map_data == null:
		return {}
	for entity in map_data.entities:
		if entity.get("type") != EnergySourceCatalog.ENTITY_TYPE or entity.get("id") != id or is_entity_removed(entity):
			continue
		var cell := Vector2i(int(entity["x"]), int(entity["y"]))
		if absi(cell.x - player_pos.x) + absi(cell.y - player_pos.y) <= 1 and is_visible(cell.x, cell.y):
			return entity
	return {}


func _energy_source_restore_amount(member: HeroState, amount: int) -> int:
	return maxi(0, mini(amount, member.definition.max_energy - member.energy))


func request_energy_source(id: String) -> bool:
	if is_party_defeated() or is_completed or pending_interaction != null or has_pending_encounter() or has_pending_arrival():
		return false
	var entity := _reachable_energy_source(id)
	if entity.is_empty():
		return false
	var settings := EnergySourceCatalog.settings(entity["properties"])
	if settings.is_empty():
		return false
	var profile := EnergySourceCatalog.definition(settings["profile_id"])
	var remaining := energy_source_remaining(entity)
	var actors := _living_party_members()
	var select_hero: bool = settings["recipient"] == "hero"
	var choices := {"cancel": "Закрыть"}
	var cards: Array[Dictionary] = []
	var selected := 0
	var has_need := false
	for member in actors:
		var preview := _energy_source_restore_amount(member, int(settings["energy_amount"])) if remaining > 0 else 0
		if preview > 0 and not has_need:
			selected = cards.size()
			has_need = true
		cards.append({"name": member.definition.display_name, "portrait": member.definition.portrait,
			"summary": DescriptionTemplate.resource_amount(member.energy, member.definition.max_energy),
			"can_restore": preview > 0, "energy_preview": preview})
	if remaining > 0 and has_need:
		choices["restore_energy"] = "Восстановить Энергию"
	var status := "\nИсчерпан" if remaining == 0 else ("\nЭнергия полная" if not has_need else "")
	_begin_interaction(PendingInteraction.Kind.ENERGY_SOURCE, {"entity_id": id})
	if select_hero:
		pending_interaction.actors = actors
	_publish_interaction({"activation": "energy_source_choice", "entity_id": id, "title": profile.display_name,
		"icon": profile.icon, "text": "%s · +%d Энергии\nОсталось использований: %d%s" % [EnergySourceCatalog.RECIPIENTS[settings["recipient"]], settings["energy_amount"], remaining, status],
		"choices": choices, "actors": cards, "selected_actor": selected, "select_actor": select_hero and remaining > 0 and has_need, "show_actors": not select_hero and remaining > 0 and has_need})
	last_event_message = ""
	return true


func resolve_pending_energy_source(choice: String, actor_index: int) -> bool:
	if pending_interaction == null or pending_interaction.kind != PendingInteraction.Kind.ENERGY_SOURCE or not pending_interaction.allows(choice, actor_index):
		return false
	var interaction := pending_interaction
	var id: String = interaction.context["entity_id"]
	pending_interaction = null
	_discard_message_event("energy_source_choice", id)
	if choice == "cancel":
		return true
	var entity := _reachable_energy_source(id)
	if entity.is_empty() or is_party_defeated() or is_completed or has_pending_encounter() or has_pending_arrival():
		return false
	var settings := EnergySourceCatalog.settings(entity["properties"])
	var remaining := energy_source_remaining(entity)
	if settings.is_empty() or remaining <= 0:
		return false
	var targets := _living_party_members()
	if settings["recipient"] == "hero":
		if actor_index < 0 or actor_index >= interaction.actors.size() or not targets.has(interaction.actors[actor_index]):
			return false
		targets.assign([interaction.actors[actor_index]])
	var restored: Array[Dictionary] = []
	var lines: PackedStringArray = []
	for member in targets:
		var amount := _energy_source_restore_amount(member, int(settings["energy_amount"]))
		if amount <= 0:
			continue
		member.energy += amount
		restored.append({"hero_id": member.definition.hero_id, "amount": amount})
		lines.append("%s: +%d Энергии (%s)" % [member.definition.display_name, amount, DescriptionTemplate.resource_amount(member.energy, member.definition.max_energy)])
	if restored.is_empty():
		return false
	var record: Dictionary = _energy_sources.get(id, {"capacity": remaining, "remaining": remaining, "applications": []})
	record["remaining"] = remaining - 1
	record["applications"].append(restored)
	_energy_sources[id] = record
	var profile := EnergySourceCatalog.definition(settings["profile_id"])
	lines.append("Осталось использований: %d" % record["remaining"])
	_message_events.append({"activation": "energy_source_result", "entity_id": id, "title": profile.display_name,
		"icon": profile.icon, "text": "\n".join(lines)})
	return true


func has_pending_portal_choice() -> bool:
	return pending_interaction != null and pending_interaction.kind == PendingInteraction.Kind.PORTAL


func _request_portal_choice(cell: Vector2i) -> void:
	var portal: Dictionary = _find_active_entity(cell, "portal_local")
	var icon_id := "gateway"
	if not portal.is_empty():
		var paired: Vector2i = map_data.local_portal_destination(str(portal["id"]))
		if not DungeonMap.valid_arrival_cell(map_data, paired):
			return
		icon_id = str(portal["properties"]["color"])
	else:
		portal = _find_active_entity(cell, "portal")
		if portal.is_empty() or DungeonMap.exit_target_id(portal).is_empty():
			return
	_begin_interaction(PendingInteraction.Kind.PORTAL, {"entity_id": str(portal["id"]), "kind": str(portal["type"]), "cell": cell})
	_publish_interaction({
		"activation": "portal_choice", "entity_id": portal["id"],
		"title": "ПОРТАЛ", "text": "Войти в портал?",
		"icon_type": "portal", "icon_id": icon_id,
		"choices": {"enter_portal": "Войти в портал", "cancel": "Пройти мимо"},
		"select_actor": false
	})


func resolve_pending_portal_choice(choice: String) -> bool:
	if not has_pending_portal_choice() or choice not in ["enter_portal", "cancel"]:
		return false
	var pending: Dictionary = pending_interaction.context.duplicate()
	pending_interaction = null
	_discard_message_event("portal_choice", str(pending["entity_id"]))
	if choice == "cancel" or is_party_defeated() or player_pos != pending["cell"]:
		return false
	var portal: Dictionary = _find_active_entity(player_pos, str(pending["kind"]))
	if portal.is_empty() or portal["id"] != pending["entity_id"]:
		return false
	if portal["type"] == "portal":
		is_completed = not DungeonMap.exit_target_id(portal).is_empty()
		return false
	var destination: Vector2i = map_data.local_portal_destination(str(portal["id"]))
	if not DungeonMap.valid_arrival_cell(map_data, destination):
		return false
	player_pos = destination
	last_event_message = ""
	_trap_result_messages.clear()
	_party_damage_events.clear()
	_trigger_events.clear()
	_activate_traps_at(destination)
	record_casualties()
	if not is_party_defeated():
		_collect_pickups_at(destination)
		_activate_triggers_at(destination)
		_activate_message_at(destination, "enter")
	_refresh_visibility()
	return true


func _advance_movement_effects() -> void:
	steps += 1
	for member in party_members():
		if member == null or member.health <= 0:
			continue
		member.advance_effects()
		for status_event in member.advance_overworld_statuses():
			var label: String = str(status_event.get("label", ""))
			var amount: int = int(status_event.get("damage", 0))
			if amount > 0:
				_record_party_damage(member, amount, str(status_event.get("status_id", "")))
				_append_event_message("%s: %s, -%d HP" % [member.definition.display_name, label, amount])


func loot_depth() -> int:
	if expedition != null and not expedition._active_progression.is_empty():
		return int(expedition._active_progression.reward_depth)
	var configured: Variant = map_data.metadata.get("loot_depth", null) if map_data != null else null
	if typeof(configured) in [TYPE_INT, TYPE_FLOAT]:
		return maxi(int(configured), 0)
	return _stairs_history.size()


func _loot_progress_victories() -> int:
	return int(expedition._active_progression.reward_victories) if expedition != null and not expedition._active_progression.is_empty() else loot_victories


func reward_progression_at(cell: Vector2i) -> Dictionary:
	if map_data == null:
		return {}
	if _reward_progression == null:
		_reward_progression = DungeonRewardProgression.analyze(map_data, _population_instances_by_floor.get(map_data.map_id, {}).get("instances", {}))
	return _reward_progression.context_at(cell)


func _resolve_source_rewards(source: Dictionary) -> Array[Dictionary]:
	var payload := DungeonRewardPayload.from_entity(source)
	if payload == null:
		return []
	var context := reward_progression_at(Vector2i(int(source.get("x", -1)), int(source.get("y", -1)))) if payload.random_mode else {}
	var weight_filter := DungeonRewardProgression.eligible_weights.bind(float(context["quality_ceiling"])) if not context.is_empty() else Callable()
	if expedition != null:
		context["reward_supply"] = expedition._active_progression.get("reward_supply", {})
	var rewards := payload.roll(trap_random, _loot_progress_victories(), loot_depth(), context, weight_filter)
	for index in range(rewards.size()):
		rewards[index] = _materialize_reward(rewards[index], trap_random)
	return rewards


func _materialize_reward(reward: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	return DungeonRewardPayload.materialize(reward, rng, ItemCatalog.LOOT_TABLE.stage_for_victories(_loot_progress_victories()), _allocate_item_instance)


func _open_chest(chest: Dictionary) -> void:
	if hero == null or is_party_defeated() or is_chest_open(chest) or is_entity_removed(chest):
		return
	opened_chests[str(chest["id"])] = true
	var rewards: Array[Dictionary] = _resolve_source_rewards(chest)
	var cell := Vector2i(int(chest["x"]), int(chest["y"]))
	for reward in rewards:
		_receive_reward(reward, cell)
	_activate_message_at(cell, "chest_open", str(chest["id"]), rewards)


func _receive_item(item_id: String, quantity: int, durabilities: Array = [], roll_magic: bool = false, drop_cell: Vector2i = Vector2i(-1, -1), loot_stage: int = -1, rarity_weights: Dictionary = {}) -> int:
	if quantity <= 0 or hero == null or ItemCatalog.get_item(item_id) == null:
		return 0
	var reward: Dictionary = _materialize_reward({"item_id": item_id, "quantity": quantity,
		"durabilities": durabilities, "roll_magic": roll_magic, "loot_stage": loot_stage,
		"rarity_weights": rarity_weights}, trap_random)
	return _receive_reward(reward, drop_cell)


func _store_received_unit(item: ItemDefinition, instance: ItemInstance, bag: Array[String], equipped: Dictionary, shield_layout: Dictionary) -> String:
	var slot_id: String = _free_equipment_slot(item, equipped)
	var location: String
	if not slot_id.is_empty():
		location = "equipment:" + slot_id
		equipped[slot_id] = item.item_id
		if instance != null:
			hero.equipped_instance_ids[slot_id] = instance.instance_id
	else:
		var free: int = bag.find("")
		if free < 0:
			return ""
		location = "bag:%d" % free
		bag[free] = item.item_id
		_bag_quantities[free] = 1
		if instance != null:
			_bag_instance_ids[free] = instance.instance_id
	if instance != null:
		_item_instances[instance.instance_id] = instance
	if _is_shield(item.item_id):
		shield_layout[location] = instance.durability if instance != null else _new_shield_durability(item.item_id)
	return location


func _receive_reward(reward: Dictionary, drop_cell: Vector2i) -> int:
	if drop_cell.x < 0:
		drop_cell = player_pos
	var item_id: String = str(reward["item_id"])
	if item_id == "key_yellow":
		item_id = "key"
	var quantity: int = int(reward["quantity"])
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	if item == null or quantity <= 0 or hero == null:
		return 0
	var instances: Array[ItemInstance] = []
	if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
		var records: Array = reward.get("instances", [])
		if records.size() != quantity:
			return 0
		var seen: Dictionary = _ground_instance_ids()
		for record in records:
			var instance: ItemInstance = ItemInstance.from_dict(record)
			if instance == null or instance.item_id != item_id or seen.has(instance.instance_id) or _item_instances.has(instance.instance_id):
				return 0
			seen[instance.instance_id] = true
			instances.append(instance)
	if item.category == ItemDefinition.Category.CURRENCY:
		gold += quantity
		_observe_adventure_wallet()
		AdventureRaidStatistics.add_gold(_active_raid_statistics(), quantity)
		return quantity
	if item.stackable and item.category != ItemDefinition.Category.EQUIPMENT:
		var added: int = _fill_stack_slots(_inventory_order, _bag_quantities, item, quantity)
		if added > 0:
			_update_carried_count(item_id, added)
		if added < quantity and map_data != null:
			_append_ground_loot(drop_cell, [{"item_id": item_id, "quantity": quantity - added}])
		return added
	var bag: Array[String] = inventory_slot_ids()
	var equipped: Dictionary = _equipment_snapshot(hero)
	var is_shield: bool = _is_shield(item_id)
	var shield_layout: Dictionary = _shield_layout(bag, equipped, hero) if is_shield else {}
	var equipment_changed: bool = false
	var received: int = 0
	var overflow_durabilities: Array = []
	var overflow_instances: Array[Dictionary] = []
	for index in range(quantity):
		var instance: ItemInstance = instances[index] if not instances.is_empty() else null
		var location: String = _store_received_unit(item, instance, bag, equipped, shield_layout)
		if location.is_empty():
			if instance != null:
				overflow_instances.append(instance.to_dict())
			if is_shield:
				overflow_durabilities.append(instance.durability if instance != null else _new_shield_durability(item_id))
			continue
		_record_adventure_unique(instance)
		if location.begins_with("equipment:"):
			equipment_changed = true
		received += 1
	if received > 0:
		carried_items[item_id] = int(carried_items.get(item_id, 0)) + received
		_inventory_order = bag
		_apply_equipment_snapshot(hero, equipped)
		if is_shield:
			_apply_shield_layout(bag, equipped, shield_layout, hero)
			_update_instance_shield_values(shield_layout, hero)
		if equipment_changed:
			hero._recalculate_equipment_stats()
		keys = int(carried_items.get("key", 0))
		potions = int(carried_items.get("potion", 0))
	var overflow: int = quantity - received
	if overflow > 0 and map_data != null:
		var entry: Dictionary = {"item_id": item_id, "quantity": overflow}
		if is_shield:
			entry["durabilities"] = overflow_durabilities
		if not overflow_instances.is_empty():
			entry["instances"] = overflow_instances
		_append_ground_loot(drop_cell, [entry])
	return received


## Боевой пояс: только расходники, применимые к бойцу вне исполнения фазы.
static func is_combat_item(item: ItemDefinition) -> bool:
	if item == null or item.category != ItemDefinition.Category.CONSUMABLE:
		return false
	return item.consumable_effect in [
		ItemDefinition.ConsumableEffect.HEAL,
		ItemDefinition.ConsumableEffect.ENERGY,
		ItemDefinition.ConsumableEffect.ATTACK,
		ItemDefinition.ConsumableEffect.RESIST
	] or (item.consumable_effect == ItemDefinition.ConsumableEffect.NONE and item.healing_amount > 0)


func combat_item_ids() -> Array[String]:
	var result: Array[String] = []
	for key in carried_items:
		var item_id: String = str(key)
		if int(carried_items[item_id]) > 0 and is_combat_item(ItemCatalog.get_item(item_id)):
			result.append(item_id)
	result.sort()
	return result


static func combat_item_unavailable_reason(item: ItemDefinition, participant: BattleParticipant) -> String:
	if not is_combat_item(item):
		return "Предмет нельзя использовать в бою."
	if participant == null or not participant.is_alive():
		return "Герой недоступен."
	if item.consumable_effect in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.NONE] and participant.health >= participant.max_health:
		return "Здоровье уже полное."
	if item.consumable_effect == ItemDefinition.ConsumableEffect.ENERGY and (not participant.energy_enabled or participant.current_energy() >= participant.max_energy):
		return "Энергия уже полная."
	return ""


func has_usable_combat_item(battle: BattleState) -> bool:
	if battle == null:
		return false
	var actor_id: String = battle.combat_item_actor_id()
	if actor_id.is_empty():
		return false
	var actor := battle.get_participant(actor_id)
	for item_id in combat_item_ids():
		if combat_item_unavailable_reason(ItemCatalog.get_item(item_id), actor).is_empty():
			return true
	return false


func use_combat_item(item_id: String, battle: BattleState) -> Dictionary:
	var actor_id: String = battle.combat_item_actor_id() if battle != null else ""
	if actor_id.is_empty():
		return {"used": false, "message": "Сейчас предмет недоступен."}
	var participant := battle.get_participant(actor_id)
	var member: HeroState
	if participant._hero_snapshot != null:
		for candidate in party:
			if candidate.instance_id == participant._hero_snapshot.instance_id:
				member = candidate
				break
	if member == null or member.health <= 0:
		return {"used": false, "message": "Герой недоступен."}
	var definition: ItemDefinition = ItemCatalog.get_item(item_id)
	var reason := combat_item_unavailable_reason(definition, participant)
	if not reason.is_empty():
		return {"used": false, "message": reason}
	var heals := definition.consumable_effect in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.NONE]
	var previous_energy := member.energy
	var previous_health := member.health
	member.energy = participant.current_energy()
	member.health = participant.health
	var outcome: Dictionary = use_item(item_id, member)
	if not outcome.get("used", false):
		member.energy = previous_energy
		member.health = previous_health
		return outcome
	member.health = mini(member.health, participant.max_health)
	if heals:
		outcome["message"] = "+%d HP" % (member.health - participant.health)
	participant.change_energy(member.energy - participant.current_energy())
	participant.sync_consumable_from_hero(member)
	outcome["actor_id"] = actor_id
	if battle.round_combat_active:
		outcome["turn_result"] = battle.complete_round_item_turn(actor_id, definition, str(outcome.get("message", "")))
		participant.commit_hero_result(member)
	else:
		battle.events.append({"type": "item_used", "actor_id": actor_id,
			"item_id": item_id, "message": outcome.get("message", "")})
	return outcome


## Инвентарь лишь запрашивает действие: предметы и здоровье изменяет игровая сессия.
## Снаряжение не расходуется при надевании.
func equip_item(item_id: String) -> bool:
	if hero == null or int(carried_items.get(item_id, 0)) <= 0:
		return false
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
		return false
	var bag: Array[String] = inventory_slot_ids()
	var source: int = bag.find(item_id)
	if source < 0:
		return false
	var slot_id: String = preferred_equipment_slot(source)
	return not slot_id.is_empty() and transfer_inventory_item("bag", source, "equipment", slot_id)


func unequip_item(item_id: String) -> bool:
	if hero == null or item_id.is_empty():
		return false
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		if equipment_item_id(slot_id) == item_id:
			return unequip_equipment_slot(slot_id)
	return false


func unequip_equipment_slot(slot_id: String) -> bool:
	if hero == null or not EquipmentSlotRules.SLOT_IDS.has(slot_id) or equipment_item_id(slot_id).is_empty():
		return false
	var free: int = inventory_slot_ids().find("")
	return free >= 0 and transfer_inventory_item("equipment", slot_id, "bag", free)


func resolve_broken_shield(member: HeroState = null) -> String:
	var owner: HeroState = member if member != null else hero
	if owner == null or owner.last_shield_broken.is_empty():
		return ""
	var item_id := owner.last_shield_broken
	owner.last_shield_broken = ""
	owner.sync_equipped_shield_instance()
	owner._recalculate_equipment_stats()
	owner.health = mini(owner.health, owner.effective_max_health())
	return item_id

## Сообщение используется в самом окне инвентаря, не как всплывающий игровой диалог.
func use_item(item_id: String, recipient: HeroState = null, bag_index: int = -1) -> Dictionary:
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	if item == null or int(carried_items.get(item_id, 0)) <= 0:
		return {"used": false, "message": "Этого предмета нет в рюкзаке."}
	if hero == null:
		return {"used": false, "message": "Герой недоступен."}
	var chosen: HeroState = recipient if recipient != null else hero
	if not party.has(chosen) or chosen.health <= 0:
		return {"used": false, "message": "Герой недоступен."}
	if bag_index >= 0 and (bag_index >= _inventory_order.size() or _inventory_order[bag_index] != item_id or _bag_quantities[bag_index] <= 0):
		return {"used": false, "message": "Этого предмета нет в рюкзаке."}
	var result: Dictionary = chosen.apply_potion(item)
	if bool(result.get("used", false)):
		_remove_carried_item(item_id, 1, bag_index)
		AdventureRaidStatistics.add_hero(_active_raid_statistics(), chosen, "potions_used")
		if map_data != null:
			_refresh_visibility()
	return result


func _remove_carried_item(item_id: String, quantity: int, preferred_index: int = -1) -> bool:
	var current: int = int(carried_items.get(item_id, 0))
	if quantity <= 0 or current < quantity:
		return false
	var bag: Array[String] = inventory_slot_ids()
	var indices: Array[int] = []
	var available: int = 0
	if preferred_index >= 0:
		if preferred_index >= bag.size() or bag[preferred_index] != item_id:
			return false
		indices.append(preferred_index)
		available += _bag_quantities[preferred_index]
	for index in range(bag.size()):
		if index != preferred_index and bag[index] == item_id:
			indices.append(index)
			available += _bag_quantities[index]
	if available < quantity:
		return false
	var shield_layout: Dictionary = _shield_layout(bag, _equipment_snapshot(hero), hero) if hero != null and _is_shield(item_id) else {}
	var remaining: int = quantity
	for index in indices:
		var removed: int = mini(remaining, _bag_quantities[index])
		_bag_quantities[index] -= removed
		remaining -= removed
		if _bag_quantities[index] == 0:
			bag[index] = ""
			_item_instances.erase(_bag_instance_ids[index])
			_bag_instance_ids[index] = ""
			shield_layout.erase("bag:%d" % index)
		if remaining == 0:
			break
	_inventory_order = bag
	_update_carried_count(item_id, -quantity)
	if _is_shield(item_id) and hero != null:
		_apply_shield_layout(bag, _equipment_snapshot(hero), shield_layout, hero)
		_update_instance_shield_values(shield_layout, hero)
	return true


func _collect_pickups_at(cell: Vector2i) -> void:
	for entity in map_data.entities_at(cell.x, cell.y):
		if is_entity_removed(entity):
			continue
		var item_id: String = str(entity.get("type", ""))
		var item := ItemCatalog.get_item(item_id)
		if item == null:
			continue
		var quantity: int = ItemCatalog.quantity_for_entity(entity)
		var received: int = _receive_item(item_id, quantity)
		removed_entities[str(entity["id"])] = true
		if received > 0:
			var pickup_message := "Получено: %s ×%d" % [item.display_name, received]
			_append_event_message(pickup_message)


func set_debug_open_map(enabled: bool) -> void:
	if debug_open_map == enabled:
		return
	debug_open_map = enabled
	if not enabled:
		if _revealed_before_debug_open_map.size() == revealed.size():
			revealed = _revealed_before_debug_open_map.duplicate(true)
		_revealed_before_debug_open_map.clear()
	_refresh_visibility()


func _refresh_visibility() -> void:
	_discover_adjacent_secret_doors()
	_refresh_secret_regions()
	var radius: int = VISION_RADIUS + (hero.vision_bonus if hero != null and hero.has_vision_effect() else 0)
	var bounds := Rect2i(player_pos - Vector2i(radius, radius), Vector2i.ONE * (2 * radius + 1))
	bounds = bounds.intersection(Rect2i(0, 0, map_data.width, map_data.height))
	if debug_open_map:
		if not _debug_visibility_applied:
			_revealed_before_debug_open_map = revealed.duplicate(true)
			for y in range(map_data.height):
				visible[y].fill(true)
				revealed[y].fill(true)
			_debug_visibility_applied = true
		for y in range(bounds.position.y, bounds.end.y):
			for x in range(bounds.position.x, bounds.end.x):
				if not _is_secret_region_hidden(Vector2i(x, y)):
					_revealed_before_debug_open_map[y][x] = true
		return
	if _debug_visibility_applied:
		for y in range(map_data.height):
			visible[y].fill(false)
		_debug_visibility_applied = false
	else:
		for y in range(_visible_bounds.position.y, _visible_bounds.end.y):
			for x in range(_visible_bounds.position.x, _visible_bounds.end.x):
				visible[y][x] = false
	_visible_bounds = bounds
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			if not _is_secret_region_hidden(Vector2i(x, y)):
				visible[y][x] = true
				revealed[y][x] = true


func _claim_exit_reward(stairs: Dictionary) -> void:
	var entity_id: String = str(stairs["id"])
	if claimed_exit_rewards.has(entity_id):
		return
	claimed_exit_rewards[entity_id] = true
	var rewards: Array[Dictionary] = _resolve_source_rewards(stairs)
	for reward in rewards:
		_receive_reward(reward, player_pos)
	if not rewards.is_empty():
		_message_events.append({"text": "Награда за прохождение подземелья", "activation": "exit_reward", "loot": rewards})


func _adventure_boss_defeated() -> bool:
	if expedition == null or expedition._active_progression.is_empty() or str(expedition._active_progression.boss_id).is_empty():
		return true
	if map_data == null:
		return false
	var id := AdventureBossEncounter.entity_id(_floor_generation_seed(_population_run_seed, map_data.map_id, "boss"))
	return _population_instances_by_floor.get(map_data.map_id, {}).get("instances", {}).has(id) and removed_entities.has(id)


func _valid_adventure_context() -> bool:
	if expedition == null or not campaign_id.is_empty() or not ExpeditionState.valid_stage(expedition.stage):
		return false
	if adventure_profile == null or not expedition._difficulty_matches_history() or (not expedition.needs_difficulty() and adventure_profile.difficulty_settings.profile(expedition.difficulty_id) == null):
		return false
	var pending_ids := expedition._pending_hires.keys()
	for member in party:
		if member.health > 0:
			pending_ids.erase(member.instance_id)
	if not pending_ids.is_empty() or (expedition.stage != ExpeditionState.HIRE and not expedition._pending_hires.is_empty()):
		return false
	if not ExpeditionFlow._shop_disjoint(self, expedition.shop_snapshot()):
		return false
	if not expedition._generation.is_empty():
		var job := expedition._generation
		if not ExpeditionPreparation.valid_input(job, expedition.expedition_id, expedition.selected_map_id, expedition.selected_difficulty_id, expedition.next_raid_number) or int(job.seed) != _population_run_seed:
			return false
	if expedition.stage == ExpeditionState.RESULT:
		if not is_party_defeated() or fallen_heroes.is_empty():
			return false
	elif expedition.stage != ExpeditionState.HIRE and is_party_defeated():
		return false
	elif expedition.stage == ExpeditionState.HIRE and party.is_empty() and (not fallen_heroes.is_empty() or expedition.completed_count > 0):
		return false
	if map_data == null:
		if expedition.stage == ExpeditionState.CREDIT:
			return expedition.is_compact_credit() and is_completed and _floor_states.is_empty() and _stairs_history.is_empty() and fallen_heroes.is_empty() and fallen_hero_locations.is_empty() and _adventure_safe_boundary()
		return expedition.stage not in [ExpeditionState.EXPLORATION, ExpeditionState.CREDIT, ExpeditionState.RESULT] and _floor_states.is_empty() and _stairs_history.is_empty() and not is_completed
	if not expedition._active_progression.is_empty():
		var population: Dictionary = _population_instances_by_floor.get(map_data.map_id, {})
		var boss_seed := _floor_generation_seed(_population_run_seed, map_data.map_id, "boss")
		if not AdventureBossEncounter.matches(population, map_data, expedition._active_progression.boss_id, boss_seed) or (is_completed and not _adventure_boss_defeated()):
			return false
	if is_completed and not _adventure_terminal_exit_available():
		return false
	if expedition.stage == ExpeditionState.CREDIT and not is_completed:
		return false
	return expedition.stage in [ExpeditionState.EXPLORATION, ExpeditionState.CREDIT, ExpeditionState.RESULT] and map_data.map_id == expedition.selected_map_id and _floor_states.is_empty() and _stairs_history.is_empty()


func progress_snapshot() -> Dictionary:
	if (has_pending_encounter() and active_combat == null) or (has_pending_arrival() and not _checkpoint_after_arrival):
		return {}
	var adventure := _playthrough_category == PlaythroughCategory.ADVENTURE
	if adventure:
		if not _valid_adventure_context():
			return {}
	elif _playthrough_category != PlaythroughCategory.CAMPAIGN or map_data == null or is_party_defeated() or (is_completed and current_exit().is_empty()):
		return {}
	if active_combat == null:
		for member in party:
			if member.health <= 0:
				return {}
	var party_data: Dictionary = party_state_snapshot()
	if party_data.is_empty():
		return {}
	var floors_data: Dictionary = {}
	var floor_snapshots := visited_floor_snapshots()
	for map_id in floor_snapshots:
		var snapshot: Dictionary = floor_snapshots[map_id]
		var source_map: DungeonMap = known_map(str(map_id))
		if source_map == null:
			return {}
		if not snapshot.has("monster_movement"):
			var legacy_records: Dictionary = {}
			for entity in source_map.entities:
				if entity.get("type") == "monster" and not snapshot.get("removed", {}).has(str(entity["id"])):
					var id := str(entity["id"])
					var spawn := Vector2i(int(entity["x"]), int(entity["y"]))
					legacy_records[id] = MonsterMovementState.new(str(map_id), id, spawn).to_snapshot()
			snapshot["monster_movement"] = legacy_records
			snapshot["monster_tick"] = 0.0
		var encoded: Dictionary = ProgressSnapshotCodec.encode_floor(snapshot)
		encoded["map_signature"] = ProgressSnapshotCodec.map_signature(source_map)
		floors_data[str(map_id)] = encoded
	var result: Dictionary = {
		"version": ProgressSnapshotCodec.FORMAT_VERSION,
		"playthrough_category": _playthrough_category,
		"campaign_id": campaign_id,
		"current_map_id": map_data.map_id if map_data != null else "",
		"party": party_data,
		"floors": floors_data,
		"ground_loot_counter": _ground_loot_counter,
		"stairs_history": _stairs_history.duplicate(true),
		"monster_random": {"seed": str(_monster_rng.seed), "state": str(_monster_rng.state)} if _monster_rng_initialized else {},
		"population_run_seed": str(_population_run_seed)
	}
	var action_state := ExplorationCheckpoint.encode(self) if map_data != null else {}
	if not action_state.is_empty():
		result["action_state"] = action_state
	if adventure:
		adventure_statistics()
		result["expedition"] = expedition.to_snapshot()
		result["is_completed"] = is_completed
	elif campaign_id.is_empty() and not _party_start_map_id.is_empty():
		result["party_start_map_id"] = _party_start_map_id
	return result


static func from_progress_snapshot(snapshot: Variant, maps_by_id: Dictionary, campaigns: Dictionary = {}) -> GameSession:
	if not (snapshot is Dictionary) or not ProgressSnapshotCodec._is_integer(snapshot.get("version")):
		return null
	var category: Variant = snapshot.get("playthrough_category", PlaythroughCategory.CAMPAIGN)
	if not category is String or not PlaythroughCategory.is_persistent(category):
		return null
	var adventure: bool = category == PlaythroughCategory.ADVENTURE
	var version: int = int(snapshot["version"])
	if version not in [ProgressSnapshotCodec.FORMAT_VERSION, ProgressSnapshotCodec.ACTION_FORMAT_VERSION, ProgressSnapshotCodec.EXPEDITION_FORMAT_VERSION, ProgressSnapshotCodec.TRAP_SETTINGS_FORMAT_VERSION, ProgressSnapshotCodec.TRAP_FORMAT_VERSION, ProgressSnapshotCodec.REWARD_FORMAT_VERSION, ProgressSnapshotCodec.POPULATION_FORMAT_VERSION, ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION, ProgressSnapshotCodec.ITEM_FORMAT_VERSION, ProgressSnapshotCodec.PREVIOUS_FORMAT_VERSION, ProgressSnapshotCodec.LEGACY_FORMAT_VERSION]:
		return null
	if version == ProgressSnapshotCodec.LEGACY_FORMAT_VERSION and snapshot.has("campaign_id"):
		return null
	if version != ProgressSnapshotCodec.LEGACY_FORMAT_VERSION and typeof(snapshot.get("campaign_id")) != TYPE_STRING:
		return null
	if version >= ProgressSnapshotCodec.ITEM_FORMAT_VERSION and not (snapshot.get("party") is Dictionary and snapshot["party"].has("item_instances")):
		return null
	if version >= ProgressSnapshotCodec.EXPEDITION_FORMAT_VERSION and not _valid_current_party_snapshot(snapshot.get("party")):
		return null
	if snapshot.has("action_state") and version < ProgressSnapshotCodec.ACTION_FORMAT_VERSION:
		return null
	var expedition_state: ExpeditionState
	if adventure:
		if version < ProgressSnapshotCodec.EXPEDITION_FORMAT_VERSION or snapshot.get("campaign_id") != "" or not snapshot.get("is_completed") is bool or snapshot.has("party_start_map_id"):
			return null
		expedition_state = ExpeditionState.from_snapshot(snapshot.get("expedition"))
		if expedition_state == null:
			return null
	elif snapshot.has("expedition"):
		return null
	var monster_random: Variant = snapshot.get("monster_random", null if version >= ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION else {})
	if not ProgressSnapshotCodec.valid_monster_random(monster_random):
		return null
	if (version >= ProgressSnapshotCodec.POPULATION_FORMAT_VERSION or snapshot.has("population_run_seed")) and not ProgressSnapshotCodec.valid_random_integer(snapshot.get("population_run_seed")):
		return null
	if not snapshot.get("current_map_id") is String or not snapshot.get("floors") is Dictionary or not snapshot.get("party") is Dictionary:
		return null
	var current_id: String = snapshot["current_map_id"]
	var floors_data: Dictionary = snapshot["floors"]
	if adventure:
		if not snapshot.get("stairs_history") is Array or not snapshot.stairs_history.is_empty():
			return null
		if current_id.is_empty():
			if snapshot.has("action_state"):
				return null
			return _restore_adventure_preparation(snapshot, expedition_state)
		var selected := expedition_state.selected_map()
		if selected == null or selected.map_id != current_id or floors_data.size() != 1:
			return null
		maps_by_id = {current_id: selected}
		campaigns = {}
	if current_id.is_empty() or not floors_data.has(current_id):
		return null
	var saved_campaign_id: String = str(snapshot.get("campaign_id", ""))
	var owners: Dictionary = {}
	for campaign_key in campaigns:
		var listed: Variant = campaigns[campaign_key]
		if not (listed is CampaignDefinition) or listed.campaign_id != campaign_key or not listed.has_valid_maps(maps_by_id):
			return null
		for member_id in listed.map_ids:
			if owners.has(member_id):
				return null
			owners[member_id] = campaign_key
	if version == ProgressSnapshotCodec.LEGACY_FORMAT_VERSION:
		var inferred_id: String = str(owners.get(current_id, ""))
		for floor_id in floors_data:
			if str(owners.get(floor_id, "")) != inferred_id:
				return null
		saved_campaign_id = inferred_id
	elif not saved_campaign_id.is_empty():
		if not campaigns.has(saved_campaign_id):
			return null
	elif owners.has(current_id):
		return null
	var allowed: Dictionary = {}
	if not saved_campaign_id.is_empty():
		var saved_campaign: CampaignDefinition = campaigns[saved_campaign_id]
		for member_id in saved_campaign.map_ids:
			allowed[member_id] = true
	for floor_id in floors_data:
		if not (floor_id is String):
			return null
		if not saved_campaign_id.is_empty() and not allowed.has(floor_id):
			return null
		if saved_campaign_id.is_empty() and owners.has(floor_id):
			return null
	var counter_value: Variant = snapshot.get("ground_loot_counter")
	if not ProgressSnapshotCodec._is_integer(counter_value) or int(counter_value) < 0:
		return null
	var history_data: Variant = snapshot.get("stairs_history")
	if not (history_data is Array):
		return null
	var restored_history: Array[Dictionary] = []
	for record in history_data:
		if not (record is Dictionary):
			return null
		if typeof(record.get("from")) != TYPE_STRING or typeof(record.get("to")) != TYPE_STRING:
			return null
		var from_id: String = str(record["from"])
		var to_id: String = str(record["to"])
		if not maps_by_id.has(from_id) or not maps_by_id.has(to_id) or not (maps_by_id[from_id] is DungeonMap) or not (maps_by_id[to_id] is DungeonMap):
			return null
		if not saved_campaign_id.is_empty() and (not allowed.has(from_id) or not allowed.has(to_id)):
			return null
		var normalized: Dictionary = {"from": from_id, "to": to_id}
		if record.has("from_cell"):
			var coords: Variant = record["from_cell"]
			if not (coords is Array) or coords.size() != 2 or not ProgressSnapshotCodec._is_integer(coords[0]) or not ProgressSnapshotCodec._is_integer(coords[1]):
				return null
			normalized["from_cell"] = [int(coords[0]), int(coords[1])]
		if record.has("from_exit_id"):
			if typeof(record["from_exit_id"]) != TYPE_STRING or str(record["from_exit_id"]).is_empty():
				return null
			normalized["from_exit_id"] = record["from_exit_id"]
		restored_history.append(normalized)
	var restored_floors: Dictionary = {}
	for raw_map_id in floors_data:
		if typeof(raw_map_id) != TYPE_STRING or not maps_by_id.has(raw_map_id) or not (maps_by_id[raw_map_id] is DungeonMap):
			return null
		var map_ref: DungeonMap = maps_by_id[raw_map_id]
		if (adventure and map_ref.find_entity_position("merchant") != Vector2i(-1, -1)) or map_ref.map_id != raw_map_id or not DungeonMap.valid_arrival_cell(map_ref, map_ref.find_entity_position("player_spawn")):
			return null
		var raw_floor: Variant = floors_data[raw_map_id]
		if not (raw_floor is Dictionary) or (version < ProgressSnapshotCodec.FORMAT_VERSION and raw_floor.has("merchant_shop")):
			return null
		if raw_floor.has("map_signature"):
			if typeof(raw_floor["map_signature"]) != TYPE_STRING or not ProgressSnapshotCodec.matches_map_signature(map_ref, str(raw_floor["map_signature"]), version >= ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION):
				return null
		var runtime_map: DungeonMap = map_ref.copy_for_play()
		if runtime_map == null or typeof(raw_floor.get("sliding_plates_shifted", false)) != TYPE_BOOL:
			return null
		if bool(raw_floor.get("sliding_plates_shifted", false)) and runtime_map.switch_sliding_plates({}).is_empty():
			return null
		var floor_data: Dictionary = ProgressSnapshotCodec.decode_floor(raw_floor, runtime_map, version >= ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION, version >= ProgressSnapshotCodec.POPULATION_FORMAT_VERSION, version >= ProgressSnapshotCodec.REWARD_FORMAT_VERSION, version >= ProgressSnapshotCodec.TRAP_FORMAT_VERSION, version >= ProgressSnapshotCodec.TRAP_SETTINGS_FORMAT_VERSION)
		if floor_data.is_empty():
			return null
		runtime_map = DungeonTrapSessionLayout.materialize(runtime_map, floor_data.generated_traps)
		if runtime_map == null:
			return null
		floor_data["map"] = runtime_map
		restored_floors[raw_map_id] = floor_data
	for record in restored_history:
		if not restored_floors.has(record["from"]) or not restored_floors.has(record["to"]):
			return null
		var origin: Dictionary = restored_floors[record["from"]]
		var origin_map: DungeonMap = origin["map"]
		var cell: Vector2i = _history_origin(record, origin["position"])
		if not _matching_return_stair(origin_map, cell, str(record.get("from_exit_id", "")), str(record["to"])):
			return null
		if not _return_cell_is_open(origin_map, cell, origin["removed"]):
			return null
		if not record.has("from_cell"):
			record["from_cell"] = [cell.x, cell.y]
		if not record.has("from_exit_id"):
			for entity in origin_map.entities_at(cell.x, cell.y):
				if str(entity.get("type", "")) == "stairs_down" and DungeonMap.exit_target_id(entity) == str(record["to"]):
					record["from_exit_id"] = str(entity["id"])
					break
	var ground_ids: Dictionary = {}
	for floor_id in restored_floors:
		for container in restored_floors[floor_id]["ground_loot"]:
			var container_id: String = str(container["id"])
			if ground_ids.has(container_id):
				return null
			ground_ids[container_id] = true
			if container_id.begins_with("ground_"):
				var counter_text: String = container_id.trim_prefix("ground_")
				if not counter_text.is_valid_int() or int(counter_text) > int(counter_value):
					return null
	var session := GameSession.new(category)
	if adventure:
		session.expedition = expedition_state
		session.adventure_profile = AdventureProfile.default_profile()
		if session.adventure_profile == null:
			return null
		session.is_completed = snapshot.is_completed
	var current: Dictionary = restored_floors[current_id]
	session.map_data = current["map"]
	var starting_id: String = current_id
	if not saved_campaign_id.is_empty():
		starting_id = (campaigns[saved_campaign_id] as CampaignDefinition).start_map_id
	elif snapshot.has("party_start_map_id"):
		if not (snapshot["party_start_map_id"] is String) or not restored_floors.has(snapshot["party_start_map_id"]):
			return null
		starting_id = snapshot["party_start_map_id"]
	elif not restored_history.is_empty():
		starting_id = str(restored_history[0]["from"])
	var starting_map: DungeonMap = maps_by_id.get(starting_id) as DungeonMap
	if starting_map == null:
		return null
	session._party_start_map_id = starting_id
	session._party_rules = HeroPartyRules.new() if adventure else HeroPartyRules.from_metadata(starting_map.metadata)
	if session._party_rules == null:
		return null
	session.player_pos = current["position"]
	session._ground_loot_counter = int(counter_value)
	for container in current["ground_loot"]:
		session._add_ground_container(container.duplicate(true))
	var action_state: Variant = snapshot.get("action_state", {})
	if not action_state is Dictionary or not session.restore_party_state(snapshot["party"], action_state.has("encounter")):
		return null
	var known_instance_ids: Dictionary = {}
	for instance_id in session._item_instances:
		known_instance_ids[instance_id] = true
	var all_ground: Array = session._ground_loot_containers.duplicate()
	for floor_id in restored_floors:
		if floor_id != current_id:
			all_ground.append_array(restored_floors[floor_id]["ground_loot"])
	for container in all_ground:
		for entry in container["loot"]:
			for raw_instance in entry.get("instances", []):
				var instance: ItemInstance = ItemInstance.from_dict(raw_instance)
				if instance == null or known_instance_ids.has(instance.instance_id):
					return null
				var number_text: String = instance.instance_id.trim_prefix("item_")
				if not instance.instance_id.begins_with("item_") or not number_text.is_valid_int() or int(number_text) < 1 or int(number_text) > session._next_item_instance_number:
					return null
				known_instance_ids[instance.instance_id] = true
	for floor_id in restored_floors:
		var shop: Dictionary = restored_floors[floor_id].get("merchant_shop", {})
		if shop.is_empty():
			continue
		if adventure or int(shop.seed) != _floor_generation_seed(int(snapshot.get("population_run_seed", str(session.trap_random.seed))), str(floor_id), "merchant") or not CampaignMerchant.valid_instances(shop, known_instance_ids, session._next_item_instance_number):
			return null
	var fallen_containers: Dictionary = {}
	for floor_id in restored_floors:
		for container in restored_floors[floor_id]["ground_loot"]:
			if not container.has("fallen_instance_id"):
				continue
			var id: String = container["fallen_instance_id"]
			if fallen_containers.has(id):
				return null
			var matched := false
			for location in session.fallen_hero_locations:
				var member: HeroState = location["hero"]
				if member.instance_id == id and member.definition.hero_id == container["hero_id"] and location["map_id"] == floor_id and location["position"] == Vector2i(int(container["x"]), int(container["y"])):
					matched = true
					break
			if not matched:
				return null
			fallen_containers[id] = true
	for container in all_ground:
		for entry in container["loot"]:
			session._materialize_legacy_ground_entry(entry)
	for location in session.fallen_hero_locations:
		var floor_id: String = location["map_id"]
		if not restored_floors.has(floor_id):
			return null
		var floor_map: DungeonMap = restored_floors[floor_id]["map"]
		var cell: Vector2i = location["position"]
		if not floor_map.was_possible_floor(cell):
			return null
	session._population_run_seed = int(snapshot.get("population_run_seed", str(session.trap_random.seed)))
	for floor_id in restored_floors:
		var floor: Dictionary = restored_floors[floor_id]
		session._trap_layouts_by_floor[floor_id] = floor.generated_traps
		session._population_instances_by_floor[floor_id] = _restore_population(floor["map"], floor.get("population", {}))
		session._reward_instances_by_floor[floor_id] = _restore_generated_rewards(floor["generated_rewards"])
	session._floor_states = restored_floors.duplicate()
	session._floor_states.erase(current_id)
	session._stairs_history = restored_history
	session.claimed_exit_rewards = current["exit_rewards"].duplicate(true)
	session.removed_entities = current["removed"].duplicate(true)
	session.opened_chests = current["chests"].duplicate(true)
	session._energy_sources = current["energy_sources"].duplicate(true)
	session._merchant_shop = current.get("merchant_shop", {}).duplicate(true)
	session.disarmed_traps = current["traps"].duplicate(true)
	session.revealed_traps = current["revealed_traps"].duplicate(true)
	session.discovered_secret_doors = current.get("discovered_secret_doors", {}).duplicate(true)
	session.discharged_traps = current["discharged_traps"].duplicate(true)
	session.failed_trap_disarms = current["failed_trap_disarms"].duplicate(true)
	session.activated_triggers = current["triggers"].duplicate(true)
	session.shown_messages = current["messages"].duplicate(true)
	if not monster_random.is_empty():
		session._monster_rng.seed = int(monster_random["seed"])
		session._monster_rng.state = int(monster_random["state"])
		session._monster_rng_initialized = true
	session._monster_tick_accumulator = float(current.get("monster_tick", 0.0))
	session._restore_monster_states(current.get("monster_movement", {}))
	session._init_masks()
	session.revealed = current["revealed"].duplicate(true)
	session._refresh_visibility()
	if not saved_campaign_id.is_empty() and not session.set_campaign(campaigns[saved_campaign_id]):
		return null
	if not action_state.is_empty() and not ExplorationCheckpoint.restore(session, action_state):
		return null
	if adventure:
		var members: Array[HeroState] = session.party + session.fallen_heroes
		if expedition_state._raid_statistics.is_empty():
			if expedition_state.stage != ExpeditionState.CREDIT:
				expedition_state._raid_statistics = AdventureRaidStatistics.begin(current_id, members, session.steps, true)
		else:
			var counters := expedition_state._raid_statistics
			if counters.heroes.size() != members.size() or int(counters.steps_at_start) > session.steps:
				return null
			for member in members:
				if not counters.heroes.has(member.instance_id) or counters.heroes[member.instance_id].hero_id != member.definition.hero_id:
					return null
	if adventure and (not session._valid_adventure_context() or session.is_completed != snapshot.is_completed):
		return null
	if adventure and expedition_state.stage == ExpeditionState.CREDIT:
		session._compact_credited_world()
	ItemCatalog.prepare()
	LootProfileCatalog.prepare()
	return session


static func _valid_current_party_snapshot(data: Variant) -> bool:
	if not data is Dictionary or not ProgressSnapshotCodec._is_integer(data.get("gold")) or int(data.gold) < 0:
		return false
	for field in ["active_heroes", "fallen_heroes"]:
		if not data.get(field) is Array:
			return false
		for member in data[field]:
			if not member is Dictionary or not PlaythroughIdentity.is_valid(member.get("instance_id"), "hero_") or member.has("gold"):
				return false
	return true


static func _restore_adventure_preparation(snapshot: Dictionary, state: ExpeditionState) -> GameSession:
	var credited := state.is_compact_credit()
	if not snapshot.floors.is_empty() or snapshot.is_completed != credited or not ProgressSnapshotCodec._is_integer(snapshot.get("ground_loot_counter")) or int(snapshot.ground_loot_counter) < 0:
		return null
	var session := GameSession.new(PlaythroughCategory.ADVENTURE)
	session.is_completed = credited
	session.expedition = state
	session.adventure_profile = AdventureProfile.default_profile()
	if session.adventure_profile == null or not session.restore_party_state(snapshot.party):
		return null
	session._ground_loot_counter = int(snapshot.ground_loot_counter)
	session._population_run_seed = int(snapshot.population_run_seed)
	if not snapshot.monster_random.is_empty():
		session._monster_rng.seed = int(snapshot.monster_random.seed)
		session._monster_rng.state = int(snapshot.monster_random.state)
		session._monster_rng_initialized = true
	if not snapshot.expedition.has("pending_hires") and state.stage == ExpeditionState.HIRE and state.completed_count == 0 and state.offer_request().is_empty() and not state.has_offers() and state.selected_map_id.is_empty():
		var pending := {}
		var remaining := session.adventure_profile.starting_gold
		for member in session.party:
			var price := session.adventure_profile.hire_price(member.definition.hero_id)
			if price < 0 or price > remaining:
				remaining = -1
				break
			remaining -= price
			pending[member.instance_id] = price
		if remaining == session.gold:
			state._pending_hires = pending
	if state.stage == ExpeditionState.OFFERS and not state._ensure_offer_request(session.adventure_profile):
		return null
	if not credited and not snapshot.expedition.has("generation") and not state.selected_map_id.is_empty():
		state._generation = ExpeditionPreparation.create(session, state.selected_map(), state.selected_difficulty_id)
	if (state.stage == ExpeditionState.PREPARATION and state._generation.is_empty()) or not session._valid_adventure_context():
		return null
	if state.stage == ExpeditionState.HIRE and (state.has_offers() or not state.offer_request().is_empty()):
		if session.is_party_defeated() or not state._transition(ExpeditionState.SELECTION if state.has_offers() else ExpeditionState.OFFERS):
			return null
		if state.stage == ExpeditionState.OFFERS and not state._ensure_offer_request(session.adventure_profile):
			return null
	if state.stage == ExpeditionState.SELECTION and not state.selected_map_id.is_empty():
		if state._generation.is_empty() or not state._transition(ExpeditionState.PREPARATION):
			return null
	return session


func _developer_loadout_allowed() -> bool:
	return DeveloperMode.is_enabled() and is_editor_test and hero != null


func developer_can_remove_item(kind: String, slot: Variant) -> bool:
	if not _developer_loadout_allowed():
		return false
	var item_id := ""
	if kind == "bag" and typeof(slot) == TYPE_INT and int(slot) >= 0 and int(slot) < _inventory_order.size():
		item_id = _inventory_order[int(slot)]
	elif kind == "equipment" and EquipmentSlotRules.SLOT_IDS.has(str(slot)):
		item_id = equipment_item_id(str(slot))
	var item := ItemCatalog.get_item(item_id)
	return item != null and item.category != ItemDefinition.Category.QUEST and not ItemCatalog.STARTER_ONLY_EQUIPMENT_IDS.has(item.item_id)


func developer_remove_bag_slot(index: int) -> bool:
	return developer_remove_item("bag", index)


func developer_remove_item(kind: String, slot: Variant) -> bool:
	if not developer_can_remove_item(kind, slot):
		return false
	var member := _inventory_equipment_member()
	if kind == "bag":
		return _remove_carried_item(_inventory_order[int(slot)], _bag_quantities[int(slot)], int(slot))
	var equipped := _equipment_snapshot(member)
	var item_id := str(equipped[str(slot)])
	_item_instances.erase(equipment_instance_id(str(slot), member))
	member.equipped_instance_ids.erase(str(slot))
	equipped[str(slot)] = ""
	_apply_equipment_snapshot(member, equipped)
	_update_carried_count(item_id, -1)
	_refresh_inventory_equipment(member)
	return true


func _refresh_inventory_equipment(member: HeroState) -> void:
	var layout: Dictionary = {}
	for index in _bag_instance_ids.size():
		var instance := item_instance(_bag_instance_ids[index])
		if instance != null and _is_shield(instance.item_id):
			layout["bag:%d" % index] = instance.durability
	for slot_id in member.equipped_instance_ids:
		var instance := item_instance(equipment_instance_id(slot_id, member))
		if instance != null and _is_shield(instance.item_id):
			layout["equipment:%s" % slot_id] = instance.durability
	_apply_shield_layout(_inventory_order, _equipment_snapshot(member), layout, member)
	member._recalculate_equipment_stats()
	member.health = mini(member.health, member.effective_max_health())


func _developer_unequip_plan() -> Dictionary:
	if not _developer_loadout_allowed():
		return {}
	var member := _inventory_equipment_member()
	var bag := inventory_slot_ids()
	var quantities := _bag_quantities.duplicate()
	var ids := _bag_instance_ids.duplicate()
	var equipped := _equipment_snapshot(member)
	var moved := false
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id := str(equipped[slot_id])
		if item_id.is_empty():
			continue
		var index := bag.find("")
		var instance := item_instance(equipment_instance_id(slot_id, member))
		if index < 0 or instance == null or instance.item_id != item_id:
			return {}
		bag[index] = item_id
		quantities[index] = 1
		ids[index] = instance.instance_id
		equipped[slot_id] = ""
		moved = true
	return {"bag": bag, "quantities": quantities, "ids": ids, "equipment": equipped} if moved else {}


func developer_can_unequip_all() -> bool:
	return not _developer_unequip_plan().is_empty()


func developer_unequip_all() -> bool:
	var plan := _developer_unequip_plan()
	if plan.is_empty():
		return false
	var member := _inventory_equipment_member()
	_inventory_order = plan["bag"]
	_bag_quantities = plan["quantities"]
	_bag_instance_ids = plan["ids"]
	member.equipped_instance_ids.clear()
	_apply_equipment_snapshot(member, plan["equipment"])
	_refresh_inventory_equipment(member)
	return true


func _developer_clear_bag_slots() -> Array[int]:
	var indices: Array[int] = []
	if not _developer_loadout_allowed():
		return indices
	for index in _inventory_order.size():
		if developer_can_remove_item("bag", index):
			indices.append(index)
	return indices


func developer_can_clear_bag() -> bool:
	return not _developer_clear_bag_slots().is_empty()


func developer_clear_bag() -> bool:
	var indices := _developer_clear_bag_slots()
	if indices.is_empty():
		return false
	for index in indices:
		_update_carried_count(_inventory_order[index], -_bag_quantities[index])
		_item_instances.erase(_bag_instance_ids[index])
		_bag_instance_ids[index] = ""
		_inventory_order[index] = ""
		_bag_quantities[index] = 0
	_refresh_inventory_equipment(_inventory_equipment_member())
	return true


func _developer_reset_equipment_plan() -> Dictionary:
	if not _developer_loadout_allowed():
		return {}
	var member := _inventory_equipment_member()
	var starting := _equipment_snapshot(HeroState.new(member.definition))
	if not _can_equip_layout(starting):
		return {}
	var previous := _equipment_snapshot(member)
	var bag := inventory_slot_ids()
	var quantities := _bag_quantities.duplicate()
	var bag_ids := _bag_instance_ids.duplicate()
	var remaining := member.equipped_instance_ids.duplicate()
	var equipped_ids: Dictionary = {}
	var created: Array[ItemInstance] = []
	var removed: Array[ItemInstance] = []
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id := str(starting[slot_id])
		if item_id.is_empty():
			continue
		if ItemCatalog.STARTER_ONLY_EQUIPMENT_IDS.has(item_id):
			if str(previous[slot_id]) == item_id and remaining.has(slot_id):
				equipped_ids[slot_id] = remaining[slot_id]
				remaining.erase(slot_id)
				continue
			var index := bag.find(item_id)
			if index >= 0:
				var instance := item_instance(bag_ids[index])
				if instance == null or instance.item_id != item_id:
					return {}
				equipped_ids[slot_id] = instance.instance_id
				bag[index] = ""
				bag_ids[index] = ""
				quantities[index] = 0
				continue
		var instance := ItemInstance.create("item_%d" % (_next_item_instance_number + created.size() + 1), ItemCatalog.get_item(item_id))
		if instance == null:
			return {}
		created.append(instance)
		equipped_ids[slot_id] = instance.instance_id
	for slot_id in remaining:
		var instance := item_instance(str(remaining[slot_id]))
		if instance == null or instance.item_id != str(previous[slot_id]):
			return {}
		if developer_can_remove_item("equipment", slot_id):
			removed.append(instance)
		else:
			var index := bag.find("")
			if index < 0:
				return {}
			bag[index] = instance.item_id
			bag_ids[index] = instance.instance_id
			quantities[index] = 1
	return {"starting": starting, "bag": bag, "quantities": quantities, "bag_ids": bag_ids, "equipped_ids": equipped_ids, "created": created, "removed": removed}


func developer_can_reset_equipment() -> bool:
	return not _developer_reset_equipment_plan().is_empty()


func developer_reset_equipment() -> bool:
	var plan := _developer_reset_equipment_plan()
	if plan.is_empty():
		return false
	var member := _inventory_equipment_member()
	for instance: ItemInstance in plan["removed"]:
		_item_instances.erase(instance.instance_id)
		_update_carried_count(instance.item_id, -1)
	for instance: ItemInstance in plan["created"]:
		_item_instances[instance.instance_id] = instance
		_update_carried_count(instance.item_id, 1)
		_next_item_instance_number += 1
	_inventory_order = plan["bag"]
	_bag_quantities = plan["quantities"]
	_bag_instance_ids = plan["bag_ids"]
	member.equipped_instance_ids = plan["equipped_ids"]
	_apply_equipment_snapshot(member, plan["starting"])
	_refresh_inventory_equipment(member)
	return true


func developer_add_item(item_id: String, quantity: int = 1) -> Dictionary:
	if not DeveloperMode.is_enabled() or not is_editor_test or hero == null:
		return {}
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	if item == null or quantity < 1 or quantity > 9999:
		return {}
	if item.category == ItemDefinition.Category.CURRENCY:
		gold += quantity
		return {"received": quantity, "instances": []}
	if item.stackable:
		var received: int = _fill_stack_slots(_inventory_order, _bag_quantities, item, quantity)
		if received > 0:
			_update_carried_count(item_id, received)
		return {"received": received, "instances": []}
	var bag: Array[String] = inventory_slot_ids()
	var created_ids: Array[String] = []
	var added: int = 0
	for _n in range(quantity):
		var index: int = bag.find("")
		if index < 0:
			break
		bag[index] = item_id
		_bag_quantities[index] = 1
		if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
			var instance: ItemInstance = _create_item_instance(item_id)
			if instance == null:
				break
			_bag_instance_ids[index] = instance.instance_id
			created_ids.append(instance.instance_id)
		added += 1
	if added > 0:
		_inventory_order = bag
		carried_items[item_id] = int(carried_items.get(item_id, 0)) + added
		if _is_shield(item_id):
			var layout: Dictionary = _shield_layout(bag, _equipment_snapshot(hero), hero)
			for i in range(bag.size()):
				if bag[i] == item_id and not layout.has("bag:%d" % i):
					layout["bag:%d" % i] = _new_shield_durability(item_id)
			_apply_shield_layout(bag, _equipment_snapshot(hero), layout, hero)
			_update_instance_shield_values(layout, hero)
		keys = int(carried_items.get("key", 0))
		potions = int(carried_items.get("potion", 0))
	return {"received": added, "instances": created_ids}


func developer_equipment_destination(item: ItemDefinition) -> String:
	if item == null:
		return ""
	var slots := EquipmentSlotRules.matching_slots(item)
	for slot_id in slots:
		if equipment_item_id(slot_id).is_empty() and not _planned_developer_creation(item, 1, "equipment", slot_id).is_empty():
			return slot_id
	for slot_id in slots:
		if not _planned_developer_creation(item, 1, "equipment", slot_id).is_empty():
			return slot_id
	return ""


func _planned_developer_creation(item: ItemDefinition, quantity: int, kind: String, slot: Variant) -> Dictionary:
	if not DeveloperMode.is_enabled() or not is_editor_test or hero == null or item == null or quantity < 1 or quantity > 9999:
		return {}
	var bag := inventory_slot_ids()
	var quantities := _bag_quantities.duplicate()
	var equipped := _equipment_snapshot()
	var displaced: Dictionary = {}
	var displaced_bag := -1
	if kind == "bag":
		if typeof(slot) != TYPE_INT or int(slot) < 0 or int(slot) >= bag.size():
			return {}
		if item.category == ItemDefinition.Category.CURRENCY:
			return {"currency": true}
		var index := int(slot)
		if not bag[index].is_empty() and (not item.stackable or bag[index] != item.item_id):
			displaced_bag = bag.find("")
			if displaced_bag < 0:
				return {}
			bag[displaced_bag] = bag[index]
			quantities[displaced_bag] = quantities[index]
			bag[index] = ""
			quantities[index] = 0
		var first := mini(quantity, item.stack_limit() - quantities[index])
		if first <= 0 or (not item.stackable and first != quantity):
			return {}
		bag[index] = item.item_id
		quantities[index] += first
		var remaining := quantity - first
		if remaining > 0 and _fill_stack_slots(bag, quantities, item, remaining) != remaining:
			return {}
	elif kind == "equipment":
		if quantity != 1 or item.stackable or not EquipmentSlotRules.accepts(str(slot), item):
			return {}
		var destination := str(slot)
		var replaced := str(equipped[destination])
		equipped[destination] = item.item_id
		if not replaced.is_empty():
			var index := bag.find("")
			if index < 0:
				return {}
			bag[index] = replaced
			quantities[index] = 1
			displaced[destination] = index
		if destination == "main_hand" and item.two_handed and not str(equipped["off_hand"]).is_empty():
			var index := bag.find("")
			if index < 0:
				return {}
			bag[index] = str(equipped["off_hand"])
			quantities[index] = 1
			displaced["off_hand"] = index
			equipped["off_hand"] = ""
		if not _can_equip_layout(equipped):
			return {}
	else:
		return {}
	return {"bag": bag, "quantities": quantities, "equipment": equipped, "displaced": displaced, "displaced_bag": displaced_bag}


func developer_can_create_at(item_id: String, options: Dictionary, quantity: int, kind: String, slot: Variant) -> bool:
	var item := ItemCatalog.get_item(item_id)
	if _planned_developer_creation(item, quantity, kind, slot).is_empty():
		return false
	if item.category != ItemDefinition.Category.EQUIPMENT:
		return true
	var draft := ItemInstance.create("draft", item)
	return draft != null and draft.configured_copy(options, true) != null


func developer_create_at(item_id: String, options: Dictionary, quantity: int, kind: String, slot: Variant) -> Dictionary:
	var item := ItemCatalog.get_item(item_id)
	var plan := _planned_developer_creation(item, quantity, kind, slot)
	if plan.is_empty():
		return {}
	if bool(plan.get("currency", false)):
		return developer_add_item(item_id, quantity)
	var instance: ItemInstance = null
	if item.category == ItemDefinition.Category.EQUIPMENT:
		var draft := ItemInstance.create("item_%d" % (_next_item_instance_number + 1), item)
		if draft == null:
			return {}
		instance = draft.configured_copy(options, true)
		if instance == null:
			return {}
	var member := _inventory_equipment_member()
	var displaced_bag: int = plan["displaced_bag"]
	if displaced_bag >= 0:
		_bag_instance_ids[displaced_bag] = _bag_instance_ids[int(slot)]
		_bag_instance_ids[int(slot)] = ""
	var displaced: Dictionary = plan["displaced"]
	for displaced_slot in displaced:
		_bag_instance_ids[int(displaced[displaced_slot])] = equipment_instance_id(str(displaced_slot), member)
		member.equipped_instance_ids.erase(displaced_slot)
	if instance != null:
		_next_item_instance_number += 1
		_item_instances[instance.instance_id] = instance
		_set_instance_at(kind, slot, member, instance.instance_id)
	_inventory_order = plan["bag"]
	_bag_quantities = plan["quantities"]
	var equipped: Dictionary = plan["equipment"]
	_apply_equipment_snapshot(member, equipped)
	_update_carried_count(item_id, quantity)
	var shield_layout: Dictionary = {}
	for index in _bag_instance_ids.size():
		var bag_instance := item_instance(_bag_instance_ids[index])
		if bag_instance != null and _is_shield(bag_instance.item_id):
			shield_layout["bag:%d" % index] = bag_instance.durability
	for slot_id in member.equipped_instance_ids:
		var equipped_instance := item_instance(equipment_instance_id(slot_id, member))
		if equipped_instance != null and _is_shield(equipped_instance.item_id):
			shield_layout["equipment:%s" % slot_id] = equipped_instance.durability
	_apply_shield_layout(_inventory_order, equipped, shield_layout, member)
	member._recalculate_equipment_stats()
	member.health = mini(member.health, member.effective_max_health())
	return {"received": quantity, "instance_id": instance.instance_id if instance != null else ""}


func developer_create_equipment(item_id: String, options: Dictionary, equip: bool = false) -> String:
	var item := ItemCatalog.get_item(item_id)
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable:
		return ""
	var destination: Variant = developer_equipment_destination(item) if equip else _inventory_order.find("")
	var result := developer_create_at(item_id, options, 1, "equipment" if equip else "bag", destination)
	return str(result.get("instance_id", ""))


func developer_update_equipment(instance_id: String, options: Dictionary) -> bool:
	if not DeveloperMode.is_enabled() or not is_editor_test or hero == null:
		return false
	var member := _inventory_equipment_member()
	if not _bag_instance_ids.has(instance_id) and not member.equipped_instance_ids.values().has(instance_id):
		return false
	var instance := item_instance(instance_id)
	if instance == null:
		return false
	var candidate := instance.configured_copy(options)
	if candidate == null:
		return false
	instance.quality_id = candidate.quality_id
	instance.rarity = candidate.rarity
	instance.affix_ids = candidate.affix_ids
	instance.modifiers = candidate.modifiers
	instance.durability = candidate.durability
	instance.durability_limit = candidate.durability_limit
	developer_refresh_shield(instance_id)
	member._recalculate_equipment_stats()
	member.health = mini(member.health, member.effective_max_health())
	return true


func damage_item_durability(instance_id: String, amount: int) -> int:
	var damaged := ItemDurabilityService.damage(_item_instances, instance_id, amount)
	if damaged > 0:
		_refresh_equipped_durability(instance_id)
		item_durability_changed.emit(instance_id)
	return damaged


func damage_equipped_armor(member: HeroState, amount: int) -> Dictionary:
	if member == null or not party.has(member) or amount <= 0:
		return {}
	var slot_id := ItemDurabilityService.equipped_armor_slot(member)
	if slot_id.is_empty():
		return {}
	var instance_id := equipment_instance_id(slot_id, member)
	var damaged := damage_item_durability(instance_id, amount)
	if damaged <= 0:
		return {}
	var instance := item_instance(instance_id)
	return {"slot": slot_id, "instance_id": instance_id, "item_id": instance.item_id,
		"amount": damaged, "durability_after": instance.durability,
		"durability_max": ItemDurabilityService.maximum(ItemCatalog.get_item(instance.item_id), instance)}


func preview_item_repair(instance_id: String) -> Dictionary:
	return ItemDurabilityService.repair_preview(_item_instances, instance_id)


func repair_item_durability(instance_id: String) -> int:
	var repaired := ItemDurabilityService.repair(_item_instances, instance_id)
	if repaired > 0:
		_refresh_equipped_durability(instance_id)
		item_durability_changed.emit(instance_id)
	return repaired


func _refresh_equipped_durability(instance_id: String) -> void:
	_refresh_shield_durability(instance_id)
	for member in party:
		if instance_id in member.equipped_instance_ids.values():
			member._recalculate_equipment_stats()
			member.health = mini(member.health, member.effective_max_health())


func developer_refresh_shield(instance_id: String) -> void:
	if not DeveloperMode.is_enabled() or not is_editor_test:
		return
	_refresh_shield_durability(instance_id)


func _refresh_shield_durability(instance_id: String) -> void:
	var instance: ItemInstance = item_instance(instance_id)
	if instance == null or hero == null or not _is_shield(instance.item_id):
		return
	var bag: Array[String] = inventory_slot_ids()
	var index: int = _bag_instance_ids.find(instance_id)
	if index >= 0:
		var equipped: Dictionary = _equipment_snapshot(hero)
		var layout: Dictionary = _shield_layout(bag, equipped, hero)
		layout["bag:%d" % index] = instance.durability
		_apply_shield_layout(bag, equipped, layout, hero)
		return
	for member in party:
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			if str(member.equipped_instance_ids.get(slot_id, "")) == instance_id:
				var equipped: Dictionary = _equipment_snapshot(member)
				var layout: Dictionary = _shield_layout(bag, equipped, member)
				layout["equipment:%s" % slot_id] = instance.durability
				_apply_shield_layout(bag, equipped, layout, member)
				return
