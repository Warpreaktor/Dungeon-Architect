extends SceneTree


func _initialize() -> void:
	_check_resource_cache()
	_check_catalog(HeroCatalog.list_ids(), "res://heroes")
	_check_catalog(MonsterCatalog.list_ids(), "res://monsters")
	_check_catalog(ItemCatalog.list_ids(), ItemCatalog.ITEM_DIRECTORY, true)
	_check_catalog(AbilityCatalog.list_ids(), AbilityCatalog.ABILITY_DIRECTORY, true)
	_check_personal_abilities()
	assert(not HeroCatalog.list_ids().is_empty())
	assert(not MonsterCatalog.list_ids().is_empty())
	assert(not ItemCatalog.list_ids().is_empty())
	assert(not ResourceCatalog.is_valid_id("../other"))
	assert(ResourceCatalog.load_by_id("res://heroes", "../other") == null)
	assert(HeroCatalog.get_hero(HeroCatalog.DEFAULT_HERO_ID) != null)
	assert(MonsterCatalog.get_monster(MonsterCatalog.DEFAULT_MONSTER_ID) != null)
	assert(MonsterCatalog.get_monster("small_monster") == MonsterCatalog.get_monster(MonsterCatalog.LEGACY_IDS["small_monster"]))
	_check_loot()
	_check_prepared_loot()
	_check_equipment()
	quit()


func _check_catalog(ids: Array[String], directory: String, recursive: bool = false) -> void:
	var sorted_ids: Array[String] = ids.duplicate()
	sorted_ids.sort()
	assert(ids == sorted_ids)
	for id in ids:
		var resource: Resource = ResourceCatalog.load_by_id(directory, id, recursive)
		assert(resource != null)
		assert(ResourceCatalog.is_valid_id(id))


func _check_personal_abilities() -> void:
	for hero_id in HeroCatalog.list_ids():
		var hero: HeroDefinition = HeroCatalog.get_hero(hero_id)
		var participant: BattleParticipant = BattleParticipant.from_hero(HeroState.new(hero))
		for ability_id in hero.personal_ability_ids:
			var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
			assert(ability != null)
			assert(ability.validation_error().is_empty())
			assert(AbilityCatalog.knows_ability(participant, ability_id))
	for monster_id in MonsterCatalog.list_ids():
		var monster: MonsterDefinition = MonsterCatalog.get_monster(monster_id)
		var participant: BattleParticipant = BattleParticipant.from_monster(monster)
		for ability_id in monster.personal_ability_ids:
			var ability: AbilityDefinition = AbilityCatalog.get_ability(ability_id)
			assert(ability != null)
			assert(ability.validation_error().is_empty())
			assert(AbilityCatalog.knows_ability(participant, ability_id))


func _check_loot() -> void:
	var table: WeightedLootTable = ItemCatalog.LOOT_TABLE
	assert(not table.weights.is_empty())
	for id in table.weights:
		assert(ItemCatalog.get_item(str(id)) != null)
		assert(int(table.weights[id]) > 0)
	var left := RandomNumberGenerator.new()
	var right := RandomNumberGenerator.new()
	var same_seed: int = randi()
	left.seed = same_seed
	right.seed = same_seed
	for _draw in range(table.weights.size()):
		var first: Dictionary = ItemCatalog.roll_loot(left)
		var second: Dictionary = ItemCatalog.roll_loot(right)
		assert(first == second)
		assert(table.weights.has(first.get("item_id", "")))
		var item: ItemDefinition = ItemCatalog.get_item(str(first.get("item_id", "")))
		assert(item.category != ItemDefinition.Category.QUEST)
		assert(int(first.get("quantity", 0)) > 0)
	var empty_table := WeightedLootTable.new()
	assert(empty_table.draw_id({}, left).is_empty())
	assert(ItemCatalog.roll_loot(null, empty_table).is_empty())


