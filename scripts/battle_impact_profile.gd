class_name BattleImpactProfile
extends Resource

@export var slash_enabled: bool = true
@export var slash_color: Color = Color("ffc177")
@export var hit_color: Color = Color("ffbb72")
@export var block_color: Color = Color("80d9ff")
@export var critical_color: Color = Color("ffe0a0")
@export_range(1.0, 3.0, 0.05) var critical_intensity: float = 1.5
@export_range(0.0, 0.5, 0.01) var dodge_recoil_fraction: float = 0.08
@export_range(0.0, 0.5, 0.005) var hit_stop_seconds: float = 0.055
@export_range(0.01, 1.0, 0.01) var effect_seconds: float = 0.24
@export_range(0.0, 0.5, 0.01) var radius_fraction: float = 0.23
@export_range(0, 64, 1) var particle_count: int = 12
@export_range(0.0, 0.1, 0.001) var shake_fraction: float = 0.012
@export var hit_sound: AudioStream
@export var block_sound: AudioStream
@export var swing_sound: AudioStream
@export_range(-40.0, 6.0, 0.5) var sound_volume_db: float = -8.0


static func is_miss(event: Dictionary) -> bool:
	return bool(event.get("dodged", false)) or bool(event.get("missed", false))


static func is_block(event: Dictionary) -> bool:
	return not is_miss(event) and (block_damage(event) > 0 or bool(event.get("energy_strike_blocked", false)))


static func hp_damage(event: Dictionary) -> int:
	return 0 if is_miss(event) else maxi(0, int(event.get("hp_damage", event.get("damage", 0))))


static func block_damage(event: Dictionary) -> int:
	return 0 if is_miss(event) else maxi(0, int(event.get("block_absorbed", 0)))


static func armor_damage(event: Dictionary) -> int:
	return 0 if is_miss(event) else maxi(0, int(event.get("armor_absorbed", 0)))


static func defense_damage(event: Dictionary) -> int:
	return block_damage(event) + armor_damage(event)


static func is_critical(event: Dictionary) -> bool:
	return hp_damage(event) > 0 and bool(event.get("critical", false))


static func is_lethal(event: Dictionary) -> bool:
	return hp_damage(event) > 0 and event.has("hp_after") and int(event["hp_after"]) == 0


func intensity_for(event: Dictionary) -> float:
	return critical_intensity if is_critical(event) else 1.0


func contact_pause(event: Dictionary) -> float:
	return 0.0 if is_miss(event) else hit_stop_seconds * intensity_for(event)


func dodge_offset(progress: float, reference_height: float, moves_right: bool) -> Vector2:
	var direction := Vector2(1.0 if moves_right else -1.0, -1.0).normalized()
	return direction * reference_height * dodge_recoil_fraction * smoothstep(0.0, 1.0, progress)


func sound_for(event: Dictionary) -> AudioStream:
	if is_miss(event):
		return swing_sound
	if is_block(event):
		return block_sound
	return hit_sound
