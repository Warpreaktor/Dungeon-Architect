extends SceneTree


func _initialize() -> void:
	assert(DungeonRewardValue.RULES.is_valid())
	_test_catalog()
	_test_equipment()
	_test_bundle()
	_test_consumables()
	_test_rules()
	_test_loot_profiles()
	print("Dungeon reward value: OK")
	quit()


func _value(id: String) -> float:
	var result := DungeonRewardValue.evaluate_item(ItemCatalog.get_item(id))
	assert(result.valid)
	return result.value


func _test_catalog() -> void:
	var count := 0
	for id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(id)
		var result := DungeonRewardValue.evaluate_item(item)
		assert(result.valid and result.value >= 0.0 and is_finite(result.value), id)
		assert(result.excluded == (item.category == ItemDefinition.Category.QUEST))
		if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
			var instance := ItemInstance.create("catalog_test", item)
			assert(is_equal_approx(result.value, DungeonRewardValue.evaluate_item(item, instance).value), id)
		count += 1
	for family in ["health", "strength", "vitality", "vision"]:
		assert(_value("potion_%s_small" % family) < _value("potion_%s_medium" % family))
		assert(_value("potion_%s_medium" % family) < _value("potion_%s_large" % family))
	assert(_value("gold") > 0.0 and _value("key") == 0.0)
	assert(_value("greatsword") > _value("sword"))
	print("Items evaluated: ", count)


func _test_equipment() -> void:
	var item := ItemCatalog.get_item("sword")
	var basic := ItemInstance.create("basic", item)
	var magic := ItemInstance.create("magic", item)
	magic.quality_id = "masterwork"
	magic.rarity = ItemInstance.Rarity.MAGIC
	magic.affix_ids = ["edge"]
	magic.modifiers["weapon_damage"] = ItemMagicCatalog.affix("edge").maximum_value
	ItemDurabilityService.initialize(magic, item)
	var before := magic.to_dict()
	var standard := DungeonRewardValue.evaluate_item(item, basic)
	var improved := DungeonRewardValue.evaluate_item(item, magic)
	assert(improved.value > standard.value and improved.utility > standard.utility)
	assert(improved.rarity_value > 0.0 and improved.quality_id == magic.quality_id)
	assert(is_equal_approx(improved.contributions.weapon_damage, magic.stat("weapon_damage") * DungeonRewardValue.RULES.equipment_stat_weights.weapon_damage))
	assert(magic.to_dict() == before)
	ItemDurabilityService.set_current(magic, item, 0)
	var worn := DungeonRewardValue.evaluate_item(item, magic)
	assert(worn.condition == 0.0 and worn.value < improved.value and worn.full_utility == improved.full_utility)
	magic.durability_limit = 0
	var exhausted := DungeonRewardValue.evaluate_item(item, magic)
	assert(exhausted.value == 0.0 and not exhausted.repairable)
	var other := ItemCatalog.get_item("shield")
	assert(not DungeonRewardValue.evaluate_item(other, magic).valid)
	var armor := ItemCatalog.get_item("helmet_buried_king")
	var assessment := DungeonRewardValue.evaluate_item(armor)
	assert(assessment.contributions.agility_bonus < 0 and assessment.contributions.dodge_bonus_percent < 0)
	print("Sword standard / magical / worn: ", standard.value, " / ", improved.value, " / ", worn.value)


