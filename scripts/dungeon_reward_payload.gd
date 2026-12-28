class_name DungeonRewardPayload
extends RefCounted

const INSTANCES_KEY := "reward_instances"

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
				var stored: Variant = source.get("properties", {}).get(INSTANCES_KEY, {})
				if stored is Dictionary and stored.has(item_id):
					reward["instances"] = stored[item_id].duplicate(true)
				else:
					reward["roll_magic"] = true
			payload.fixed_rewards.append(reward)
	return payload


static func remove_retired_armament(properties: Dictionary) -> void:
	var removed_fixed := false
	var remaining_fixed := false
	for field in ["contents", "loot_contents"]:
		if properties.get(field) is Array:
			var before: Array = properties[field]
			var retained := before.filter(func(id: Variant) -> bool: return not ItemCatalog.RETIRED_ITEM_IDS.has(id))
			removed_fixed = removed_fixed or retained.size() != before.size()
			remaining_fixed = remaining_fixed or not retained.is_empty()
			properties[field] = retained
	for field in ["item_quantities", "loot_item_quantities", INSTANCES_KEY]:
		if properties.get(field) is Dictionary:
			for id in ItemCatalog.RETIRED_ITEM_IDS:
				properties[field].erase(id)
	if ItemCatalog.RETIRED_ITEM_IDS.has(properties.get("reward")):
		properties.erase("reward")
		removed_fixed = true
	elif properties.get("reward") is String and not properties.reward.is_empty():
		remaining_fixed = true
	if removed_fixed and not remaining_fixed and not properties.has("loot_mode"):
		properties["loot_mode"] = "fixed"
	if properties.get("variant") == "weapon_rack":
		properties.erase("variant")
	if properties.get("loot_profile_id") == "weapon_rack":
		properties.erase("loot_profile_id")


static func placement_entity(placement: Dictionary, origin: String = DungeonRewardSourceOrigin.EDITOR) -> Dictionary:
	var cell: Vector2i = placement.cell
	var properties: Dictionary = placement.options.duplicate(true)
	var contents: Array[String] = []
	var quantities := {}
	var instances := {}
	for reward: Dictionary in placement.rewards:
		var id: String = reward.item_id
		if id not in contents:
			contents.append(id)
		quantities[id] = int(quantities.get(id, 0)) + int(reward.quantity)
		if reward.has("instances"):
			if not instances.has(id):
				instances[id] = []
			instances[id].append_array(reward.instances.duplicate(true))
	properties.merge({"contents": contents, "item_quantities": quantities, "loot_mode": "fixed", "hidden": placement.hidden, DungeonRewardSourceOrigin.KEY: origin}, true)
	if quantities.has("gold"):
		properties["gold_amount"] = quantities.gold
	if not instances.is_empty():
		properties[INSTANCES_KEY] = instances
	return {"id": placement.id, "type": placement.entity_type, "x": cell.x, "y": cell.y, "properties": properties}


static func stored_instances_valid(entity: Dictionary) -> bool:
	var properties: Dictionary = entity.get("properties", {})
	if not properties.has(INSTANCES_KEY):
		return true
	var stored: Variant = properties[INSTANCES_KEY]
	if not stored is Dictionary:
		return false
	var quantities := DungeonMap.chest_item_quantities(entity)
	var seen := {}
	for id in stored:
		if not quantities.has(id) or not stored[id] is Array or stored[id].size() != int(quantities[id]):
			return false
		for record in stored[id]:
			var instance := ItemInstance.from_dict(record)
			if instance == null or instance.item_id != id or seen.has(instance.instance_id):
				return false
			seen[instance.instance_id] = true
	return true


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
	var supply: Dictionary = context.get("reward_supply", {})
	if not supply.is_empty():
		stage = int(supply.loot_stage)
		weight_filter = DungeonRewardProgression.supply_filter.bind(supply, weight_filter)
	var item_stage := stage if supply.is_empty() else ItemCatalog.LOOT_TABLE.maximum_stage()
	var reward := ItemCatalog.roll_loot(rng, ItemCatalog.LOOT_TABLE, item_stage, weight_filter)
	if not reward.is_empty():
		if bool(reward.get("roll_magic", false)):
			reward["loot_stage"] = stage
			reward["rarity_weights"] = DungeonRewardProgression.supply_rarity_weights(supply, reward.get("rarity_weights", {}))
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
	if reward.has("instances"):
		var records: Array = reward.instances
		if records.size() != quantity:
			return {}
		for record in records:
			var instance := ItemInstance.from_dict(record)
			if instance == null or instance.item_id != item_id:
				return {}
			instance.instance_id = (allocate.call(item, -1) as ItemInstance).instance_id
			instances.append(instance.to_dict())
		resolved["instances"] = instances
		return resolved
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
