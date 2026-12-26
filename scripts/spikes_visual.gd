@tool
extends Node2D

@export_range(0.0, 1.0, 0.01) var progress := 0.34:
	set(value):
		progress = value
		queue_redraw()


func _draw() -> void:
	var rise: float = smoothstep(0.08, 0.34, progress)
	var retract: float = 1.0 - smoothstep(0.62, 1.0, progress)
	var spike_phase: float = clampf(rise * retract, 0.0, 1.0)
	var impact: float = clampf((progress - 0.26) / 0.74, 0.0, 1.0)
	var glow_alpha: float = (1.0 - smoothstep(0.58, 1.0, progress)) * 0.56
	draw_circle(Vector2.ZERO, lerpf(7.0, 18.0, impact), Color(0.98, 0.24, 0.18, glow_alpha))
	draw_arc(Vector2.ZERO, lerpf(10.0, 28.0, impact), 0.0, TAU, 32, Color(1.0, 0.84, 0.56, (1.0 - impact) * 0.62), 1.7, true)
	var crack_alpha: float = 0.26 + spike_phase * 0.5
	for points in [PackedVector2Array([Vector2(-18, 4), Vector2(-8, 0), Vector2(0, 1), Vector2(9, -4), Vector2(18, -1)]), PackedVector2Array([Vector2(-12, 14), Vector2(-5, 9), Vector2(2, 6), Vector2(8, 10), Vector2(14, 7)]), PackedVector2Array([Vector2(-15, -10), Vector2(-5, -7), Vector2(3, -12), Vector2(12, -9)])]:
		draw_polyline(points, Color(0.18, 0.06, 0.04, crack_alpha), 2.0, true)
	var positions := [-16.0, -8.0, 0.0, 8.0, 16.0]
	for index in positions.size():
		var offset_x: float = positions[index]
		var height: float = lerpf(0.0, 18.0 + float(index % 2) * 5.0 + (6.0 if index == 2 else 0.0), spike_phase)
		var width: float = 5.0 if index == 2 else 4.0
		var base_y: float = 14.0 - height * 0.15
		var spike := PackedVector2Array([Vector2(offset_x - width, 14), Vector2(offset_x, base_y - height), Vector2(offset_x + width, 14)])
		draw_colored_polygon(spike, Color(0.85, 0.87, 0.90, 0.96))
		draw_polyline(PackedVector2Array([Vector2(offset_x - width, 14), Vector2(offset_x, base_y - height), Vector2(offset_x + width, 14)]), Color(0.39, 0.43, 0.46, 0.9), 1.3, true)
		draw_line(Vector2(offset_x, base_y - height), Vector2(offset_x, 13), Color(0.63, 0.66, 0.71, 0.72), 1.0)
	if progress >= 0.22:
		for index in range(10):
			var direction := Vector2.from_angle(TAU * float(index) / 10.0)
			var particle_distance: float = lerpf(5.0, 26.0, impact)
			var particle_radius: float = lerpf(1.0, 3.5, 1.0 - impact * 0.55)
			var tint: Color = Color(0.76, 0.68, 0.53, (1.0 - impact) * 0.72) if index % 2 == 0 else Color(0.93, 0.30, 0.18, (1.0 - impact) * 0.48)
			draw_circle(direction * particle_distance, particle_radius, tint)
