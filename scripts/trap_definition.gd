class_name TrapDefinition
extends Resource

## Определение типа ловушки.

@export var trap_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon_art: Texture2D
@export_file("*.png") var icon_art_path: String
var icon: Texture2D:
	get:
		var art := icon_art
		if art == null and not icon_art_path.is_empty() and ResourceLoader.exists(icon_art_path):
			art = load(icon_art_path) as Texture2D
		return FramedIcon.compose(art)
@export_enum("floor", "door", "edge") var placement: String = "floor"
@export_enum("any", "narrow_passage") var placement_constraint: String = "any"
@export_multiline var trigger_message: String = ""
@export var entry_reaction: TrapEntryReaction
@export var activation_scene: PackedScene
@export_range(0.0, 1.0, 0.01) var impact_fraction := 0.5
const FAILED_DISARM_DAMAGE_SCALE := 0.1
@export_enum("party", "actor") var target_policy := "party"
@export var dedicated_tool := false
@export var controlled_after_disarm := false
@export var effects_on_failed_disarm := true
@export var reserves_map_cells := false
@export var editor_extension: TrapEditorExtension
@export var hidden_by_default: bool = true
@export_range(0, 999, 1) var detection_difficulty: int = 0
@export_range(0, 999, 1) var avoidance_difficulty: int = 0
@export_range(0, 999, 1) var disarm_difficulty: int = 0
@export_enum("agility", "strength", "perception") var avoidance_stat: String = "agility"
@export_enum("agility", "strength", "perception") var disarm_stat: String = "agility"
@export_range(2, 100, 1) var check_die_sides: int = 10
@export_range(0, 9999, 1) var direct_damage: int = 0
@export var direct_damage_range: DamageRange
@export_range(0, 9999, 1) var armor_durability_damage: int = 0
@export var armor_durability_damage_range: DamageRange
@export var overworld_status_id: String = ""
@export var overworld_status_label: String = ""
@export_range(0, 9999, 1) var overworld_status_damage: int = 0
@export var overworld_status_damage_range: DamageRange
@export_range(0, 999, 1) var overworld_status_ticks: int = 0
@export_range(1, 999, 1) var overworld_status_interval_steps: int = 4
@export var disarm_on_trigger: bool = true
@export var blocks_path: bool = false
@export var generation_placement_supported: bool = false
@export_range(0.0, 100.0, 0.01, "or_greater") var generation_weight: float = 1.0


func effective_direct_damage_range() -> DamageRange:
	return DamageRange.resolve(direct_damage_range, direct_damage)


func effective_armor_durability_damage_range() -> DamageRange:
	return DamageRange.resolve(armor_durability_damage_range, armor_durability_damage)


func effective_overworld_status_damage_range() -> DamageRange:
	return DamageRange.resolve(overworld_status_damage_range, overworld_status_damage)


func can_attach_to(kind: String) -> bool:
	return placement == kind


func applies_overworld_status() -> bool:
	return not overworld_status_id.is_empty() and effective_overworld_status_damage_range().maximum > 0 and overworld_status_ticks > 0


func get_description() -> String:
	var values: Dictionary = DescriptionTemplate.numeric_values(self)
	values["direct_damage"] = DescriptionTemplate.damage_range(effective_direct_damage_range())
	values["armor_durability_damage"] = DescriptionTemplate.damage_range(effective_armor_durability_damage_range())
	values["overworld_status_damage"] = DescriptionTemplate.damage_range(effective_overworld_status_damage_range())
	values["status_duration_phases"] = DescriptionTemplate.phases(overworld_status_ticks)
	values["after_trigger"] = " Ловушка разряжается." if disarm_on_trigger else ""
	return DescriptionTemplate.render(description, values)


func avoidance_stat_label() -> String:
	return str(CharacterStats.COMPARISON_LABELS.get(avoidance_stat, avoidance_stat))


func can_detect(member: HeroState) -> bool:
	return member.health > 0 and member.effective_perception() >= detection_difficulty


func check(member: HeroState, rng: RandomNumberGenerator, disarming: bool = false, bonus: int = 0) -> bool:
	return check_roll(member, rng.randi_range(1, check_die_sides), disarming, bonus)


func check_roll(member: HeroState, roll: int, disarming: bool = false, bonus: int = 0) -> bool:
	var stat: String = disarm_stat if disarming else avoidance_stat
	var difficulty: int = disarm_difficulty if disarming else avoidance_difficulty
	var effective: int = int(CharacterStats.hero_values(member).get(stat, 0))
	return roll >= 1 and roll <= check_die_sides and (not disarming or roll > 1) and roll + effective + bonus >= difficulty


