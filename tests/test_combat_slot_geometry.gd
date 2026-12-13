extends SceneTree

const SlotOverlay := preload("res://addons/combat_canvas_guides/slot_overlay.gd")
const Preview := preload("res://addons/combat_canvas_guides/pose_preview.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := CombatVisualProfile.new()
	profile.idle = CombatVisualPose.new()
	var image := Image.create_empty(80, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(20, 10, 40, 80), Color.WHITE)
	profile.idle.texture = ImageTexture.create_from_image(image)
	profile.idle.ground_anchor = Vector2(0.5, 0.9)
	profile.idle_body_height_fraction = 0.8
	profile.display_scale = 0.9
	var attack := CombatVisualPose.new()
	var attack_image := Image.create_empty(100, 60, false, Image.FORMAT_RGBA8)
	attack_image.fill_rect(Rect2i(5, 5, 90, 50), Color.WHITE)
	attack.texture = ImageTexture.create_from_image(attack_image)
	attack.ground_anchor = Vector2(0.5, 55.0 / 60.0)
	attack.height_scale = 0.65
	var artwork := SlotOverlay.texture_artwork(profile.idle.texture)
	assert(artwork == Rect2(20, 10, 40, 80))
	var idle_percent := Vector2.ZERO
	var attack_percent := Vector2.ZERO
	for dimensions in [Vector2(1280, 800), Vector2(800, 1280), Vector2(1920, 1080)]:
		var slot := SlotOverlay.preview_frame(dimensions, 0)
		var other := SlotOverlay.preview_frame(dimensions, 1)
		assert(slot.size == other.size)
		assert(is_equal_approx(slot.size.x, slot.size.y))
		assert(Rect2(Vector2.ZERO, dimensions).encloses(slot))
		assert(Rect2(Vector2.ZERO, dimensions).encloses(other))
		assert(not slot.intersects(other))
		var side := BattleFigureLayout.slot_side(dimensions.x * 0.5, dimensions.y)
		var idle_size := BattleRigCanvas.preview_size(profile, profile.idle, side, Rect2(), true)
		var attack_size := BattleRigCanvas.preview_size(profile, attack, side)
		var battle_slot := BattleRigCanvas.slot_frame(Vector2.ZERO, side)
		var idle_display := Rect2(-profile.idle.ground_anchor * idle_size, idle_size)
		var attack_display := Rect2(-attack.ground_anchor * attack_size, attack_size)
		var idle_art := SlotOverlay.map_artwork(artwork, Rect2(0, 0, 80, 100), idle_display)
		var attack_art := SlotOverlay.map_artwork(Rect2(5, 5, 90, 50), Rect2(0, 0, 100, 60), attack_display)
		var current_idle := SlotOverlay.occupancy(idle_art, battle_slot)
		var current_attack := SlotOverlay.occupancy(attack_art, battle_slot)
		assert(is_equal_approx(current_idle.y, BattleFigureLayout.FIGURE_HEIGHT_FRACTION * profile.display_scale * 100.0))
		if idle_percent == Vector2.ZERO:
			idle_percent = current_idle
			attack_percent = current_attack
		else:
			assert(idle_percent.is_equal_approx(current_idle))
			assert(attack_percent.is_equal_approx(current_attack))
	assert(attack_percent.y < idle_percent.y)
	assert(attack_percent.x > idle_percent.x)
	var preview := Preview.new()
	root.add_child(preview)
	preview.size = Vector2(1024, 440)
	preview.set_character(0, profile, {"label": "idle", "state": &"idle", "pose": profile.idle})
	await process_frame
	preview.set_character(0, profile, {"label": "attack", "state": &"strike", "pose": attack})
	await process_frame
	preview.size = Vector2(600, 300)
	await process_frame
	preview.queue_free()
	await process_frame
	print("Combat slot geometry: OK")
	quit()