func _test_bundle() -> void:
	var sword := ItemCatalog.get_item("sword")
	var first := ItemInstance.create("first", sword)
	var second := ItemInstance.create("second", sword, 0)
	var rewards := [{"item_id": "gold", "quantity": 20}, {"item_id": "potion_health_small", "quantity": 2},
		{"item_id": "sword", "quantity": 2, "instances": [first.to_dict(), second.to_dict()]}, {"item_id": "key", "quantity": 1}]
	var before := rewards.duplicate(true)
	var result := DungeonRewardValue.evaluate_rewards(rewards)
	var expected: float = 20.0 * _value("gold") + 2.0 * _value("potion_health_small") + DungeonRewardValue.evaluate_item(sword, first).value + DungeonRewardValue.evaluate_item(sword, second).value
	assert(result.valid and result.resolved and result.excluded_quantity == 1 and is_equal_approx(result.value, expected))
	assert(rewards == before and result == DungeonRewardValue.evaluate_rewards(rewards))
	var decoded: Array = JSON.parse_string(JSON.stringify(rewards))
	assert(is_equal_approx(DungeonRewardValue.evaluate_rewards(decoded).value, result.value))
	var pending := DungeonRewardValue.evaluate_rewards([{"item_id": "sword", "quantity": 2, "roll_magic": true}])
	assert(pending.valid and not pending.resolved and is_equal_approx(pending.value, 2.0 * _value("sword")))
	assert(DungeonRewardValue.evaluate_rewards([]).value == 0.0)
	var old_format := DungeonRewardValue.evaluate_rewards([{"item_id": "sword", "quantity": 2, "durabilities": [-1, 0]}])
	assert(old_format.valid and is_equal_approx(old_format.value, DungeonRewardValue.evaluate_item(sword, first).value + DungeonRewardValue.evaluate_item(sword, second).value))
	assert(not DungeonRewardValue.evaluate_rewards([{"item_id": "missing", "quantity": 1}]).valid)
	for quantity in [0, -1, 0.5, "1", NAN, INF]:
		assert(not DungeonRewardValue.evaluate_rewards([{"item_id": "gold", "quantity": quantity}]).valid)
	assert(not DungeonRewardValue.evaluate_rewards([{"item_id": "sword", "quantity": 2, "instances": [first.to_dict(), first.to_dict()]}]).valid)
	assert(not DungeonRewardValue.evaluate_rewards([{"item_id": "sword", "quantity": 1, "instances": []}]).valid)
	assert(not DungeonRewardValue.evaluate_rewards([{"item_id": "gold", "quantity": 1, "instances": [first.to_dict()]}]).valid)
	assert(is_equal_approx(DungeonRewardValue.evaluate_rewards([{"item_id": "gold", "quantity": 999999}]).value, 999999.0 * _value("gold")))
	print("Mixed reward: ", result.value)


func _test_consumables() -> void:
	var item := ItemCatalog.get_item("potion_vitality_large").duplicate() as ItemDefinition
	item.effect_value = 999
	var hero := HeroState.new()
	assert(hero.apply_potion(item).used)
	var value := DungeonRewardValue.evaluate_item(item)
	assert(value.stats.effect_value == hero.vitality_percent)
	assert(item.get_description().contains(str(hero.vitality_percent)))
	assert(_value("potion") == ItemCatalog.get_item("potion").healing_amount * DungeonRewardValue.RULES.consumable_effect_weights[ItemDefinition.ConsumableEffect.HEAL])


func _test_rules() -> void:
	var rules := DungeonRewardValue.RULES.duplicate(true) as DungeonRewardValueRules
	var before := _value("gold")
	rules.category_values[ItemDefinition.Category.CURRENCY] = before * 2.0
	assert(is_equal_approx(DungeonRewardValue.evaluate_item(ItemCatalog.get_item("gold"), null, rules).value, before * 2.0))
	assert(is_equal_approx(_value("gold"), before))
	rules.equipment_stat_weights.erase("health_bonus")
	assert(not rules.is_valid() and not DungeonRewardValue.evaluate_rewards([], rules).valid)


func _test_loot_profiles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 168
	for index in range(100):
		var reward := ItemCatalog.roll_loot(rng, ItemCatalog.LOOT_TABLE, 3)
		if reward.is_empty():
			continue
		var before := rng.state
		assert(DungeonRewardValue.evaluate_rewards([reward]).valid)
		assert(rng.state == before)

	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(dungeon, ["volcha"])
	var count := 0
	for id in LootProfileCatalog.list_ids():
		var profile := LootProfileCatalog.get_profile(id)
		for level in range(1, LootProfile.REWARD_LEVELS.size() + 1):
			for index in range(8):
				var rewards := profile.roll(rng, index, level, level)
				var before := rng.state
				var estimated := DungeonRewardValue.evaluate_rewards(rewards)
				assert(estimated.valid and rng.state == before)
				var materialized: Array[Dictionary] = []
				for reward in rewards:
					materialized.append(session._materialize_reward(reward, rng))
				before = rng.state
				var actual := DungeonRewardValue.evaluate_rewards(materialized)
				assert(actual.valid and actual.resolved and rng.state == before)
				count += 1
	print("Loot profile draws evaluated before and after materialization: ", count)
