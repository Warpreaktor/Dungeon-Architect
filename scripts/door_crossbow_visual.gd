@tool
extends Node2D

@export_range(0.0, 1.0, 0.01) var progress := 0.34:
	set(value):
		progress = value
		queue_redraw()

@export var target_offset := Vector2(48, 0):
	set(value):
		target_offset = value
		queue_redraw()
@export var avoided := false:
	set(value):
		avoided = value
		queue_redraw()
@export var tile_size := 48.0:
	set(value):
		tile_size = value
		queue_redraw()

func configure_visual(event: Dictionary, _map: DungeonMap, cell_size: float) -> void:
	tile_size = cell_size
	target_offset = Vector2(event.get("opener_cell", event.cell) - event.cell) * cell_size
	avoided = bool(event.get("avoided", false))


func _draw() -> void:
	if target_offset.is_zero_approx():
		return
	var source := Vector2.ZERO
	var target := target_offset
	var direction: Vector2 = (target - source).normalized()
	var side: Vector2 = direction.orthogonal()
	var start: Vector2 = source + direction * tile_size * 0.14
	var finish: Vector2 = target
	if avoided:
		finish += direction * tile_size * 0.23 + side * tile_size * 0.38
	var flight: Vector2 = (finish - start).normalized()
	var wing: Vector2 = flight.orthogonal()
	var launch_alpha: float = 1.0 - smoothstep(0.0, 0.24, progress)
	if launch_alpha > 0.0:
		draw_circle(start, 5.5, Color(1.0, 0.76, 0.38, launch_alpha * 0.48))
		for index in range(5):
			var ray: Vector2 = direction.rotated((float(index) - 2.0) * 0.45)
			draw_line(start + ray * 3.0, start + ray * 11.0, Color(1.0, 0.88, 0.58, launch_alpha), 1.4, true)
	if progress < 0.56:
		var tip: Vector2 = start.lerp(finish, clampf(progress / 0.56, 0.0, 1.0))
		var tail: Vector2 = tip - flight * 16.0
		draw_line(tail - flight * 12.0, tip, Color(0.83, 0.92, 1.0, 0.24), 4.0, true)
		draw_line(tail, tip - flight * 4.0, Color(0.65, 0.46, 0.25), 2.0, true)
		draw_line(tail + wing * 3.0, tail + flight * 5.0, Color(0.85, 0.87, 0.9), 1.5, true)
		draw_line(tail - wing * 3.0, tail + flight * 5.0, Color(0.85, 0.87, 0.9), 1.5, true)
		draw_colored_polygon(PackedVector2Array([tip, tip - flight * 6.0 + wing * 3.0, tip - flight * 6.0 - wing * 3.0]), Color(0.90, 0.94, 0.98))
	else:
		var impact: float = clampf((progress - 0.56) / 0.44, 0.0, 1.0)
		var alpha: float = 1.0 - impact
		if not avoided:
			draw_circle(finish, lerpf(5.0, 12.0, impact), Color(0.98, 0.62, 0.25, alpha * 0.38))
			for index in range(8):
				var ray: Vector2 = Vector2.from_angle(TAU * float(index) / 8.0)
				draw_line(finish + ray * lerpf(3.0, 15.0, impact), finish + ray * lerpf(8.0, 20.0, impact), Color(1.0, 0.84, 0.57, alpha), 1.3, true)
		else:
			draw_line(finish - flight * 17.0, finish + flight * 3.0, Color(0.79, 0.89, 1.0, alpha * 0.7), 1.5, true)
