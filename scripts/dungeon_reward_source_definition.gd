class_name DungeonRewardSourceDefinition
extends Resource

@export var source_id: String
@export var entity_type: String = "chest"
@export var display_name: String
@export var loot_profile_id: String
@export var icon: Texture2D
@export var sort_order: int
@export_range(0.0, 10.0, 0.01, "or_greater") var placement_weight: float = 0.0
@export var allows_monster_overlap: bool = false
@export var supports_hidden: bool = false


func placement_options() -> Dictionary:
	return {} if source_id == entity_type else {"variant": source_id}


func accepts_item(item: ItemDefinition) -> bool:
	var profile := LootProfileCatalog.get_profile(loot_profile_id)
	if profile == null or item == null or item.category == ItemDefinition.Category.QUEST:
		return false
	for pool in profile.pools:
		if pool != null and maxi(pool.roll_count.x, pool.roll_count.y) > 0 and pool.accepts_item(item):
			return true
	return false
