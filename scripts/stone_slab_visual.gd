@tool
extends Node2D

@export_range(0.0, 1.0, 0.01) var progress := 0.34:
	set(value):
		progress = value
		queue_redraw()

@export var passage_axis := Vector2i.DOWN:
	set(value):
		passage_axis = value
		queue_redraw()

func configure_visual(event: Dictionary, map: DungeonMap, _tile_size: float) -> void:
	passage_axis = map.narrow_passage_axis(event.cell)


func _draw() -> void:
	var angle: float = PI * 0.5 if passage_axis == Vector2i.RIGHT else 0.0
	draw_set_transform(Vector2.ZERO, angle)
	var fall: float = clampf(progress / 0.42, 0.0, 1.0)
	var impact: float = clampf((progress - 0.42) / 0.58, 0.0, 1.0)
	var opacity: float = 1.0 - smoothstep(0.55, 1.0, progress)
	var height: float = lerpf(-28.0, 0.0, fall * fall)
	var fall_offset: Vector2 = Vector2(0.0, height).rotated(-angle)
	var shadow := Rect2(-21.0, -12.0, 42.0, 24.0)
	draw_rect(shadow, Color(0.03, 0.04, 0.06, lerpf(0.18, 0.65, fall) * opacity))
	var top := PackedVector2Array([Vector2(-22, -14), Vector2(15, -14), Vector2(22, -8), Vector2(-16, -8)])
	var face := PackedVector2Array([Vector2(-22, -14), Vector2(-16, -8), Vector2(22, -8), Vector2(22, 12), Vector2(-16, 12), Vector2(-22, 6)])
	for index in face.size():
		face[index] = face[index] + fall_offset
	for index in top.size():
		top[index] = top[index] + fall_offset
	draw_colored_polygon(face, Color(0.32, 0.36, 0.43, opacity))
	draw_colored_polygon(top, Color(0.76, 0.79, 0.83, opacity))
	draw_polyline(PackedVector2Array([Vector2(-5, -8) + fall_offset, Vector2(-10, 1) + fall_offset, Vector2(0, 5) + fall_offset, Vector2(-3, 12) + fall_offset]), Color(0.13, 0.17, 0.23, opacity), 2.0, true)
	if progress >= 0.42:
		for index in range(12):
			var direction := Vector2.from_angle(TAU * float(index) / 12.0)
			var dust_pos: Vector2 = direction * lerpf(8.0, 30.0, impact)
			draw_circle(dust_pos, lerpf(2.0, 5.5, impact), Color(0.69, 0.64, 0.54, (1.0 - impact) * 0.64))
		var ring_alpha: float = (1.0 - impact) * 0.75
		draw_arc(Vector2.ZERO, lerpf(12.0, 29.0, impact), 0.0, TAU, 32, Color(1.0, 0.84, 0.61, ring_alpha), 1.5, true)
