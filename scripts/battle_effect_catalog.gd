class_name BattleEffectCatalog
extends Resource

@export var impact: BattleImpactProfile = preload("res://combat_visuals/impact.tres")
@export var attacker_drift_fraction: Vector2 = Vector2(0.05, 0.03)
@export var healing_color: Color = Color("#70d994")
@export var buff_color: Color = Color("#ffd48e")
@export var energy_color: Color = Color("#67c8ff")
@export_range(0.01, 2.0, 0.01) var support_seconds: float = 0.42
@export_range(0.05, 0.8, 0.01) var support_radius_fraction: float = 0.27
@export_range(0, 32, 1) var support_particles: int = 8


func attack_offset(progress: float, reference_height: float, faces_right: bool) -> Vector2:
	var direction := 1.0 if faces_right else -1.0
	return attacker_drift_fraction * Vector2(direction, 1.0) * reference_height * smoothstep(0.0, 1.0, progress)


func impact_for(visual: CombatVisualProfile, event: Dictionary) -> BattleImpactProfile:
	var custom := visual.resolve_impact_profile(str(event.get("ability_id", ""))) if visual != null else null
	if custom != null:
		return custom
	var ability := AbilityCatalog.get_ability(str(event.get("ability_id", "")))
	return ability.impact_profile if ability != null and ability.impact_profile != null else impact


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
