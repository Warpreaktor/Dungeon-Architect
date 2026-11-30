class_name DungeonRewardSourceCatalog
extends RefCounted

const DIRECTORY := "res://data/dungeon_reward_sources"
const DEFAULT_CONTAINER_ID := "chest"


static func definition(source_id: String) -> DungeonRewardSourceDefinition:
	var source := ResourceCatalog.load_by_id(DIRECTORY, source_id) as DungeonRewardSourceDefinition
	if source == null or source.source_id != source_id or not ResourceCatalog.is_valid_id(source.entity_type) or source.display_name.strip_edges().is_empty():
		return null
	if not is_finite(source.placement_weight) or source.placement_weight < 0.0:
		return null
	return source


static func for_entity(entity: Dictionary) -> DungeonRewardSourceDefinition:
	var kind := str(entity.get("type", ""))
	var variant := str(entity.get("properties", {}).get("variant", kind))
	var source := definition(variant)
	if source != null and source.entity_type == kind:
		return source
	var fallback := definition(kind)
	return fallback if fallback != null and fallback.entity_type == kind else null


static func definitions() -> Array[DungeonRewardSourceDefinition]:
	var result: Array[DungeonRewardSourceDefinition] = []
	for source_id in ResourceCatalog.list_ids(DIRECTORY):
		var source := definition(source_id)
		if source != null:
			result.append(source)
	result.sort_custom(func(left: DungeonRewardSourceDefinition, right: DungeonRewardSourceDefinition) -> bool:
		return left.source_id < right.source_id if left.sort_order == right.sort_order else left.sort_order < right.sort_order)
	return result


static func placement_sources() -> Array[DungeonRewardSourceDefinition]:
	return definitions().filter(func(source: DungeonRewardSourceDefinition) -> bool: return source.placement_weight > 0.0)


static func container_sources() -> Array[DungeonRewardSourceDefinition]:
	return definitions().filter(func(source: DungeonRewardSourceDefinition) -> bool: return source.entity_type == "chest")


static func compatible_sources(rewards: Array) -> Array[DungeonRewardSourceDefinition]:
	return compatible_from(rewards, placement_sources())


static func compatible_from(rewards: Array, candidates: Array[DungeonRewardSourceDefinition]) -> Array[DungeonRewardSourceDefinition]:
	var result: Array[DungeonRewardSourceDefinition] = []
	if rewards.is_empty():
		return result
	var items: Array[ItemDefinition] = []
	for reward in rewards:
		if not reward is Dictionary or not reward.get("item_id") is String:
			return result
		var quantity: Variant = reward.get("quantity")
		if not (quantity is int or quantity is float) or not is_finite(float(quantity)) or quantity <= 0 or quantity != floorf(float(quantity)):
			return result
		var item := ItemCatalog.get_item(reward.item_id)
		if not DungeonTreasureCatalog.is_eligible_item(item) or item.item_id != reward.item_id:
			return result
		items.append(item)
	for source in candidates:
		if source == null or not is_finite(source.placement_weight) or source.placement_weight <= 0.0:
			continue
		if items.all(source.accepts_item):
			result.append(source)
	return result


static func choose(rewards: Array, rng: RandomNumberGenerator) -> DungeonRewardSourceDefinition:
	return choose_from(rewards, placement_sources(), rng)


static func choose_from(rewards: Array, candidates: Array[DungeonRewardSourceDefinition], rng: RandomNumberGenerator) -> DungeonRewardSourceDefinition:
	if rng == null:
		return null
	var compatible := compatible_from(rewards, candidates)
	var total := 0.0
	for source in compatible:
		total += source.placement_weight
	if total <= 0.0 or not is_finite(total):
		return null
	var roll := rng.randf() * total
	for source in compatible:
		roll -= source.placement_weight
		if roll < 0.0:
			return source
	return compatible.back()


static func can_share_with_monster(entity: Dictionary) -> bool:
	var source := for_entity(entity)
	return source != null and source.allows_monster_overlap and DungeonReachability.key_rewards(entity).is_empty()
