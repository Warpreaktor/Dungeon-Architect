class_name BattleEffectCatalog
extends Resource

@export var impact: BattleImpactProfile = preload("res://combat_visuals/impact.tres")
@export var ranged_delivery: BattleBeamVisual
@export var magic_delivery: BattleBeamVisual
@export var healing_color: Color = Color("#70d994")
@export var buff_color: Color = Color("#ffd48e")
@export var energy_color: Color = Color("#67c8ff")
@export_range(0.01, 2.0, 0.01) var support_seconds: float = 0.42
@export_range(0.05, 0.8, 0.01) var support_radius_fraction: float = 0.27
@export_range(0, 32, 1) var support_particles: int = 8


func delivery_for(visual: CombatVisualProfile, event: Dictionary) -> BattleBeamVisual:
	if event.get("type") not in ["attack", "counter"]:
		return null
	var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
	var custom := visual.resolve_beam_visual(str(event.get("ability_id", ""))) if visual != null else null
	if custom != null:
		if custom.motion == BattleBeamVisual.Motion.NONE:
			return null
		if custom.applies_to(ability):
			return custom
	var delivery := int(event.get("damage_delivery", ability.damage_delivery if ability != null else AbilityDefinition.DamageDelivery.MELEE))
	match delivery:
		AbilityDefinition.DamageDelivery.RANGED:
			return ranged_delivery if ranged_delivery != null and ranged_delivery.applies_to(ability) else null
		AbilityDefinition.DamageDelivery.MAGIC:
			return magic_delivery if magic_delivery != null and magic_delivery.applies_to(ability) else null
	return null


func impact_for(visual: CombatVisualProfile, event: Dictionary) -> BattleImpactProfile:
	var delivery := delivery_for(visual, event)
	if delivery != null and delivery.impact_profile != null:
		return delivery.impact_profile
	var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
	return ability.impact_profile if ability != null and ability.impact_profile != null else impact


func soul_for(visual: CombatVisualProfile, event: Dictionary) -> PackedScene:
	if visual == null or event.get("type") != "status_attempt" or BattleImpactProfile.is_miss(event) or not bool(event.get("status_applied", false)):
		return null
	var poses: CombatVisualPoseSet = visual.ability_poses.get(str(event.get("ability_id", "")))
	return poses.soul_absorption if poses != null and poses.soul_absorption != null else visual.soul_absorption


func support_color(event: Dictionary) -> Color:
	match str(event.get("type", "")):
		"heal":
			return healing_color if int(event.get("healed", 0)) > 0 else Color.TRANSPARENT
		"energy_restored", "energy_drained":
			return energy_color if int(event.get("amount", 0)) > 0 else Color.TRANSPARENT
		"block", "energy_barrier", "meditation_started", "resonance_applied", "delayed_attack_prepared":
			return energy_color
		"status_applied":
			return buff_color
	return Color.TRANSPARENT
