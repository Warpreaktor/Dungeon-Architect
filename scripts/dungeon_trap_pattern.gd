class_name DungeonTrapPattern
extends Resource

@export var pattern_id: String
@export var display_name: String
@export_enum("cell", "reward", "monster") var anchor_kind: String = "cell"
@export_enum("floor", "door", "edge") var placement: String = "floor"
@export var geometry_kinds: PackedStringArray = []
@export var corner_or_junction: bool = false
@export_range(0, 2, 1) var trap_count: int = 1
@export_range(0, 8, 1) var approach_distance: int = 0
@export var toward_entrance: bool = false
@export var allow_monster_combination: bool = false
@export_range(1, 16, 1) var pair_max_distance: int = 6
@export_range(1, 16, 1) var pair_min_distance: int = 2
@export_range(1, 16, 1) var pair_partner_limit: int = 4
@export_range(0.0, 1.0, 0.01) var complexity: float = 0.0
@export_range(0.0, 10.0, 0.1, "or_greater") var default_weight: float = 1.0


func is_valid() -> bool:
	if not ResourceCatalog.is_valid_id(pattern_id) or display_name.strip_edges().is_empty():
		return false
	if anchor_kind not in ["cell", "reward", "monster"] or placement not in ["floor", "door", "edge"]:
		return false
	if not is_finite(complexity) or complexity < 0.0 or complexity > 1.0:
		return false
	if not is_finite(default_weight) or default_weight < 0.0 or trap_count < 0 or trap_count > 2:
		return false
	if placement == "edge" and (trap_count != 1 or anchor_kind != "cell"):
		return false
	if trap_count == 0 and (anchor_kind != "reward" or placement != "floor" or approach_distance != 0):
		return false
	if trap_count == 2 and (anchor_kind != "cell" or placement != "floor"):
		return false
	if approach_distance < 0 or approach_distance > 8 or (anchor_kind == "cell" and approach_distance != 0):
		return false
	if toward_entrance and (anchor_kind == "cell" or approach_distance == 0):
		return false
	if pair_min_distance < 1 or pair_max_distance < pair_min_distance or pair_max_distance > 16 or pair_partner_limit < 1 or pair_partner_limit > 16:
		return false
	for kind in geometry_kinds:
		if kind not in DungeonPopulationGeometry.CELL_KINDS:
			return false
	return true