func _check_equipment() -> void:
	var shield: ItemDefinition
	for item_id in ItemCatalog.equipment_ids():
		var item: ItemDefinition = ItemCatalog.get_item(item_id)
		if item.equipment_slot == ItemDefinition.EquipmentSlot.SHIELD and item.defense_bonus > 0:
			shield = item
			break
	assert(shield != null)
	var hero := HeroState.new(HeroCatalog.get_hero(HeroCatalog.DEFAULT_HERO_ID))
	hero.register_shield(shield)
	assert(hero.equip_item(shield))
	var participant: BattleParticipant = BattleParticipant.from_hero(hero)
	assert(participant.has_serviceable_shield())
	assert(participant.shield_durability(shield.item_id) == hero.current_shield_durability(shield.item_id))
	assert(participant.preview_block_armor() == maxi(shield.defense_bonus, 0))
	participant.prepare_block(BattleMath.RULES.unarmed_block_armor)
	var incoming: int = maxi(participant.block_armor, 1)
	var initial_durability: int = participant.shield_durability(shield.item_id)
	participant.receive_damage(incoming)
	assert(participant.block_armor == 0)
	assert(participant.shield_durability(shield.item_id) <= initial_durability)
	assert(hero.current_shield_durability(shield.item_id) == initial_durability)


func _check_resource_cache() -> void:
	var ids: Array[String] = ResourceCatalog.list_ids(ItemCatalog.ITEM_DIRECTORY, true)
	var original: Array[String] = ids.duplicate()
	ids.clear()
	assert(ResourceCatalog.list_ids(ItemCatalog.ITEM_DIRECTORY, true) == original)
	var resource: ItemDefinition = ItemCatalog.get_item("ring_wooden")
	assert(resource != null)
	var reference: WeakRef = weakref(resource)
	resource = null
	assert(reference.get_ref() != null)
	assert(ItemCatalog.get_item("ring_wooden") == reference.get_ref())
	assert(ResourceCatalog.load_by_id(HeroCatalog.HERO_DIRECTORY, "ring_wooden") == null)
	assert(ResourceCatalog.load_by_id(ItemCatalog.ITEM_DIRECTORY, "../items/ring_wooden", true) == null)
	assert(ItemCatalog.get_item("key_yellow") == ItemCatalog.get_item("key"))
	ItemCatalog.prepare()
	for item_id in original:
		assert(ResourceLoader.has_cached(ItemCatalog.get_item(item_id).resource_path))


func _check_prepared_loot() -> void:
	var table: WeightedLootTable = ItemCatalog.LOOT_TABLE
	var stages: Array[int] = [-1, 0, 1, 2, 100]
	for stage in stages:
		_compare_loot(table, stage)
	var custom := WeightedLootTable.new()
	custom.weights = {"key": 100, "missing_item": 100, "sword": 0, "gold": 3, "shield": 1}
	custom.minimum_item_stage = {"shield": 1}
	custom.quantity_ranges = {"gold": Vector2i(2, 8)}
	_compare_loot(custom, 0)
	_compare_loot(custom, 1)
	custom.weights = {"sword": 1}
	_compare_loot(custom, 1)
	custom.weights = {"gold": -1}
	_compare_loot(custom, 1)


func _compare_loot(table: WeightedLootTable, stage: int) -> void:
	var actual := RandomNumberGenerator.new()
	var expected := RandomNumberGenerator.new()
	actual.seed = 607401
	expected.seed = actual.seed
	for _draw in range(100):
		assert(ItemCatalog.roll_loot(actual, table, stage) == _reference_loot(expected, table, stage))
		assert(actual.state == expected.state)


func _reference_loot(rng: RandomNumberGenerator, table: WeightedLootTable, stage: int) -> Dictionary:
	var available: Dictionary = {}
	for item_id in table.weights:
		var item: ItemDefinition = ItemCatalog.get_item(str(item_id))
		if item != null and item.category != ItemDefinition.Category.QUEST and table.allows(str(item_id), stage):
			available[item_id] = table.weights[item_id]
	var item_id: String = table.draw_id(available, rng)
	if item_id.is_empty():
		return {}
	var definition: ItemDefinition = ItemCatalog.get_item(item_id)
	var reward: Dictionary = {"item_id": item_id, "quantity": table.quantity(item_id, definition.default_quantity, rng)}
	if definition.category == ItemDefinition.Category.EQUIPMENT and not definition.stackable:
		reward["roll_magic"] = true
	return reward
