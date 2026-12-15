extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 800)
	var gallery := PlaythroughSlots.new()
	root.add_child(gallery)
	gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var entries: Array[Dictionary] = []
	var narrow_button_width := 0.0
	for dimensions in [Vector2i(360, 640), Vector2i(1280, 800), Vector2i(2548, 1320)]:
		root.size = dimensions
		for count in [0, 1, 2, 4, 8]:
			entries.clear()
			for id in range(1, count + 1):
				entries.append({"slot_id": id, "token": str(id), "available": true, "order": count - id + 1, "expedition_name": "Отряд %d" % id})
			gallery.configure(PlaythroughCategory.ADVENTURE, entries, true)
			for frame in range(8):
				await process_frame
			var grid := gallery._list
			var scroll := gallery._scroll
			for start in range(0, grid.get_child_count(), grid.columns):
				var first := grid.get_child(start) as Control
				var last := grid.get_child(mini(start + grid.columns, grid.get_child_count()) - 1) as Control
				var row_center := (first.get_global_rect().position.x + last.get_global_rect().end.x) * 0.5
				assert(absf(row_center - grid.get_global_rect().get_center().x) <= 1.0, "Row not centered: %s %d" % [dimensions, count])
				assert(absf(row_center - scroll.get_global_rect().get_center().x) <= scroll.get_v_scroll_bar().size.x * 0.5 + 2.0)
			if grid.get_combined_minimum_size().y <= scroll.size.y:
				var first := grid.get_child(0) as Control
				var last := grid.get_child(grid.get_child_count() - 1) as Control
				var center_y := (first.get_global_rect().position.y + last.get_global_rect().end.y) * 0.5
				assert(absf(center_y - scroll.get_global_rect().get_center().y) <= 2.0, "Grid not centered vertically: %s %d: %s / %s" % [dimensions, count, center_y, scroll.get_global_rect()])
			else:
				assert(scroll.get_v_scroll_bar().visible)
			var bounds := Rect2(Vector2.ZERO, Vector2(root.size)).grow(1.0)
			assert(bounds.encloses(gallery._back.get_global_rect()))
			assert(bounds.encloses(gallery._records.get_global_rect()))
			assert(gallery._back.size.x >= 112.0 and gallery._records.size.x >= 112.0)
			assert(gallery._back._artwork_bounds().size.x >= gallery._back.size.x - 1.0)
			if dimensions.x == 360:
				assert(grid.columns == 1)
				narrow_button_width = gallery._back.size.x
			else:
				assert(gallery._back.size.x > narrow_button_width)
	gallery.configure(PlaythroughCategory.CAMPAIGN, [], true)
	for frame in range(8):
		await process_frame
	assert(not gallery._records.visible)
	assert(absf(gallery._back.get_global_rect().get_center().x - root.size.x * 0.5) <= 1.0)
	print("Save gallery centering: every row, vertical fit, overflow and responsive footer OK")
	quit()
