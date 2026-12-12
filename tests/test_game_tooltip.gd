extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var tooltip := GameTooltip.new()
	root.add_child(tooltip)
	var description := "Длинное описание способности с параметрами из боевой модели. ".repeat(30)
	for dimensions in [Vector2(1280, 800), Vector2(640, 360), Vector2(320, 240)]:
		tooltip.set_content("Могильный взор", description)
		tooltip.fit_to_viewport(dimensions)
		await process_frame
		await process_frame
		var area := Rect2(Vector2.ZERO, dimensions)
		for anchor in [Rect2(0, 0, 30, 30), Rect2(dimensions - Vector2(30, 30), Vector2(30, 30))]:
			tooltip.place_above(anchor, area)
			assert(area.encloses(tooltip.get_rect()), "Tooltip outside viewport: %s vs %s" % [tooltip.get_rect(), area])
		assert(tooltip.size.x <= GameTooltip.MAX_WIDTH)
		assert(tooltip.description.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART)
		assert(tooltip.description.text == description)
		assert(tooltip.scroll.get_v_scroll_bar().visible)
		assert(tooltip.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	tooltip.set_content("Короткое название", "Короткое описание")
	tooltip.fit_to_viewport(Vector2(640, 360))
	await process_frame
	await process_frame
	assert(tooltip.size.y < 150)
	tooltip.set_content(description, "")
	tooltip.fit_to_viewport(Vector2(320, 240))
	await process_frame
	await process_frame
	assert(tooltip.size.y <= 240 and tooltip.description.text == description)
	tooltip.queue_free()
	var touch := GameTooltip.new()
	touch.interactive = true
	root.add_child(touch)
	touch.set_content("Название", description)
	touch.fit_to_viewport(Vector2(320, 240))
	await process_frame
	await process_frame
	assert(touch.size.x <= 300 and touch.size.y <= 240)
	assert(touch.scroll.get_v_scroll_bar().visible)
	assert(touch.mouse_filter == Control.MOUSE_FILTER_STOP)
	print("GameTooltip: adaptive width, wrapping, scroll and placement OK")
	quit()
