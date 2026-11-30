class_name DungeonRewardPayload
extends RefCounted

var fixed_rewards: Array[Dictionary] = []
var random_mode: bool = false
var random_profile: LootProfile
var level: int = 1


static func from_entity(source: Dictionary) -> DungeonRewardPayload:
	var definition := DungeonRewardSourceCatalog.for_entity(source)
	if definition == null:
		return null
	var payload := DungeonRewardPayload.new()
	payload.level = DungeonMap.loot_level(source)
	var contents: Array[String]
	var quantities: Dictionary
	if definition.entity_type == "monster":
		contents = DungeonMap.monster_loot_contents(source)
		quantities = DungeonMap.monster_item_quantities(source)
		payload.random_mode = DungeonMap.monster_loot_is_random(source)
	else:
		contents = DungeonMap.chest_contents(source)
		quantities = DungeonMap.chest_item_quantities(source)
		payload.random_mode = DungeonMap.chest_is_random(source)
	if payload.random_mode:
		payload.random_profile = LootProfileCatalog.for_source(source)
	for item_id in contents:
		var item := ItemCatalog.get_item(item_id)
		if item != null:
			var reward := {"item_id": item_id, "quantity": int(quantities[item_id])}
			if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
				reward["roll_magic"] = true
			payload.fixed_rewards.append(reward)
	return payload


func roll(rng: RandomNumberGenerator, victories: int, depth: int, context: Dictionary = {}, weight_filter: Callable = Callable()) -> Array[Dictionary]:
	var rewards: Array[Dictionary] = []
	if rng == null:
		return rewards
	var rules := LootProfile.level_rules(level)
	if random_mode:
		if random_profile != null:
			rewards = random_profile.roll(rng, victories, depth, level, context, weight_filter)
		else:
			var stage := rules.stage_for(ItemCatalog.LOOT_TABLE, victories, depth, float(context.get("effective_depth", -1.0)))
			var reward := ItemCatalog.roll_loot(rng, ItemCatalog.LOOT_TABLE, stage, weight_filter)
			if not reward.is_empty():
				if bool(reward.get("roll_magic", false)):
					reward["loot_stage"] = stage
				rules.apply_quantity(reward)
				rewards.append(reward)
	for entry in fixed_rewards:
		var reward := entry.duplicate(true)
		if bool(reward.get("roll_magic", false)):
			reward["loot_stage"] = maxi(ItemCatalog.LOOT_TABLE.stage_for_victories(victories), rules.minimum_stage)
		rewards.append(reward)
	return rewards
