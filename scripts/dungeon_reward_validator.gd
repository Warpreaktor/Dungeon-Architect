class_name DungeonRewardValidator
extends RefCounted

const DUNGEON_REWARD_VALUE := preload("res://scripts/dungeon_reward_value.gd")


static func validate(map_data: DungeonMap, parameters: DungeonTreasureParameters, draft: Dictionary, selection: Dictionary, allocation: Dictionary, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return failure("cancelled")
	if not selection.get("ok", false) or not allocation.get("ok", false) or not draft.get("placements") is Array or not draft.get("source_ids") is Array:
		return failure("invalid_input")
	var slots := {}
	for slot in selection.slots:
		slots[slot.cell] = slot
	var allocated := {}
	for slot in allocation.allocations:
		allocated[slot.cell] = slot
	var ids := {}
	for entity in map_data.entities:
		ids[entity.id] = true
	for id in draft.replace_ids:
		ids[id] = true
	var seen := {}
	var quantities: Dictionary = allocation.existing_quantities.duplicate()
	var rewards: Array = []
	var value := 0.0
	for placement in draft.placements:
		if GenerationCancellation.requested(cancellation):
			return failure("cancelled")
		if not placement is Dictionary or not placement.get("id") is String or placement.id.is_empty() or ids.has(placement.id):
			return failure("duplicate_or_invalid_id")
		var cell: Variant = placement.get("cell")
		if not cell is Vector2i or seen.has(cell) or not slots.has(cell) or not allocated.has(cell):
			return failure("invalid_position")
		var slot: Dictionary = slots[cell]
		var definition := DungeonRewardSourceCatalog.definition(str(placement.get("source_id", "")))
		if definition == null or definition.source_id not in draft.source_ids or definition.placement_weight <= 0.0 or definition.entity_type != placement.get("entity_type") or definition.placement_options() != placement.get("options"):
			return failure("invalid_source")
		if not DungeonRewardPlacement._available(map_data, cell, definition.allows_monster_overlap) or (slot.hidden and not definition.supports_hidden) or placement.get("hidden") != slot.hidden:
			return failure("invalid_source_position")
		var entries: Variant = placement.get("rewards")
		if not entries is Array or entries.is_empty() or entries != allocated[cell].rewards or definition not in DungeonRewardSourceCatalog.compatible_from(entries, [definition]):
			return failure("invalid_rewards")
		var assessment := DUNGEON_REWARD_VALUE.evaluate_rewards(entries)
		if not assessment.valid or not assessment.resolved or assessment.excluded_quantity != 0 or assessment.value != placement.get("value") or assessment.value > allocated[cell].budget:
			return failure("invalid_value")
		for entry in assessment.entries:
			if not parameters.allows_item(entry.item_id):
				return failure("forbidden_item")
			for unit in entry.units:
				if unit.assessment.value > allocated[cell].unit_ceiling:
					return failure("exceeded_quality_ceiling")
			var previous := ceili(float(quantities.get(entry.item_id, 0)))
			var remaining := parameters.remaining_item_quantity(entry.item_id, previous)
			if remaining >= 0 and entry.quantity > remaining:
				return failure("exceeded_item_limit")
			quantities[entry.item_id] = previous + entry.quantity
		rewards.append_array(entries)
		value += float(assessment.value)
		ids[placement.id] = true
		seen[cell] = true
	if not DUNGEON_REWARD_VALUE.evaluate_rewards(rewards).valid:
		return failure("duplicate_item_instance")
	if value > float(allocation.available) and not is_equal_approx(value, float(allocation.available)):
		return failure("exceeded_budget")
	if draft.placements.size() > selection.target:
		return failure("exceeded_source_count")
	if GenerationCancellation.requested(cancellation):
		return failure("cancelled")
	return {"ok": true, "placed_count": draft.placements.size(), "placed_value": value}


static func failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
