@tool
extends RefCounted

const FRAME := Color(0.95, 0.95, 0.95, 0.95)
const RULER := Color(1.0, 0.76, 0.28, 0.75)
const FLOOR := Color(0.3, 0.95, 0.48, 0.95)
const ARTWORK := Color(0.68, 0.78, 0.95, 0.85)
const CANVAS := Color(0.28, 0.75, 1.0, 1.0)
const OUTSIDE := Color(1.0, 0.35, 0.35, 0.95)


static func preview_frame(panel_size: Vector2, index: int) -> Rect2:
	var scale := maxf(0.001, minf(panel_size.x * 0.48 / BattleRigCanvas.REFERENCE_CANVAS.x, (panel_size.y - 44.0) / BattleRigCanvas.REFERENCE_CANVAS.y))
	var side := scale * BattleRigCanvas.REFERENCE_SLOT
	var center_x := panel_size.x * (0.25 + 0.5 * float(index))
	var ground := Vector2(center_x, scale * BattleRigCanvas.REFERENCE_GROUND.y + 4.0)
	return BattleRigCanvas.slot_frame(ground, side)


static func occupancy(artwork: Rect2, slot: Rect2) -> Vector2:
	return artwork.size / slot.size * 100.0 if slot.has_area() else Vector2.ZERO


static func artwork_label(artwork: Rect2, slot: Rect2) -> String:
	var ratio := occupancy(artwork, slot)
	return "Ш: %.0f%% · В: %.0f%%" % [ratio.x, ratio.y]


static func artwork_color(artwork: Rect2, slot: Rect2) -> Color:
	return ARTWORK if slot.encloses(artwork) else RULER


static func texture_artwork(texture: Texture2D) -> Rect2:
	if texture == null:
		return Rect2()
	var image := texture.get_image()
	if image == null or image.is_empty():
		return Rect2(Vector2.ZERO, texture.get_size())
	if image.is_compressed() and image.decompress() != OK:
		return Rect2(Vector2.ZERO, texture.get_size())
	var used := Rect2(image.get_used_rect())
	var factor := texture.get_size() / Vector2(image.get_size())
	return Rect2(used.position * factor, used.size * factor)


static func map_artwork(artwork: Rect2, source: Rect2, display: Rect2) -> Rect2:
	if not source.has_area() or not artwork.has_area():
		return Rect2()
	var factor := display.size / source.size
	return Rect2(display.position + (artwork.position - source.position) * factor, artwork.size * factor)


static func draw_slot(target: Control, transform: Transform2D, slot: Rect2) -> void:
	var ground := slot.position + slot.size * BattleFigureLayout.GROUND_POINT
	outline(target, transform, slot, FRAME, false)
	for step in range(5):
		var y := lerpf(slot.end.y, slot.position.y, float(step) / 4.0)
		var left := transform * Vector2(slot.position.x, y)
		var right := transform * Vector2(slot.end.x, y)
		if step > 0 and step < 4:
			target.draw_dashed_line(left, right, RULER, 1.0, 8.0, true, true)
		label(target, left + Vector2(5, -4 if step == 0 else 13), "%d%%" % (step * 25), RULER)
	target.draw_dashed_line(transform * Vector2(ground.x, slot.position.y), transform * Vector2(ground.x, slot.end.y), FLOOR, 1.0, 8.0, true, true)
	target.draw_line(transform * Vector2(slot.position.x, ground.y), transform * Vector2(slot.end.x, ground.y), FLOOR, 2.0, true)
	label(target, transform * slot.position + Vector2(5, -8), "Боевой слот", FRAME)


static func draw_artwork(target: Control, transform: Transform2D, artwork: Rect2, slot: Rect2) -> void:
	if artwork.has_area():
		outline(target, transform, artwork, artwork_color(artwork, slot), true)


static func outline(target: Control, transform: Transform2D, rect: Rect2, color: Color, dashed: bool) -> void:
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), rect.position])
	for index in range(4):
		var start := transform * corners[index]
		var finish := transform * corners[index + 1]
		if dashed:
			target.draw_dashed_line(start, finish, color, 1.0, 8.0, true, true)
		else:
			target.draw_line(start, finish, color, 1.5, true)


static func label(target: Control, point: Vector2, value: String, color: Color) -> void:
	var font := ThemeDB.fallback_font
	target.draw_string_outline(font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.06, 0.06, 0.06, 0.9))
	target.draw_string(font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


static func draw_canvas(target: Control, transform: Transform2D, frame: Rect2, artwork: Rect2, pixels: Vector2) -> void:
	if not frame.has_area():
		return
	outline(target, transform, frame, CANVAS, false)
	var outside := artwork.has_area() and not frame.encloses(artwork)
	var caption := "Холст: %d × %d px" % [pixels.x, pixels.y]
	if outside:
		caption += " · За холстом"
		outline(target, transform, artwork, OUTSIDE, true)
	label(target, transform * frame.position + Vector2(5, 15), caption, OUTSIDE if outside else CANVAS)
