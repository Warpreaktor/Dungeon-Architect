class_name MagicalLabelProfile
extends Resource

@export var text_color := Color(0.92, 0.97, 1.0):
	set(value):
		text_color = value
		emit_changed()
@export var glow_color := Color(0.32, 0.68, 0.94):
	set(value):
		glow_color = value
		emit_changed()
@export_range(0.0, 0.5, 0.01) var glow_radius := 0.25:
	set(value):
		glow_radius = clampf(value, 0.0, 0.5)
		emit_changed()
@export_range(0.0, 2.0, 0.01) var glow_strength := 0.85:
	set(value):
		glow_strength = clampf(value, 0.0, 2.0)
		emit_changed()
@export_range(0.0, 1.0, 0.01) var haze_strength := 0.35:
	set(value):
		haze_strength = clampf(value, 0.0, 1.0)
		emit_changed()
@export_range(0.0, 0.12, 0.005) var distortion := 0.025:
	set(value):
		distortion = clampf(value, 0.0, 0.12)
		emit_changed()
@export var flow := Vector2(0.25, -0.5):
	set(value):
		flow = value
		emit_changed()
@export_range(0.0, 4.0, 0.05) var motion_speed := 0.8:
	set(value):
		motion_speed = maxf(value, 0.0)
		emit_changed()
@export_range(0.0, 2.0, 0.01, "or_greater", "suffix:s") var appear_duration := 0.5:
	set(value):
		appear_duration = maxf(value, 0.0)
		emit_changed()
@export_range(0.0, 2.0, 0.01, "or_greater", "suffix:s") var disappear_duration := 0.4:
	set(value):
		disappear_duration = maxf(value, 0.0)
		emit_changed()

@export_range(0.0, 1.0, 0.01) var spark_strength := 0.0:
	set(value):
		spark_strength = clampf(value, 0.0, 1.0)
		emit_changed()
@export_range(0.0, 1.0, 0.01) var flame_strength := 0.0:
	set(value):
		flame_strength = clampf(value, 0.0, 1.0)
		emit_changed()


func padding_for_font(font_size: int) -> int:
	return ceili(font_size * maxf(glow_radius * 1.65 + distortion + 0.1, 0.45 * flame_strength + 0.12 * spark_strength))