func check_probability(member: HeroState, disarming: bool = false, bonus: int = 0) -> float:
	if check_die_sides < 1:
		return 0.0
	var successes := 0
	for roll in range(1, check_die_sides + 1):
		successes += int(check_roll(member, roll, disarming, bonus))
	return float(successes) / check_die_sides


func validation_error() -> String:
	for damage_range: DamageRange in [direct_damage_range, armor_durability_damage_range, overworld_status_damage_range]:
		if damage_range != null and not damage_range.validation_error().is_empty():
			return damage_range.validation_error()
	if not ResourceCatalog.is_valid_id(trap_id) or display_name.strip_edges().is_empty():
		return "Invalid trap identity"
	if placement_constraint not in ["any", "narrow_passage"] or placement not in ["floor", "edge", "door"] or target_policy not in ["actor", "party"]:
		return "Unsupported placement or targets"
	if check_die_sides < 2 or check_die_sides > 100 or direct_damage < 0 or armor_durability_damage < 0 or not is_finite(generation_weight) or generation_weight < 0:
		return "Invalid trap parameters"
	if avoidance_stat not in ["agility", "strength", "perception"] or disarm_stat not in ["agility", "strength", "perception"]:
		return "Invalid check stat"
	if detection_difficulty < 0 or avoidance_difficulty < 0 or disarm_difficulty < 0 or overworld_status_ticks < 0 or overworld_status_damage < 0 or overworld_status_interval_steps < 1:
		return "Invalid check or status parameters"
	if dedicated_tool and editor_extension == null:
		return "Missing editor extension"
	return ""


func allows_generation() -> bool:
	return generation_placement_supported and not dedicated_tool and not blocks_path and validation_error().is_empty() and (entry_reaction == null or entry_reaction.supports_forecast())


func accepts_position(_map: DungeonMap, _cell: Vector2i, _other: Vector2i) -> bool:
	return true


func valid_state(state: Dictionary) -> bool:
	return state.is_empty()


func on_failure(_target: HeroState, _state: Dictionary) -> Array[String]:
	return []


func forecast_modifier(_target: HeroState) -> Dictionary:
	return {}


func capture_map_state(_map: DungeonMap, _entity: Dictionary) -> Dictionary:
	return {}


func restore_map_state(_map: DungeonMap, _entity: Dictionary, state: Dictionary) -> bool:
	return state.is_empty()


func visual_key() -> String:
	return "scene/" + trap_id if activation_scene != null else "none"


func activate_floor(session: GameSession, entity: Dictionary, _deliberate_crossing: bool) -> bool:
	if session.is_trap_disarmed(entity):
		return false
	session._activate_trap(self, str(entity["id"]))
	return true


func activate_edge(session: GameSession, entity: Dictionary, origin: Vector2i, target: Vector2i) -> void:
	var damage_start := session._party_damage_events.size()
	session._append_trap_result(trigger_message)
	session._activate_trap(self, str(entity.id))
	if visual_key() != "none":
		session._queue_trap_visual(self, {"cell": target, "edge_origin": origin, "crossing": true}, damage_start)


func activate_door(session: GameSession, entity: Dictionary, opener: HeroState, cell: Vector2i) -> void:
	session._activate_trap(self, str(entity.id), opener, cell)


func on_disarmed(_session: GameSession, _entity: Dictionary, _actor: HeroState) -> void:
	pass


func on_failed_disarm(session: GameSession, entity: Dictionary, actor: HeroState, cell: Vector2i) -> void:
	if not effects_on_failed_disarm:
		return
	var damage_start := session._party_damage_events.size()
	session._apply_trap_effects(self, actor, str(entity.id), FAILED_DISARM_DAMAGE_SCALE)
	if visual_key() != "none":
		var event := {"cell": cell, "opener_cell": session.player_pos}
		if can_attach_to("edge"):
			event["edge_origin"] = session.player_pos
		session._queue_trap_visual(self, event, damage_start)


func can_interact_controlled(session: GameSession, entity: Dictionary) -> bool:
	return controlled_after_disarm and Vector2i(int(entity.x), int(entity.y)) == session.player_pos


func interact_controlled(session: GameSession, entity: Dictionary) -> bool:
	return activate_floor(session, entity, false)


func on_failure_context(_session: GameSession, target: HeroState, state: Dictionary) -> Array[String]:
	return on_failure(target, state)


func request_choice(session: GameSession, entity: Dictionary, cell: Vector2i, accepted: Array[String], opener: HeroState) -> void:
	session._request_standard_trap_choice(entity, self, cell, accepted, opener)


func resolve_choice(session: GameSession, _entity: Dictionary, choice: String, actor_index: int) -> bool:
	return session._resolve_standard_trap_choice(choice, actor_index)


func reserved_cells(_map: DungeonMap) -> Array[Vector2i]:
	return []


func reserves_cell(map: DungeonMap, cell: Vector2i) -> bool:
	return cell in reserved_cells(map)
