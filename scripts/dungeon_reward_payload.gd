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
	if rng == null:
		return []
	var rewards := roll_random(rng, victories, depth, context, weight_filter)
	rewards.append_array(fixed_at(victories))
	return rewards


func roll_random(rng: RandomNumberGenerator, victories: int, depth: int, context: Dictionary = {}, weight_filter: Callable = Callable()) -> Array[Dictionary]:
	var rewards: Array[Dictionary] = []
	if rng == null or not random_mode:
		return rewards
	var rules := LootProfile.level_rules(level)
	if random_profile != null:
		return random_profile.roll(rng, victories, depth, level, context, weight_filter)
	var stage := rules.stage_for(ItemCatalog.LOOT_TABLE, victories, depth, float(context.get("effective_depth", -1.0)))
	var reward := ItemCatalog.roll_loot(rng, ItemCatalog.LOOT_TABLE, stage, weight_filter)
	if not reward.is_empty():
		if bool(reward.get("roll_magic", false)):
			reward["loot_stage"] = stage
		rules.apply_quantity(reward)
		rewards.append(reward)
	return rewards


func fixed_at(victories: int) -> Array[Dictionary]:
	var rewards: Array[Dictionary] = []
	var rules := LootProfile.level_rules(level)
	for entry in fixed_rewards:
		var reward := entry.duplicate(true)
		if bool(reward.get("roll_magic", false)):
			reward["loot_stage"] = maxi(ItemCatalog.LOOT_TABLE.stage_for_victories(victories), rules.minimum_stage)
		rewards.append(reward)
	return rewards


static func materialize(reward: Dictionary, rng: RandomNumberGenerator, fallback_stage: int, allocate: Callable) -> Dictionary:
	var item_id: String = str(reward["item_id"])
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	var quantity: int = int(reward["quantity"])
	var resolved: Dictionary = {"item_id": item_id, "quantity": quantity}
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable:
		return resolved
	var instances: Array[Dictionary] = []
	var durabilities: Array = reward.get("durabilities", [])
	var stage: int = int(reward.get("loot_stage", -1))
	if stage < 0:
		stage = fallback_stage
	for index in range(quantity):
		var durability: int = int(durabilities[index]) if index < durabilities.size() else -1
		var instance: ItemInstance = allocate.call(item, durability)
		if bool(reward.get("roll_magic", false)):
			ItemMagicCatalog.roll(instance, item, rng, stage, reward.get("rarity_weights", {}))
			ItemDurabilityService.initialize(instance, item, durability)
		instances.append(instance.to_dict())
	resolved["instances"] = instances
	return resolved
